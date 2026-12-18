#!/usr/bin/env python3
"""Local stand-in for the ctrl-exec API used by test/run.sh.

It checks credentials the way the real API does with a token-checking auth
hook: POST /run needs the token in the body, GET /status/<reqid> needs
"Authorization: Bearer <token>" (otherwise 404, like the real status auth
denial). Every request is appended to the log file ("run script=<name>
args=<json>" or "status auth=[<header>]").

POST /run executes the request on this machine:
  agent-file-receive   runs the real receiver script (argv from "args") and
                       returns its exit/stdout/stderr, exactly what the
                       executor would hand back for that run
  agent-file-transfer  stands in for the sending agent: builds a small
                       tar.gz and sends it to --dest with openssl s_client
Mode "sync" answers with the result inline; mode "async" answers with a
reqid only and serves the result from GET /status/<reqid>.

Environment:
  STUB_ADDR    when set, every per-host result carries "addr": <value>, as a
               0.14.8 dispatcher does (unset: no addr, like an older one)
  STUB_FAKE_FP when set, agent-file-receive runs nothing and reports this
               fingerprint (status calls answer pending)
  STUB_RECV_NAME when set, the receiver also answers to this entry name
               (as a second scripts.conf entry for the same script)
  STUB_SENDER  when set, agent-file-transfer runs this script (the real sender)
               with the request's args instead of the built-in stand-in
  STUB_LIST    when set, agent-file-list runs this script (the real lister)
  STUB_SEND_DELAY, STUB_START_DELAY
               seconds to wait before the sender runs, or before the answer to a
               receive call is given (a slow transfer, a slow agent)
  STUB_SEND_EDIT
               change what the sender reports: nosha, othersha, nosidecar; or
               answer as ctrl-exec does when it gave up waiting (readtimeout),
               has no such script (notpermitted) or is already running it (locked)
  STUB_LOSE    a receiver call with this flag runs, and its answer is lost
  STUB_REFUSE  a receiver call with this flag is not run and fails
  STUB_LOCKED  this many receiver calls are first refused as "locked", as the
               dispatcher does when the script is already running on that agent
  STUB_SOCKET  when set, listen on this unix socket instead of loopback TCP
               (the port file then holds the word "unix")

Writes its port to the port file once listening.
Usage: stub-api.py <token> <port-file> <log-file> <receive-script> [sync|async]
A <token> of "-" takes the token from STUB_TOKEN, so that it is on no command
line (the T-175 test looks for it in every process's).
"""
import json, os, re, socketserver, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN, PORTFILE, LOG, RECV = sys.argv[1:5]
MODE = sys.argv[5] if len(sys.argv) > 5 else "sync"
if TOKEN == "-":
    TOKEN = os.environ.get("STUB_TOKEN", "")
RESULTS, LOCK, SEQ = {}, threading.Lock(), [0]
ADDR, SOCK = os.environ.get("STUB_ADDR"), os.environ.get("STUB_SOCKET")
# receiver entry names: the default, plus one more when STUB_RECV_NAME is set
RECV_NAMES = {"agent-file-receive"} | ({os.environ["STUB_RECV_NAME"]} if os.environ.get("STUB_RECV_NAME") else set())

NO_RUN = {"readtimeout": "read timeout after 60s",
          "notpermitted": "script not permitted: not in scripts.conf"}
LOCKED = [int(os.environ.get("STUB_LOCKED", "0"))]


def edit_sender(code, out, err):
    how = os.environ.get("STUB_SEND_EDIT", "")
    if how == "nosha":
        out = re.sub(r"(?m)^sha256:.*\n", "", out)
    if how == "othersha":
        out = re.sub(r"(?m)^sha256:.*", "sha256:" + "0" * 64, out)
    if how == "nosidecar":
        out = re.sub(r"(?m)^sidecar:.*\n", "", out)
    return code, out, err


def log(line):
    with LOCK:
        with open(LOG, "a") as f:
            f.write(line + "\n")


def run_script(script, args):
    if script in RECV_NAMES and os.environ.get("STUB_FAKE_FP"):
        # a receiver that reports a fingerprint but runs nothing: the
        # certificate that answers on the port is then somebody else's
        if "--status" in args:
            return 0, "pending\n", ""
        return 0, "fingerprint:%s\nid:deadbeef00000000\n" % os.environ["STUB_FAKE_FP"], ""
    if script in RECV_NAMES:
        if os.environ.get("STUB_REFUSE") in args:
            return 1, "", "Error: refused by the test"
        if "--port" in args:
            time.sleep(float(os.environ.get("STUB_START_DELAY", "0")))
        p = subprocess.run([RECV] + args, capture_output=True, text=True,
                           stdin=subprocess.DEVNULL, timeout=60)
        out = p.stdout
        if os.environ.get("STUB_REPORT_FP") and "--port" in args:
            # the real listener, but a fingerprint that is not its own
            out = "".join("fingerprint:%s\n" % os.environ["STUB_REPORT_FP"]
                          if l.startswith("fingerprint:") else l
                          for l in out.splitlines(True))
        return p.returncode, out, p.stderr
    if script == "agent-file-transfer" and os.environ.get("STUB_SENDER"):
        how = os.environ.get("STUB_SEND_EDIT")
        if how in NO_RUN:
            return -1, "", "", NO_RUN[how]
        # the real sender, as the executor would run it on the sending agent
        time.sleep(float(os.environ.get("STUB_SEND_DELAY", "0")))
        p = subprocess.run([os.environ["STUB_SENDER"]] + args, capture_output=True,
                           text=True, stdin=subprocess.DEVNULL, timeout=60)
        return edit_sender(p.returncode, p.stdout, p.stderr)
    if script == "agent-file-list" and os.environ.get("STUB_LIST"):
        p = subprocess.run([os.environ["STUB_LIST"]] + args, capture_output=True,
                           text=True, stdin=subprocess.DEVNULL, timeout=60)
        return p.returncode, p.stdout, p.stderr
    if script == "agent-file-transfer":
        dest = args[args.index("--dest") + 1]
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "payload.txt"), "w") as f:
                f.write("hello\n")
            arc = os.path.join(d, "a.tar.gz")
            subprocess.run(["tar", "-czf", arc, "-C", d, "payload.txt"], check=True)
            with open(arc, "rb") as f:
                p = subprocess.run(
                    ["openssl", "s_client", "-connect", dest, "-quiet",
                     "-no_ign_eof", "-nocommands"],
                    stdin=f, capture_output=True, timeout=60)
            return p.returncode, "size:%d\n" % os.path.getsize(arc), ""
    return 127, "", "unknown script " + script


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _send(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        if not TOKEN or body.get("token") != TOKEN:
            self._send(200, {"ok": False, "error": "bad credentials", "code": 2})
            return
        script, args = body.get("script", ""), body.get("args", [])
        log("run script=%s args=%s" % (script, json.dumps(args)))
        with LOCK:
            locked = script in RECV_NAMES and LOCKED[0] > 0
            LOCKED[0] -= 1 if locked else 0
            if script == "agent-file-transfer" and os.environ.get("STUB_SEND_EDIT") == "locked":
                locked = True
        if locked:
            self._send(409, {"ok": False, "error": "locked", "code": 4,
                             "conflicts": [body["hosts"][0] + ":" + script]})
            return
        code, out, err, *error = run_script(script, args)
        if script in RECV_NAMES and os.environ.get("STUB_LOSE") in args:
            self._send(502, {"ok": False, "error": "lost by the test"})
            return
        with LOCK:
            SEQ[0] += 1
            reqid = "r%d" % SEQ[0]
        res = [{"host": body["hosts"][0], "exit": code, "stdout": out, "stderr": err}]
        if error:
            res[0]["error"] = error[0]
        if ADDR is not None:
            res[0]["addr"] = ADDR
        if MODE == "async":
            RESULTS[reqid] = res
            self._send(200, {"ok": True, "reqid": reqid, "mode": "async"})
        else:
            self._send(200, {"ok": True, "reqid": reqid, "results": res})

    def do_GET(self):
        auth = self.headers.get("Authorization", "")
        log("status auth=[%s]" % auth)
        reqid = self.path.rsplit("/", 1)[-1]
        if auth != "Bearer " + TOKEN or not TOKEN or reqid not in RESULTS:
            self._send(404, {"ok": False, "error": "not found"})
            return
        self._send(200, {"ok": True, "reqid": reqid, "mode": "async",
                         "complete": True, "results": RESULTS[reqid]})


class UnixServer(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


if SOCK:
    srv = UnixServer(SOCK, H)
    open(PORTFILE, "w").write("unix")
else:
    srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
    open(PORTFILE, "w").write(str(srv.server_port))
srv.serve_forever()
