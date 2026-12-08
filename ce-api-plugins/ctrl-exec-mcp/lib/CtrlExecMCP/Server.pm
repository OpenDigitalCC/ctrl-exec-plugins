package CtrlExecMCP::Server;

use strict;
use warnings;
use JSON::PP ();
use CtrlExecMCP::JsonRpc qw(:all);

# The transport-agnostic MCP method dispatcher. It speaks JSON-RPC 2.0 and
# implements the MCP lifecycle (initialize) and the tools capability
# (tools/list, tools/call). The actual tool set and execution are injected as
# a `catalog` and a `runner`, so the protocol core is testable in isolation and
# the discovery/run backends are wired in separately.
#
#   catalog->list_tools            -> arrayref of MCP tool definitions
#   catalog->has_tool($name)       -> bool
#   runner->call($name, \%args)    -> MCP tool result { content => [...], ... }
#                                     (may die; a failure becomes isError)

# MCP protocol revision this server implements.
our $PROTOCOL_VERSION = '2025-06-18';

sub new {
    my ($class, %opts) = @_;
    die "catalog required" unless $opts{catalog};
    die "runner required"  unless $opts{runner};
    my $self = {
        catalog          => $opts{catalog},
        runner           => $opts{runner},
        name             => $opts{name}    // 'ctrl-exec-mcp',
        version          => $opts{version} // '0.0.0',
        protocol_version => $opts{protocol_version} // $PROTOCOL_VERSION,
        # Whether this server will push tools/list_changed - advertised in the
        # initialize capabilities and gating poll_list_changed. Set only when
        # the transport will deliver it (stdio, or HTTP on the GET stream, each
        # with CTRLEXEC_MCP_REFRESH on).
        list_changed     => $opts{list_changed} ? 1 : 0,
        initialized      => 0,
    };
    return bless $self, $class;
}

# The catalogue backing this server (for a transport that polls for changes).
sub catalog { return $_[0]{catalog} }

# If this server advertises tools/list_changed, refresh the catalogue and return
# a tools/list_changed notification object when the tool set has actually
# changed, else undef. The transport decides when to call this and how to
# deliver the result.
sub poll_list_changed {
    my ($self) = @_;
    return undef unless $self->{list_changed};
    my $changed = eval { $self->{catalog}->refresh };
    return undef unless $changed;
    return { jsonrpc => '2.0', method => 'notifications/tools/list_changed' };
}

# The same for an event-loop transport: the discovery fetch runs through
# $io (see Catalog::refresh_async) and $cb->($note_or_undef) gets the result. A
# catalogue never built before has no baseline, so its first build primes it
# without notifying.
sub poll_list_changed_async {
    my ($self, $io, $cb) = @_;
    return $cb->(undef) unless $self->{list_changed};
    my $catalog = $self->{catalog};
    my $primed  = $catalog->built;
    $catalog->refresh_async($io, sub {
        my ($changed) = @_;
        return $cb->(undef) unless $changed && $primed;
        $cb->({ jsonrpc => '2.0', method => 'notifications/tools/list_changed' });
    });
}

# Handle one decoded JSON-RPC message. Returns a response object to send, or
# undef when nothing should be sent (notifications).
sub handle {
    my ($self, $msg) = @_;
    my ($response, $op, $id, $params) = $self->_route($msg);
    return $response unless $op;
    return $self->_tools_list($id, $params) if $op eq 'tools/list';
    return $self->_tools_call($id, $params);
}

# The same for an event-loop transport: the reply goes to $done->($response)
# (undef for a notification), and the discovery and ctrl-exec API calls behind
# tools/list and tools/call run through $ctx (io and timer - see
# Runner::call_async) instead of blocking. Everything else - validation, the
# initialize gate, error mapping - is shared with handle().
sub handle_async {
    my ($self, $msg, $ctx, $done) = @_;
    my ($response, $op, $id, $params) = $self->_route($msg);
    return $done->($response) unless $op;
    return $self->_tools_list_async($id, $params, $ctx, $done) if $op eq 'tools/list';
    return $self->_tools_call_async($id, $params, $ctx, $done);
}

# Validate and route one message. Returns ($response) when it is answered
# without touching the backends (undef for a notification), or
# (undef, $method, $id, $params) for tools/list and tools/call.
sub _route {
    my ($self, $msg) = @_;

    unless (valid_message($msg)) {
        my $id = (ref $msg eq 'HASH') ? $msg->{id} : undef;
        return rpc_error($id, JR_INVALID_REQUEST, 'invalid JSON-RPC 2.0 request');
    }

    my $notification = is_notification($msg);
    my $id           = $msg->{id};
    my $method       = $msg->{method};
    my $params       = ref $msg->{params} eq 'HASH' ? $msg->{params} : {};

    # Notifications never get a reply; we only act on the ones we recognise.
    if ($notification) {
        $self->{initialized} = 1 if $method eq 'notifications/initialized';
        return undef;
    }

    return $self->_initialize($id, $params) if $method eq 'initialize';
    return rpc_result($id, {})              if $method eq 'ping';

    if ($method eq 'tools/list' || $method eq 'tools/call') {
        return rpc_error($id, JR_INVALID_REQUEST, 'received before initialize')
            unless $self->{initialized};
        return (undef, $method, $id, $params);
    }

    return rpc_error($id, JR_METHOD_NOT_FOUND, "method not found: $method");
}

# --- handlers ---

sub _initialize {
    my ($self, $id, $params) = @_;
    $self->{initialized} = 1;
    # Respond with the protocol revision we implement. (A future revision may
    # negotiate against $params->{protocolVersion}; for now we state ours.)
    return rpc_result($id, {
        protocolVersion => $self->{protocol_version},
        capabilities    => { tools => {
            listChanged => $self->{list_changed} ? JSON::PP::true : JSON::PP::false,
        } },
        serverInfo      => { name => $self->{name}, version => $self->{version} },
    });
}

sub _tools_list {
    my ($self, $id, $params) = @_;
    my $tools = $self->{catalog}->list_tools // [];
    return rpc_result($id, { tools => $tools });
}

sub _tools_call {
    my ($self, $id, $params) = @_;

    my ($bad, $name, $args) = _call_params($id, $params);
    return $bad if $bad;

    return rpc_error($id, JR_INVALID_PARAMS, "unknown tool: $name")
        unless $self->{catalog}->has_tool($name);

    my $result = eval { $self->{runner}->call($name, $args) };
    return _call_result($id, $result, $@);
}

sub _tools_list_async {
    my ($self, $id, $params, $ctx, $done) = @_;
    my $catalog = $self->{catalog};
    $catalog->refresh_async($ctx->{io}, sub {
        $done->(rpc_result($id, { tools => $catalog->tools // [] }));
    });
}

sub _tools_call_async {
    my ($self, $id, $params, $ctx, $done) = @_;

    my ($bad, $name, $args) = _call_params($id, $params);
    return $done->($bad) if $bad;

    my $catalog = $self->{catalog};
    my $go = sub {
        return $done->(rpc_error($id, JR_INVALID_PARAMS, "unknown tool: $name"))
            unless $catalog->has_tool($name);
        $self->{runner}->call_async($name, $args, $ctx, sub {
            my ($result, $err) = @_;
            $done->(_call_result($id, $result, $err));
        });
    };
    # has_tool builds the catalogue on first use; on the loop that first build
    # is fetched off the loop instead.
    return $go->() if $catalog->built;
    $catalog->refresh_async($ctx->{io}, sub { $go->() });
}

# (error response) or (undef, name, arguments) from tools/call params.
sub _call_params {
    my ($id, $params) = @_;
    my $name = $params->{name};
    return rpc_error($id, JR_INVALID_PARAMS, 'tools/call requires a string "name"')
        unless defined $name && !ref $name;
    my $args = ref $params->{arguments} eq 'HASH' ? $params->{arguments} : {};
    return (undef, $name, $args);
}

sub _call_result {
    my ($id, $result, $err) = @_;
    if ($err) {
        chomp $err;
        # A tool-execution failure is reported as a tool result with isError,
        # not as a JSON-RPC protocol error (per the MCP tools spec).
        return rpc_result($id, {
            content => [ { type => 'text', text => "tool execution failed: $err" } ],
            isError => JSON::PP::true,
        });
    }
    return rpc_result($id, $result);
}

1;
