#!/usr/bin/env python3
"""`final mcp` end to end, for mcp_e2e_tests.blood: mcp_e2e.py <final> <scratch HOME>.

The servers are stand-ins (mcp_e2e_server.py), on stdio and at 127.0.0.1. Prints a line for each thing that
did not hold, then "done".
"""
import hashlib, json, os, re, subprocess, sys, threading, time, urllib.error, urllib.parse, urllib.request

FINAL, HOME = sys.argv[1], os.path.realpath(sys.argv[2]).replace(os.sep, "/")
SERVER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mcp_e2e_server.py")
WEB = HOME + "/web"
# What nothing starts without on Windows, where a file has no mode either.
BASE = {k: os.environ[k] for k in ("SYSTEMROOT", "USERPROFILE", "PROGRAMFILES", "TEMP") if os.name == "nt"}
SECRETS = ["stand-in-value-one", "stand-in-value-two", "stand-in-access-", "stand-in-refresh-"]
said = []
sys.stdout.reconfigure(newline="\n")


def env(**more):
    return dict(BASE, **{"HOME": HOME, "PATH": os.environ["PATH"], "FINAL_DEBUG": "1", "FINAL_OPEN": "none"}, **more)


def private(path, mode):
    """Whether only the person may read what is at `path`."""
    return os.name == "nt" or os.stat(path).st_mode & 0o777 == mode


def run(*args, stdin="", **more):
    r = subprocess.run([FINAL, "mcp", *args], input=stdin, capture_output=True, encoding="utf-8", env=env(**more), cwd="/", timeout=90)
    said.append(r.stdout + r.stderr)
    return r


def holds(what, ok, seen=""):
    if not ok:
        print("%s: %r" % (what, seen))


def says(what, r, code, out=None, err=None):
    holds(what, r.returncode == code and (out is None or r.stdout == out) and (err is None or err in r.stderr), (r.returncode, r.stdout, r.stderr))


def log():
    return [json.loads(l) for l in open(WEB + "/log")]


def login(name, answer=None):
    """Signs in: the address it prints is opened as a browser would. `answer` changes where it comes back to."""
    p = subprocess.Popen([FINAL, "mcp", "login", name, "--json"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, encoding="utf-8", env=env())
    url = p.stdout.readline().strip()
    if url.startswith("http"):
        class Stay(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, *a):
                return None
        try:
            urllib.request.build_opener(Stay).open(url)
        except urllib.error.HTTPError as e:
            back = e.headers["Location"]
        for b in (answer(back) if answer else [back]):
            try:
                urllib.request.urlopen(b).read()
            except urllib.error.HTTPError:
                pass
        # The code and its proof are no secret once traded, and the address names neither token.
    out, err = p.communicate(timeout=30)
    said.append(url + out + err)
    return p.returncode, url, out, err


def main():
    os.makedirs(WEB)
    web = subprocess.Popen([sys.executable, SERVER, "http", WEB])
    try:
        while not os.path.exists(WEB + "/port"):
            time.sleep(0.05)
        checks("http://127.0.0.1:" + open(WEB + "/port").read())
    finally:
        web.kill()
    print("done")


def checks(at):
    says("no servers", run(), 0)
    for kind in ["now", "before", "strict"]:
        says("add " + kind, run("add", kind, "--", sys.executable, SERVER, "stdio", kind), 0, kind + " is added: ready, 8 tools.\n")
    for name, path in [("web", "/now"), ("events", "/now/sse"), ("old", "/before"), ("cut", "/before/cut")]:
        says("add " + name, run("add", name, at + path), 0, name + " is added: ready, 8 tools.\n")
    holds("the file", private(HOME + "/.final/mcp.json", 0o600))
    kept = {s["name"]: s["legacy"] for s in json.load(open(HOME + "/.final/mcp.json"))["servers"]}
    holds("the form each speaks is kept", kept == {"now": False, "before": True, "strict": True, "web": False, "events": False, "old": True, "cut": True}, kept)
    for name in kept:
        r = run("tools", name)
        holds(name + " lists every page", [l.split()[0] for l in r.stdout.splitlines()] == ["echo", "add", "pic", "fail", "slow", "die", "held", "where"], r.stdout)
        says(name + " text", run("call", name, "echo", '{"text": "a\\nb"}'), 0, "a\nb\n")
        says(name + " a word stays one where the schema says so", run("call", name, "echo", "text=12"), 0, "12\n")
        says(name + " structured", run("call", name, "add", "a=1", "b=2"), 0, 'The sum is known.\n{\n  "sum": 3\n}\n')
        says(name + " stdin", run("call", name, "add", "-", stdin='{"a": 4, "b": 5}'), 0, 'The sum is known.\n{\n  "sum": 9\n}\n')
        r = run("call", name, "pic")
        path = r.stdout.splitlines()[-1]
        holds(name + " picture", path.startswith(HOME + "/.final/mcp/") and path.endswith(".png") and open(path, "rb").read() == b"\x89PNG\r\n\x1a\nstand-in" and private(path, 0o600), r.stdout)
        says(name + " error", run("call", name, "fail"), 1, "", "It does not work today.")
        says(name + " unknown tool", run("call", name, "ech", "text=1"), 1, "", "did you mean echo?")
    says("a tool whole", run("tools", "web", "echo"), 0, 'echo\n\nSays it back.\nThe second line.\n\nInput schema:\n{\n  "type": "object",\n  "properties": {\n    "text": {\n      "type": "string"\n    }\n  }\n}\n')
    says("an argument in a header", run("call", "web", "where", "region=Zürich"), 0, "=?base64?WsO8cmljaA==?= Zürich\n")
    t = time.time()
    says("a timeout", run("call", "now", "slow", "--timeout", "2"), 1, "", "did not answer in time")
    says("a timeout over HTTP", run("call", "web", "slow", "--timeout", "2"), 1, "", "in time")
    holds("a timeout is kept to", time.time() - t < 10)
    says("a server that dies", run("call", "before", "die"), 1, "", "it ended: out of memory")
    holds("sessions are ended", any(l["method"] == "DELETE" for l in log()))
    # What may not be.
    says("http elsewhere", run("add", "x", "http://example.com/mcp"), 1, "", "http:// is only for this machine")
    says("a value typed", run("add", "x", "--env", "A=b", "--", "x"), 2, "", "takes a name alone")
    says("a name twice", run("add", "web", at + "/now"), 1, "", "already")
    for verb in ["add", "login", "logout", "remove"]:
        says(verb + " in a chat", run(verb, "web", FINAL_CHAT="c1"), 1, "", "is the person's to do")
    says("call in a chat", run("call", "web", "echo", "text=1", FINAL_CHAT="c1"), 0, "1\n")
    # Values.
    said_add = run("add", "holds", "--env", "STAND_IN_KEY", "--", sys.executable, SERVER, "stdio", "now", stdin=SECRETS[0] + "\n")
    says("add with a value", said_add, 0, "holds is added: ready, 8 tools.\n")
    says("the value reaches it", run("call", "holds", "held"), 0, hashlib.sha256(SECRETS[0].encode()).hexdigest() + "\n")
    says("add with a header", run("add", "key", at + "/key", "--header", "Authorization", stdin=SECRETS[1] + "\n"), 0, "key is added: ready, 8 tools.\n")
    says("the header reaches it", run("call", "key", "held"), 0, hashlib.sha256(SECRETS[1].encode()).hexdigest() + "\n")
    says("add without its value", run("add", "bare", "--env", "STAND_IN_KEY", "--", sys.executable, SERVER, "stdio", "now"), 0, "bare is added: needs STAND_IN_KEY. `final mcp login bare` signs in.\n")
    path = HOME + "/.final/mcp.json"
    was = open(path).read()
    open(path, "w").write(was.replace(at + "/key", at + "/now"))
    says("an address changed in the file gets no value", run("call", "key", "held"), 1, "", "needs a value for Authorization")
    open(path, "w").write(was)
    # Signing in.
    says("add one that wants a sign-in", run("add", "auth", at + "/auth"), 0, "auth is added: signed out. `final mcp login auth` signs in.\n")
    says("a call signed out", run("call", "auth", "echo", "text=1"), 1, "", "auth is signed out")
    code, url, out, err = login("auth", lambda back: [re.sub("state=[^&]*", "state=wrong", back), back.split("&iss=")[0].replace("/callback", "/other"), back])
    holds("a wrong state is not taken, the right one is", code == 0 and json.loads(out)["state"] == "ready", (code, out, err))
    q = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(url).query))
    holds("the address asked", q.get("scope") == "read offline_access" and q["redirect_uri"].startswith("http://127.0.0.1:") and len(q["state"]) == 43, q)
    says("a call signed in", run("call", "auth", "echo", "text=1"), 0, "1\n")
    says("more rights wanted", run("call", "auth", "fail"), 1, "", "does not reach that")
    code, url, out, err = login("auth", lambda back: [back.replace(urllib.parse.quote("/as", safe=""), "%2Felse")])
    holds("an answer from another issuer is refused", code == 1 and "came from someone else" in err, (code, out, err))
    holds("the rights wanted are asked for", "write" in url, url)
    open(WEB + "/lasts", "w").write("0")
    code, url, out, err = login("auth")
    open(WEB + "/lasts", "w").write("3600")
    before = len([l for l in log() if l.get("grant") == "refresh_token"])
    done = []
    many = [threading.Thread(target=lambda: done.append(run("call", "auth", "echo", "text=2"))) for _ in range(6)]
    [t.start() for t in many]
    [t.join() for t in many]
    holds("a token refused is renewed, for all at once", all(r.returncode == 0 and r.stdout == "2\n" for r in done), [(r.stdout, r.stderr) for r in done])
    holds("one renewal for six calls", len([l for l in log() if l.get("grant") == "refresh_token"]) - before == 1, before)
    # What is on a command line while a call runs.
    p = subprocess.Popen([FINAL, "mcp", "call", "auth", "slow", "--timeout", "4"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, encoding="utf-8", env=env())
    h = subprocess.Popen([FINAL, "mcp", "call", "holds", "slow", "--timeout", "4"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, encoding="utf-8", env=env())
    time.sleep(1.5)
    ps = subprocess.run(["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_Process).CommandLine"] if os.name == "nt" else ["ps", "-axo", "command"], capture_output=True, encoding="utf-8").stdout
    holds("curl was running", "-q -K -" in ps)
    holds("no secret in an argument", not any(s in ps for s in SECRETS), [l for l in ps.splitlines() if any(s in l for s in SECRETS)])
    p.communicate()
    h.communicate()
    says("one whose sign-in is in a private network", run("add", "inner", at + "/auth/inner"), 0)
    code, url, out, err = login("inner")
    holds("is not followed there", code == 1 and "no https address" in err, (code, out, err))
    says("one whose issuer is another", run("add", "liar", at + "/auth/liar"), 0)
    code, url, out, err = login("liar")
    holds("is not signed in to", code == 1 and "calls itself" in err, (code, out, err))
    rows = [json.loads(l) for l in run("--json").stdout.splitlines()]
    holds("how each stands", {r["name"]: r["state"] for r in rows}["liar"] == "signedout" and len(rows) == 13 and rows[0]["state"] == "ready", rows)
    # Nothing secret in a file but where secrets are kept, nor in anything said.
    keys = HOME + "/.final/keys"
    holds("the keys are the person's", private(keys, 0o700) and all(private(keys + "/" + k, 0o600) for k in os.listdir(keys)))
    for d, _, files in os.walk(HOME):
        for f in files:
            if d == keys or d.startswith(WEB):
                continue
            text = open(d + "/" + f, "rb").read()
            holds("no secret in " + f, not any(s.encode() in text for s in SECRETS))
    holds("no secret said", not any(s in t for t in said for s in SECRETS))
    says("logout", run("logout", "auth"), 0)
    says("signed out", run("call", "auth", "echo", "text=1"), 1, "", "auth is signed out")
    for name in ["key", "holds"]:
        says("remove", run("remove", name), 0)
    holds("what was kept went", os.listdir(keys) == [], os.listdir(keys))


main()
