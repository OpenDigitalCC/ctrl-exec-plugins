---
title: ctrl-exec-plugins - ctrl-exec-mcp
subtitle: A Model Context Protocol server bridging LLM agents to the ctrl-exec API
brand: odcc
---

# ctrl-exec-mcp

## Purpose

`ctrl-exec-mcp` exposes a ctrl-exec fleet to an MCP client (such as an LLM
agent) as a set of tools. Each allowlisted script becomes a tool; the client can
discover the available scripts and invoke them - but only ever the scripts an
operator has allowlisted, with the arguments an operator has described.

This is the security property that makes the bridge worthwhile: the **allowlist
and the per-script schema constrain the callable surface**. The model cannot
invent operations - it can only select an operator-approved script and fill
operator-defined argument fields. Identity is enforced by ctrl-exec's own auth
hook; the bridge adds no policy of its own, it only translates protocols.

```
MCP client  <--JSON-RPC-->  ctrl-exec-mcp  <--HTTP-->  ctrl-exec-api  -->  agents
(LLM agent)   stdio/HTTP     (this plugin)   mTLS-fronted    fleet
```

The bridge is a thin, stateless translation layer that runs on the control host
and consumes `ctrl-exec-api`. It speaks MCP over both **stdio** (the client
launches it as a subprocess) and **Streamable HTTP** (a networked endpoint).
`tools/list` reflects the live fleet; `tools/call` validates its arguments,
dispatches the run asynchronously, and polls for the result so a long-running
script is not bound by the API read timeout.

## Dependencies

- Perl 5 with core modules only: `JSON::PP`, `HTTP::Tiny`, `FindBin`, `POSIX`,
  and for the HTTP transport `IO::Select`, `IO::Socket::INET` and
  `Time::HiRes`. No CPAN modules.
- A reachable `ctrl-exec-api` (default `http://localhost:7445`) with at least one
  paired agent that has scripts in its allowlist - the tools the bridge exposes
  are exactly those scripts. With no reachable API or no allowlisted scripts, the
  bridge runs but advertises an empty tool list.

## Installation

Copy the plugin directory to the control host. There is no build step.

```bash
cp -r ce-api-plugins/ctrl-exec-mcp /opt/ctrl-exec-mcp
```

**Prerequisites.** Before connecting a client, confirm the API is reachable and
returns the scripts you expect:

```bash
curl -s http://localhost:7445/discovery | python3 -m json.tool   # hosts + scripts
```

If `hosts` is empty, pair an agent and add scripts to its `scripts.conf` first
(see the ctrl-exec `REFERENCE.md`). The bridge surfaces whatever discovery
returns.

Run it directly to check it starts:

```bash
/opt/ctrl-exec-mcp/ctrl-exec-mcp                                    # stdio (default)
CTRLEXEC_MCP_HTTP=127.0.0.1:7446 /opt/ctrl-exec-mcp/ctrl-exec-mcp   # Streamable HTTP
```

Most MCP clients launch the stdio form themselves as a subprocess; point the
client at the `ctrl-exec-mcp` path (see *Examples*). For networked clients, run
the HTTP form behind a reverse proxy that terminates TLS.

## Configuration

Configuration is by environment variable; no credentials are committed.

| Variable | Default | Purpose |
| --- | --- | --- |
| `CTRLEXEC_API_URL` | `http://localhost:7445` | Base URL of `ctrl-exec-api`. |
| `CTRLEXEC_TOKEN` | (none) | Auth token for the **stdio** transport (the operator's identity). |
| `CTRLEXEC_TIMEOUT` | `300` | Seconds to poll an async run before giving up. |
| `CTRLEXEC_MCP_HTTP` | (unset) | If set to `[host:]port`, serve Streamable HTTP instead of stdio. |
| `CTRLEXEC_MCP_REFRESH` | `0` | Poll discovery every N seconds and push `tools/list_changed` when the tool set changes (`0` = off). On HTTP, pushed on the session's `GET` stream, only sessions holding one are polled, and N is at least 30. |
| `CTRLEXEC_MCP_KEEPALIVE` | `15` | HTTP: seconds between keep-alive comment lines on an open SSE stream. |
| `CTRLEXEC_MCP_ALLOWED_ORIGINS` | (none) | HTTP: comma-separated browser origins (`scheme://host[:port]`, exact match, host case-insensitive) allowed to reach the bridge. A request carrying any other `Origin` is refused with `403`; with none listed, every request that carries an `Origin` is refused. Requests without `Origin` (non-browser clients) are unaffected. |
| `CTRLEXEC_MCP_POLL_INTERVAL` | `2` | Seconds between `GET /status` polls of a running job (both transports). |
| `CTRLEXEC_MCP_MAX_CONNS` | `64` | HTTP: open connections at once; one more is answered `503`. |
| `CTRLEXEC_MCP_IDLE_TIMEOUT` | `30` | HTTP: seconds a connection may go without sending a byte of its request (then `408`), or without reading its response (then closed). |
| `CTRLEXEC_MCP_API_TIMEOUT` | `30` | HTTP: seconds each ctrl-exec API call (discovery, dispatch, one status poll) may take; past it the call fails. |
| `CTRLEXEC_MCP_MAX_WORKERS` | `8` | HTTP: ctrl-exec API calls in flight at once; more wait their turn (within their `CTRLEXEC_MCP_API_TIMEOUT`). |

Host lists and script names are never hardcoded; they are discovered at runtime.
**Identity flows from the transport to the API:** on stdio the bridge forwards
`CTRLEXEC_TOKEN` as the single operator identity; on HTTP each session is bound
to the token from its `Authorization: Bearer` header, so the HTTP client's own
identity is forwarded. Either way ctrl-exec's auth hook remains the single policy
point - the bridge adds no access control of its own.

To make a script appear as a *typed* tool (named, documented arguments), give it
a schema sidecar on the agent - see *How scripts become tools* below.

## How scripts become tools

On each `tools/list` the bridge calls `GET /discovery`, then synthesises tools:

- **One tool per allowlisted script.** The tool name is the script name.
- **Untyped by default.** A script with no schema sidecar becomes a tool that
  takes `hosts` (which agents to run on) and `args` (a positional string array):

  ```json
  { "name": "env-dump",
    "inputSchema": { "type": "object", "properties": {
      "hosts": { "type": "array", "items": { "type": "string", "enum": ["web-01","web-02"] } },
      "args":  { "type": "array", "items": { "type": "string" } } } } }
  ```

- **Typed when the script has a schema sidecar.** To implement a typed tool, drop
  a `<script>.schema.json` file next to the script on the agent (the agent
  advertises it via discovery). Given
  `/opt/ctrl-exec-scripts/check-disk.sh.schema.json`:

  ```json
  { "version": "2",
    "description": "Check disk usage against a threshold",
    "read_only": true,
    "arguments": { "type": "object",
      "properties": { "threshold": { "type": "integer", "minimum": 1, "maximum": 100 } } },
    "argv": [ { "arg": "threshold" } ] }
  ```

  the bridge exposes a typed tool - the `arguments` become the tool's named
  inputs, `description` and the `read_only`/`destructive`/`idempotent` flags
  become the tool description and MCP annotations, and `argv` maps the named
  inputs onto the script's positional arguments. The full sidecar format,
  version rule, and security properties are documented in the ctrl-exec
  repository at
  [`docs/SCHEMA-SIDECAR.md`](https://github.com/OpenDigitalCC/ctrl-exec/blob/main/docs/SCHEMA-SIDECAR.md).

- **Versioned across the fleet.** If the same script carries different schema
  versions on different hosts, it splits into `name@<version>` tools, each scoped
  (via its `hosts` enum) to the hosts running that version, so drift is visible
  rather than silently merged.

`hosts` is optional on every tool: omit it to target all hosts running that
tool's version, or pass a subset (it is validated against the tool's host set).

## Examples

**Connect an MCP client over stdio** (e.g. Claude Desktop) - the client launches
the bridge as a subprocess:

```json
{
  "mcpServers": {
    "ctrl-exec": {
      "command": "/opt/ctrl-exec-mcp/ctrl-exec-mcp",
      "env": {
        "CTRLEXEC_API_URL": "http://localhost:7445",
        "CTRLEXEC_TOKEN": "operator-token"
      }
    }
  }
}
```

**A full tools/call.** Having listed tools, the client invokes one by name with
the arguments the schema declares (`hosts` plus the named inputs):

```jsonc
// --> request
{ "jsonrpc": "2.0", "id": 5, "method": "tools/call",
  "params": { "name": "check-disk", "arguments": { "hosts": ["web-01"], "threshold": 90 } } }

// <-- response: per-host outcome as text, with structuredContent for machines
{ "jsonrpc": "2.0", "id": 5, "result": {
    "content": [ { "type": "text", "text": "Request a1b2...\n[web-01] done (exit 0)\nOK: disk usage 42%" } ],
    "isError": false,
    "structuredContent": { "reqid": "a1b2...", "complete": true,
      "hosts": { "web-01": { "status": "done", "exit": 0, "stdout": "OK: disk usage 42%\n", "stderr": "" } } } } }
```

`isError` is set only on total failure (no host succeeded, a dispatch error, or
a timeout); a partial success returns `isError: false` with the failing hosts
shown in the text and `structuredContent`.

**Drive stdio by hand** for a quick check - one JSON-RPC message per line:

```bash
printf '%s\n%s\n%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  | CTRLEXEC_TOKEN=operator-token ./ctrl-exec-mcp
```

**Streamable HTTP.** `initialize` returns an `Mcp-Session-Id` header that
subsequent requests must carry; the `Authorization` token is the caller's
ctrl-exec identity:

```bash
CTRLEXEC_MCP_HTTP=127.0.0.1:7446 ./ctrl-exec-mcp &

curl -si -X POST http://127.0.0.1:7446/ \
  -H 'Authorization: Bearer my-token' -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
# -> 200 with header: Mcp-Session-Id: <id>

curl -s -X POST http://127.0.0.1:7446/ \
  -H 'Mcp-Session-Id: <id>' -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
```

**Progress over HTTP.** A `tools/call` that carries a `progressToken`, from a
client that accepts `text/event-stream`, is answered as an SSE stream: a
`notifications/progress` event each time more of the targeted hosts finish
(from 0 at the first poll), then the response as the last event. Without the
token, or without `text/event-stream` in `Accept`, the response is plain JSON as
before.

```bash
curl -sN -X POST http://127.0.0.1:7446/ \
  -H 'Mcp-Session-Id: <id>' -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"check-disk","arguments":{},"_meta":{"progressToken":"p1"}}}'
# event: message
# data: {"jsonrpc":"2.0","method":"notifications/progress","params":{"progressToken":"p1","progress":0,"total":2,"message":"request a1b2...: 0 of 2 hosts finished"}}
#
# event: message
# data: {"jsonrpc":"2.0","method":"notifications/progress","params":{"progressToken":"p1","progress":2,"total":2,"message":"request a1b2...: 2 of 2 hosts finished"}}
#
# event: message
# data: {"jsonrpc":"2.0","id":3,"result":{...}}
```

**The GET stream.** With `CTRLEXEC_MCP_REFRESH` set, a session that holds a
`GET` stream receives `notifications/tools/list_changed` when its tool set
changes; keep-alive comments (`: keepalive`) arrive meanwhile.

```bash
CTRLEXEC_MCP_REFRESH=60 CTRLEXEC_MCP_HTTP=127.0.0.1:7446 ./ctrl-exec-mcp &

curl -sN http://127.0.0.1:7446/ -H 'Mcp-Session-Id: <id>' -H 'Accept: text/event-stream'
# event: message
# data: {"jsonrpc":"2.0","method":"notifications/tools/list_changed"}
```

## Troubleshooting

- **No tools listed.** The bridge surfaces whatever `GET /discovery` returns.
  Check the API is reachable (`curl $CTRLEXEC_API_URL/discovery`), that an agent
  is paired with scripts in its allowlist, and that the token is authorised - the
  auth hook can deny discovery, yielding an empty list.
- **A tool is untyped (just `args`).** That script has no schema sidecar; add one
  on the agent (see *How scripts become tools*).
- **`tools/call` returns `isError` with "Invalid arguments".** The arguments
  failed the tool's schema or named a host outside the tool's set; the message
  lists each problem. Fix the arguments and retry.
- **HTTP request returns 404.** The session expired or the `Mcp-Session-Id`
  header is missing; send `initialize` again to mint a new session.
- **HTTP request returns 403.** It carried an `Origin` header (it came from a
  browser) that is not in `CTRLEXEC_MCP_ALLOWED_ORIGINS`; the bridge logs one
  `refused request from Origin ...` line per refusal. Add the page's exact
  origin if a browser client is meant to reach the bridge. The startup line
  says how many origins are allowed, and a malformed entry is reported and
  ignored.
- **`GET` returns 406 or 429.** A `GET` opens the server-to-client SSE stream:
  it needs `Accept: text/event-stream` (406 without it) and a session holds at
  most two (429 beyond); close one first.
- **HTTP request returns 408, 413, 431 or 503.** The request was refused by a
  transport limit (see *HTTP concurrency and limits*): it was not completed
  within `CTRLEXEC_MCP_IDLE_TIMEOUT`, its body is over 1 MiB, its header over
  16 KiB or 100 lines, or `CTRLEXEC_MCP_MAX_CONNS` connections are already open.
- **`tools/call` returns `dispatch failed (HTTP 599): ctrl-exec API call: timed
  out after 30s`.** The API did not answer the dispatch within
  `CTRLEXEC_MCP_API_TIMEOUT` (HTTP transport). Check the API is up and
  answering; raise the timeout if it is slow under load.
- **A long run never returns.** It exceeded `CTRLEXEC_TIMEOUT`; raise it, or run
  the script faster. The agent keeps running the job regardless (ctrl-exec async).

## Architecture

The bridge is a handful of small Perl modules under `lib/CtrlExecMCP/` plus the
`ctrl-exec-mcp` entry point. The design separates the MCP protocol core from the
ctrl-exec backends behind two injected seams (a *catalogue* and a *runner*), so
the protocol is testable in isolation and the backends are swappable.

| Component | Responsibility |
| --- | --- |
| `ctrl-exec-mcp` | Entry point. Selects the transport (stdio vs HTTP), holds the `build_server($token)` factory, runs the stdio `select`/`sysread` loop, and wires the HTTP listener, event loop and transport together. |
| `CtrlExecMCP::Loop` | The HTTP transport's single-process event loop: `IO::Select` readiness, timers, and workers - each ctrl-exec API call runs in a short-lived child process whose result returns over a pipe. |
| `CtrlExecMCP::Transport::HttpServer` | HTTP on the loop: accept, incremental request reading with the size and idle limits, incremental response writing, cancellation when a client goes away. |
| `CtrlExecMCP::JsonRpc` | JSON-RPC 2.0 framing and the standard error codes. Pure data. |
| `CtrlExecMCP::Server` | The MCP dispatcher: `initialize`, `ping`, `tools/list`, `tools/call`, gated on initialize. Holds an injected catalogue + runner; `poll_list_changed` drives the optional notification. Knows nothing about HTTP or sockets. |
| `CtrlExecMCP::Discovery` | Client for `GET /discovery` → the hosts map. |
| `CtrlExecMCP::Catalog` | Versioned tool synthesis from discovery (`list_tools`/`has_tool`/`tool`/`refresh`) and the tool-name → script/hosts/argv index. |
| `CtrlExecMCP::Api` | Client for async dispatch (`POST /run`) and polling (`GET /status`). |
| `CtrlExecMCP::Runner` | `tools/call` execution: validate, render `argv`, dispatch, poll, shape the per-host result. |
| `CtrlExecMCP::Validate` | The pragmatic JSON Schema subset validator. |
| `CtrlExecMCP::Transport::Http` | Streamable HTTP sessions and the per-client `Authorization: Bearer` → token identity mapping; the per-session `GET` streams, progress on a `tools/call` response, and the `tools/list_changed` check. |

**Request lifecycle.** A transport reads a JSON-RPC message and calls
`Server->handle($msg)`. `tools/list` asks the catalogue (which re-queries
discovery and synthesises tools); `tools/call` hands off to the runner, which
validates the arguments, renders the script's `argv`, dispatches via the API
async path, polls `/status`, and shapes the result. The transport writes the
response back. On HTTP, each session gets its own `Server` (and thus its own
catalogue/runner) wired to that client's token by `build_server`, and the same
steps run through `Server->handle_async`: each discovery, dispatch and status
call goes to a loop worker and the pause between polls is a loop timer, so the
response is written when the last step calls back.

**Seams for extension.**

- Add an MCP method by adding a branch in `Server->handle`.
- Change how scripts map to tools by editing `Catalog` (synthesis) - the rest is
  unaffected.
- Support another transport by writing one that reads messages and calls
  `Server->handle`; the protocol core is transport-agnostic.
- The catalogue, runner, HTTP agents (`Discovery`/`Api`), and the runner's clock
  and sleep are all injected, which is how the test suite exercises every path
  without networking or waiting.

**Tests.** `t/` mirrors `lib/`, one file per module, each using fakes for the
injected collaborators. `t/http-concurrency.t` and `t/stdio.t` run the entry
point itself on an ephemeral `127.0.0.1` port (or stdio) in front of a fake
ctrl-exec API (`t/lib/`), with a handful of clients and delays of a few
seconds. Run them with:

```bash
prove -Ilib t/
```

## Limitations

- **Scope: MCP tools only.** Resources, prompts, and sampling are not exposed.
- **`tools/list_changed`.** `tools/list` always re-queries discovery, so it is
  current on demand. Proactive `tools/list_changed` push is opt-in via
  `CTRLEXEC_MCP_REFRESH=<seconds>`: the server then polls discovery on that
  interval and notifies the client when the synthesised tool set actually
  changes (a version-label change that does not alter the tools is not a
  change); each `tools/list` also moves the baseline. It is off by default to
  avoid imposing periodic fleet-wide discovery load, and `listChanged` is
  advertised only when it is on. On **stdio** the notification is written to
  stdout. On **HTTP** it goes on the session's `GET` stream: only sessions
  holding a stream are polled (each at most once per interval), the interval is
  at least 30 seconds (a lower value is raised, with a warning), a session's
  first poll only sets its baseline if it has never listed, and a change found
  while no stream is open is not queued - a client that reconnects should
  re-list.
- **HTTP server-initiated messages.** `notifications/progress` goes on the
  `POST` response of a `tools/call` that asked for it, and
  `notifications/tools/list_changed` on the `GET` stream; there are no other
  server-to-client messages. Streams carry no event ids, so a dropped stream is
  not resumed and `Last-Event-ID` is ignored. At most two `GET` streams per
  session (`429` beyond); each message goes on one of them. A stream ends when
  its client disconnects, when the session is deleted (`DELETE`) or evicted, or
  when the client stops reading (`CTRLEXEC_MCP_IDLE_TIMEOUT` without write
  progress, or over 1 MiB queued).
- **HTTP concurrency and limits.** The HTTP transport is a single-process event
  loop: sessions live in its memory, and it serves many clients at once - a
  long `tools/call` waits on the loop while it polls, and other clients are
  answered meanwhile. Each ctrl-exec API call (discovery, the dispatch, each
  `/status` poll) runs in a short-lived worker process, so a slow or hung API
  never stalls the loop; at most `CTRLEXEC_MCP_MAX_WORKERS` run at once, and
  each is killed and reported as failed after `CTRLEXEC_MCP_API_TIMEOUT`
  seconds (timed from when it was asked for). A failed discovery yields an
  empty tool list, a failed dispatch a `dispatch failed (HTTP 599)` tool error,
  a failed poll is retried at the next interval - as when the API is
  unreachable. One request per connection (`Connection: close`). Limits: a
  request header of at most 16 KiB and 100 lines (`431`), a body of at most
  1 MiB (`413`), `CTRLEXEC_MCP_MAX_CONNS` connections (`503`), and
  `CTRLEXEC_MCP_IDLE_TIMEOUT` seconds to send the request (`408`) or to keep
  reading the response (closed). A client that closes its connection while its
  request is in flight cancels it: no further polls are made (the job itself
  keeps running on the agents, as any ctrl-exec async run does). This applies
  as well to a client that half-closes its side after sending. Work on the
  bridge host grows with concurrency: one worker process per API call, so one
  per running `tools/call` every `CTRLEXEC_MCP_POLL_INTERVAL` seconds. There is no built-in TLS - terminate TLS at a reverse proxy.
- **Argument validation.** `tools/call` checks the requested hosts against the
  tool's host set and validates the named arguments against the tool's schema
  (types, enum/const, required, numeric and length bounds, array items, closed
  objects) before dispatch, failing fast with a clear message. This is a
  pragmatic JSON Schema subset, not a full validator; the agent's allowlist and
  auth hook remain the authoritative controls regardless.
- **Browser origins.** The Streamable HTTP transport requires the server to
  validate `Origin`, because a web page can otherwise reach a bridge on
  `127.0.0.1` through DNS rebinding (the attacker's name re-resolves to the
  local address, so the browser's request carries the attacker's `Origin` but
  arrives at the bridge). The bridge refuses with `403` - before any session
  lookup, `initialize`, `GET` stream or `DELETE` - every request whose `Origin`
  is not listed in `CTRLEXEC_MCP_ALLOWED_ORIGINS`, and by default lists none.
  Requests without `Origin` are not affected, so non-browser clients behave as
  before. Binding to `127.0.0.1` remains the first protection.
- **Session ids.** A session id is 16 bytes from `/dev/urandom`. If it cannot
  supply them, `initialize` fails with a `500` JSON-RPC error and a line on
  stderr; no session is created and none is evicted. There is no weaker
  fallback.
- **Identity.** The bridge performs no access control of its own; an
  unauthenticated transport (e.g. stdio on a shared host) inherits whatever the
  operator's `CTRLEXEC_TOKEN` permits. Protect the API and the token accordingly.
