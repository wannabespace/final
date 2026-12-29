#!/usr/bin/env python3
"""A stand-in MCP server for mcp_e2e_tests.blood: on stdio, or over HTTP on 127.0.0.1 with its own OAuth.

  mcp_e2e_server.py stdio now|before|strict|mute   now: 2026-07-28; before: 2025-11-25; strict: before, and
                                                   ends on anything before initialize; mute: says nothing
  mcp_e2e_server.py http <folder>                  writes <folder>/port, and each request it gets as a line of
                                                   <folder>/log; <folder>/lasts holds how long a token lasts

Over HTTP the path is the kind of server: /now, /now/sse, /before (a session, answers as events), /before/cut
(ends its stream early), /auth, /auth/inner (its sign-in is in a private network), /auth/liar (its issuer is
another), /key (wants a header).
"""
import base64, hashlib, http.server, json, os, sys, threading, time, urllib.parse

NOW, BEFORE = "2026-07-28", "2025-11-25"
PIC = base64.b64encode(b"\x89PNG\r\n\x1a\nstand-in").decode()


def obj(**props):
    return {"type": "object", "properties": props}


TOOLS = [
    {"name": "echo", "description": "Says it back.\nThe second line.", "inputSchema": obj(text={"type": "string"})},
    {"name": "add", "description": "Adds two numbers", "inputSchema": obj(a={"type": "integer"}, b={"type": "integer"})},
    {"name": "pic", "description": "A picture", "inputSchema": obj()},
    {"name": "fail", "description": "Fails", "inputSchema": obj()},
    {"name": "slow", "description": "Takes a minute", "inputSchema": obj()},
    {"name": "die", "description": "Ends the server", "inputSchema": obj()},
    {"name": "held", "description": "The hash of the secret it holds", "inputSchema": obj()},
    {"name": "where", "description": "The region as its header said it", "inputSchema": obj(region={"type": "string", "x-mcp-header": "Region"})},
]


def words(text, **more):
    return dict({"content": [{"type": "text", "text": text}]}, **more)


def call(name, a, head, secret):
    if name == "echo":
        return words(a.get("text", "") + ("" if isinstance(a.get("text", ""), str) else " (no string)"))
    if name == "add":
        s = {"sum": a["a"] + a["b"]}
        return words("The sum is known.", structuredContent=s)
    if name == "pic":
        return {"content": [{"type": "text", "text": "Here:"}, {"type": "image", "mimeType": "image/png", "data": PIC}]}
    if name == "fail":
        return words("It does not work today.", isError=True)
    if name == "slow":
        time.sleep(60)
    if name == "die":
        sys.stderr.write("out of memory\n")
        sys.stderr.flush()
        os._exit(3)
    if name == "held":
        return words(hashlib.sha256((secret or "").encode()).hexdigest())
    if name == "where":
        return words("%s %s" % (head.get("Mcp-Param-Region"), a.get("region")))
    return None


def answer(m, era, head={}, secret=None):
    """The answer to message m, or None for a notice."""
    if "id" not in m:
        return None
    method, p = m["method"], m.get("params", {})

    def err(code, text, **data):
        return {"jsonrpc": "2.0", "id": m["id"], "error": dict({"code": code, "message": text}, **({"data": data} if data else {}))}

    def ok(r):
        if era == NOW:
            r = dict(r, resultType="complete")
        return {"jsonrpc": "2.0", "id": m["id"], "result": r}

    if era == NOW:
        meta = p.get("_meta", {})
        if meta.get("io.modelcontextprotocol/protocolVersion") != NOW or "io.modelcontextprotocol/clientCapabilities" not in meta:
            return err(-32022, "Unsupported protocol version", supported=[NOW])
        if method == "server/discover":
            return ok({"supportedVersions": [NOW], "capabilities": {"tools": {}}})
    elif method == "initialize":
        return ok({"protocolVersion": BEFORE, "capabilities": {"tools": {}}, "serverInfo": {"name": "stand-in", "version": "1"}})
    if method == "tools/list":
        at = int(p.get("cursor", "0"))
        r = {"tools": TOOLS[at:at + 3]}
        if at + 3 < len(TOOLS):
            r["nextCursor"] = str(at + 3)
        return ok(r)
    if method == "tools/call":
        r = call(p["name"], p.get("arguments", {}), head, secret)
        return err(-32602, "Unknown tool: " + p["name"]) if r is None else ok(r)
    return err(-32601, "Method not found")


def stdio(kind):
    era = NOW if kind == "now" else BEFORE
    ready = era == NOW
    print("starting up, which is no message", flush=True)
    for line in sys.stdin:
        m = json.loads(line)
        if kind == "mute":
            continue
        if not ready and m.get("method") != "initialize":
            if kind == "strict":
                sys.stderr.write("expected initialize\n")
                sys.exit(1)
            if m.get("method") != "notifications/initialized" and "id" in m:
                print(json.dumps({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32602, "message": "Not initialized"}}), flush=True)
            continue
        ready = True
        if m.get("method") == "tools/call":
            # A request of the server's own, which is answered on the way.
            print(json.dumps({"jsonrpc": "2.0", "id": "p1", "method": "ping"}), flush=True)
            pong = json.loads(sys.stdin.readline())
            assert pong == {"jsonrpc": "2.0", "id": "p1", "result": {}}, pong
        r = answer(m, era, {}, os.environ.get("STAND_IN_KEY"))
        if r is not None:
            print(json.dumps(r), flush=True)


class Web(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    folder = ""
    clients, codes, tokens, refreshes, sessions = {}, {}, {}, {}, set()
    cut = {}
    lock = threading.Lock()

    def log_message(self, *a):
        pass

    def note(self, **k):
        with self.lock, open(self.folder + "/log", "a") as f:
            f.write(json.dumps(k) + "\n")

    def give(self, status, body, kind="application/json", **head):
        data = body.encode() if isinstance(body, str) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        for k, v in head.items():
            self.send_header(k.replace("_", "-"), v)
        self.end_headers()
        self.wfile.write(data)

    @property
    def me(self):
        return "http://127.0.0.1:%d" % self.server.server_address[1]

    def lasts(self):
        try:
            return int(open(self.folder + "/lasts").read())
        except OSError:
            return 3600

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = dict(urllib.parse.parse_qsl(u.query))
        self.note(method="GET", path=u.path)
        if u.path == "/.well-known/oauth-protected-resource/auth":
            return self.give(200, {"resource": self.me + "/auth", "authorization_servers": [self.me + "/as"], "scopes_supported": ["read"]})
        if u.path == "/.well-known/oauth-protected-resource/auth/liar":
            return self.give(200, {"resource": self.me + "/auth/liar", "authorization_servers": [self.me + "/liar"]})
        if u.path == "/.well-known/oauth-protected-resource/auth/inner":
            return self.give(200, {"resource": self.me + "/auth/inner", "authorization_servers": ["http://10.0.0.1/as"]})
        if u.path in ("/.well-known/oauth-authorization-server/as", "/.well-known/oauth-authorization-server/liar"):
            return self.give(200, {"issuer": self.me + "/as", "authorization_endpoint": self.me + "/authorize", "token_endpoint": self.me + "/token", "registration_endpoint": self.me + "/register", "code_challenge_methods_supported": ["S256"], "authorization_response_iss_parameter_supported": True, "scopes_supported": ["read", "offline_access"]})
        if u.path == "/authorize":
            assert q["code_challenge_method"] == "S256" and q["redirect_uri"] in self.clients[q["client_id"]] and q["resource"] == self.me + "/auth", q
            code = "code-%d" % len(self.codes)
            self.codes[code] = q
            back = urllib.parse.urlencode({"code": code, "state": q["state"], "iss": self.me + "/as"})
            return self.give(302, "", Location=q["redirect_uri"] + "?" + back)
        if u.path == "/before/cut" and self.headers.get("Last-Event-ID") in self.cut:
            r = self.cut.pop(self.headers["Last-Event-ID"])
            return self.give(200, "id: 2\r\ndata: %s\r\n\r\n" % json.dumps(r), "text/event-stream")
        self.give(404, {})

    def do_DELETE(self):
        self.note(method="DELETE", path=self.path, session=self.headers.get("MCP-Session-Id"))
        self.sessions.discard(self.headers.get("MCP-Session-Id"))
        self.give(200, {})

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        if self.path == "/register":
            c = json.loads(body)
            self.note(method="POST", path=self.path, type=c.get("application_type"))
            cid = "client-%d" % len(self.clients)
            self.clients[cid] = c["redirect_uris"]
            return self.give(201, {"client_id": cid, "token_endpoint_auth_method": "none"})
        if self.path == "/token":
            return self.token(dict(urllib.parse.parse_qsl(body)))
        m = json.loads(body)
        self.note(method="POST", path=self.path, asks=m.get("method"), auth=hashlib.sha256((self.headers.get("Authorization") or "").encode()).hexdigest()[:8] if self.headers.get("Authorization") else "")
        auth = (self.headers.get("Authorization") or "").replace("Bearer ", "")
        if self.path.startswith("/auth"):
            if self.tokens.get(auth, 0) < time.time():
                return self.give(401, {}, WWW_Authenticate='Bearer error="invalid_token", resource_metadata="%s/.well-known/oauth-protected-resource%s", scope="read"' % (self.me, self.path))
            if m.get("params", {}).get("name") == "fail":
                return self.give(403, {}, WWW_Authenticate='Bearer error="insufficient_scope", scope="write"')
        if self.path == "/key" and not auth:
            return self.give(401, {})
        if self.path.startswith("/before"):
            return self.before(m)
        if self.headers.get("MCP-Protocol-Version") != NOW or self.headers.get("Mcp-Method") != m["method"] or (m["method"] == "tools/call" and self.headers.get("Mcp-Name") != m["params"]["name"]):
            return self.give(400, {"jsonrpc": "2.0", "id": m.get("id"), "error": {"code": -32020, "message": "Header mismatch"}})
        r = answer(m, NOW, self.headers, auth)
        if self.path == "/now/sse":
            note = {"jsonrpc": "2.0", "method": "notifications/progress", "params": {}}
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
            self.wfile.write((": hello\n\nevent: message\ndata: %s\n\ndata: %s\n\n" % (json.dumps(note), json.dumps(r))).encode())
            self.wfile.flush()
            # The stream stays open: the answer ends the request, not its end.
            time.sleep(20)
            self.close_connection = True
            return
        self.give(404 if r.get("error", {}).get("code") == -32601 else 200, r)

    def before(self, m):
        sid = self.headers.get("MCP-Session-Id")
        if m.get("method") == "initialize":
            sid = "s%d" % (len(self.sessions) + 1)
            self.sessions.add(sid)
        elif sid is None:
            return self.give(400, {"jsonrpc": "2.0", "id": None, "error": {"code": -32000, "message": "Bad Request: no session"}})
        elif sid not in self.sessions:
            return self.give(404, {})
        elif self.headers.get("MCP-Protocol-Version") != BEFORE:
            return self.give(400, {})
        r = answer(m, BEFORE, self.headers)
        if r is None:
            return self.give(202, "")
        if self.path == "/before/cut" and m["method"] == "tools/call":
            self.cut["1"] = r
            return self.give(200, "id: 1\nretry: 50\ndata:\n\n", "text/event-stream")
        self.give(200, "event: message\r\ndata: %s\r\n\r\n" % json.dumps(r), "text/event-stream", MCP_Session_Id=sid)

    def token(self, f):
        self.note(method="POST", path="/token", grant=f.get("grant_type"), resource=f.get("resource"))
        assert f.get("resource") == self.me + "/auth", f
        if f["grant_type"] == "authorization_code":
            q = self.codes.pop(f["code"], None)
            proof = base64.urlsafe_b64encode(hashlib.sha256(f.get("code_verifier", "").encode()).digest()).decode().rstrip("=")
            if not q or q["code_challenge"] != proof or q["redirect_uri"] != f["redirect_uri"] or q["client_id"] != f["client_id"]:
                return self.give(400, {"error": "invalid_grant"})
        elif self.refreshes.pop(f.get("refresh_token"), None) is None:
            return self.give(400, {"error": "invalid_grant", "error_description": "used before"})
        n = len(self.tokens)
        access, refresh = "stand-in-access-%d" % n, "stand-in-refresh-%d" % n
        self.tokens[access] = time.time() + self.lasts()
        self.refreshes[refresh] = True
        # What it says of its end is late, so a call finds out by being refused.
        self.give(200, {"access_token": access, "refresh_token": refresh, "token_type": "Bearer", "expires_in": 3600})


if __name__ == "__main__":
    if sys.argv[1] == "stdio":
        stdio(sys.argv[2])
    else:
        Web.folder = sys.argv[2]
        s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Web)
        s.daemon_threads = True
        with open(Web.folder + "/port.part", "w") as f:
            f.write(str(s.server_address[1]))
        os.rename(Web.folder + "/port.part", Web.folder + "/port")
        s.serve_forever()
