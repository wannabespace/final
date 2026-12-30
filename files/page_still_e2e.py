"""Pages drawn unseen into their stills, on a real hidden window (page_still_e2e_tests.blood).

Runs the window at argv[1] in the scratch HOME argv[2] with a stand-in Claude Code whose reply is
$HOME/reply, shows it one page after another, and reads back what each run did (`stillstate`).
Prints a line for whatever is not so, then "ended".
"""
import os, select, signal, socket, subprocess, sys, threading, time

BIN, HOME = sys.argv[1:3]
PROJ, FINAL, BINS = HOME + "/proj/w", HOME + "/.final", HOME + "/.local/bin"
for d in (PROJ, FINAL, BINS):
    os.makedirs(d)

CLAUDE = r"""#!/usr/bin/python3
import json, os, sys
say = lambda o: print(json.dumps(o), flush=True)
for line in sys.stdin:
    if '"initialize"' in line:
        say({"type": "control_response", "response": {"subtype": "success", "request_id": "init", "response": {"models": [{"value": "haiku", "resolvedModel": "claude-haiku-4-5", "description": "Haiku 4.5"}]}}})
    elif '"type":"user"' in line:
        say({"type": "system", "subtype": "init", "model": "claude-haiku-4-5", "session_id": "e2e"})
        say({"type": "assistant", "message": {"role": "assistant", "content": [{"type": "text", "text": open(os.environ["HOME"] + "/reply").read()}], "usage": {"input_tokens": 1, "output_tokens": 1}}})
        say({"type": "result", "subtype": "success", "is_error": False, "duration_ms": 1, "total_cost_usd": 0})
"""
for name, body in [("claude", CLAUDE)] + [(n, "#!/bin/sh\nexit 1\n") for n in ("codex", "agy", "grok", "gemini")]:
    with open(f"{BINS}/{name}", "w") as f:
        f.write(body)
    os.chmod(f"{BINS}/{name}", 0o755)


def bad(what):
    print("bad:", what, flush=True)


# Whatever reaches this Mac's loopback from a page is a leak.
tcp, udp = socket.socket(), socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
tcp.bind(("127.0.0.1", 0))
tcp.listen(50)
PORT = tcp.getsockname()[1]
udp.bind(("127.0.0.1", PORT))
heard = []


def listen():
    while True:
        for s in select.select([tcp, udp], [], [])[0]:
            heard.append("tcp" if s is tcp else "udp")
            s.accept()[0].close() if s is tcp else s.recvfrom(99)


threading.Thread(target=listen, daemon=True).start()
socket.create_connection(("127.0.0.1", PORT)).close()
socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(b"x", ("127.0.0.1", PORT))
time.sleep(0.3)
if sorted(heard) != ["tcp", "udp"]:
    bad("the listener hears nothing")
heard.clear()


def page(name, body):
    with open(f"{PROJ}/{name}.html", "w") as f:
        f.write("<!doctype html><title>T</title>" + body)


ENV = {"HOME": HOME, "PATH": BINS + ":/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": os.environ.get("TMPDIR", "/tmp"), "FINAL_DEBUG": "1", "FINAL_HIDE": "1", "FINAL_OPEN": "none", "FINAL_COPY": "none", "FINAL_TERMINAL": "none", "FINAL_TRASH": ""}
win = None


def start(theme):
    global win
    win = subprocess.Popen([BIN, "--window", PROJ], env={**ENV, "FINAL_THEME": theme}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(6)


def put(line, rest):
    while os.path.exists(FINAL + "/inject"):
        time.sleep(0.05)
    with open(FINAL + "/inject.new", "w") as f:
        f.write(line + "\n")
    os.rename(FINAL + "/inject.new", FINAL + "/inject")
    time.sleep(rest)


def read(line, name):
    path = f"{FINAL}/{name}"
    if os.path.exists(path):
        os.remove(path)
    put(line, 0.2)
    for _ in range(30):
        if os.path.exists(path) and os.path.getsize(path):
            return open(path).read()
        time.sleep(0.1)
    return ""


def state():
    return {k: float(v) for k, v in (l.split("\t") for l in read("stillstate", "still").splitlines())}


def ask(text, rest):
    with open(HOME + "/reply", "w") as f:
        f.write(text)
    put("draft go", 0.2)
    put("send", rest)


ran = 0


def shows(name, want, rest=4, runs=1):
    """Shows the page `name`: `runs` more runs, the last ending in code `want`, with nothing left after."""
    global ran
    ask(f"![]({name}.html)", rest)
    s = state()
    ran += runs
    if s.get("ran") != ran or (runs and s.get("code") != want) or s.get("now") or s.get("left"):
        bad(f"{name}: {s}, wanted {ran} runs and {want}")
    last = read("shown", "shown").splitlines()[-1].split("\t")
    if last[3] != ("still" if want == 0 else "none drawn"):
        bad(f"{name} shows as {last}")
    return s


def kept():
    return sorted(os.listdir(FINAL + "/pictures"))


def end():
    win.terminate()
    win.wait()


try:
    start("light")
    # A page whose script draws it, kept for any theme; the same file again, and once more after a restart, is not run.
    page("plain", "<canvas id=c width=600 height=300></canvas><script>requestAnimationFrame(() => { const x = c.getContext('2d'); x.fillStyle = 'red'; x.fillRect(0, 0, 500, 200) })</script>")
    shows("plain", 0)
    if len(kept()) != 1 or not kept()[0].endswith(".png") or "-light" in kept()[0]:
        bad(f"plain kept as {kept()}")
    shows("plain", 0, 2, 0)
    # Written over, it is another page.
    page("plain", "<h1>Other words</h1>")
    shows("plain", 0)
    # One that follows the theme is kept for the one it was drawn in.
    page("themed", "<style>@media (prefers-color-scheme: dark) { body { background: #000; color: #fff } }</style><h1>Hi</h1>")
    shows("themed", 0)
    if sum("-light" in k for k in kept()) != 1:
        bad(f"themed kept as {kept()}")

    # The network, by every way a page has, and other places and files: it draws only if all are shut.
    url = f"http://127.0.0.1:{PORT}"
    with open(HOME + "/proj/up.txt", "w") as f:
        f.write("up")
    os.symlink("/etc/hosts", PROJ + "/link.txt")
    os.mkfifo(PROJ + "/pipe")
    page("net", f"""<link rel=preconnect href="{url}"><link rel=stylesheet href="{url}/css"><link rel=prefetch href="{url}/p"><img src="{url}/i"><iframe src="{url}/f"></iframe><script src="{url}/js"></script>
<form id=f action="{url}/form" method=post></form><div id=o></div><script>
let open_ = [], no = (n, p) => p.then(r => {{ if (r.ok !== false) open_.push(n) }}, () => {{}});
no('fetch', fetch('{url}/x')); no('hosts', fetch('link.txt')); no('up', fetch('../up.txt')); no('up2', fetch('/%2e%2e/up.txt')); no('fifo', fetch('pipe')); no('file', fetch('file:///etc/hosts'));
try {{ new WebSocket('ws://127.0.0.1:{PORT}') }} catch (e) {{}}
try {{ navigator.sendBeacon('{url}/b', 'x') }} catch (e) {{}}
try {{ const p = new RTCPeerConnection({{ iceServers: [{{ urls: 'stun:127.0.0.1:{PORT}' }}] }}); p.createDataChannel('x'); p.createOffer().then(d => p.setLocalDescription(d)); open_.push('rtc') }} catch (e) {{}}
const i = document.createElement('iframe'); document.body.append(i); if (i.contentWindow.RTCPeerConnection || i.contentWindow.speechSynthesis) open_.push('frame');
f.submit(); setTimeout(() => location = '{url}/go', 50); setTimeout(() => location = 'plain.html', 100); setTimeout(() => location.reload(), 150);
document.body.replaceChildren(); setTimeout(() => {{ if (!open_.length) document.body.innerHTML = '<h1>shut</h1>' }}, 700)
</script>""")
    shows("net", 0)
    if heard:
        bad(f"a page reached the network: {heard}")
    # What asks a person, sounds, or leaves something behind.
    page("asks", """<body><script>
let open_ = [], no = (n, p) => p && p.then(() => open_.push(n), () => {});
alert('x'); if (confirm('x') || prompt('x') || open('plain.html')) open_.push('dialog'); print();
if (window.speechSynthesis || window.SpeechSynthesisUtterance) open_.push('speech');
no('clipboard', navigator.clipboard && navigator.clipboard.writeText('x')); if (document.execCommand('copy')) open_.push('copy');
no('camera', navigator.mediaDevices && navigator.mediaDevices.getUserMedia({ video: true })); no('full', document.documentElement.requestFullscreen && document.documentElement.requestFullscreen());
if (window.webkit && webkit.messageHandlers && webkit.messageHandlers.blocked) open_.push('bridge');
const a = new AudioContext(), s = a.createOscillator(); s.connect(a.destination); s.start();
const l = document.createElement('a'); l.href = 'plain.html'; l.download = 'final-e2e.html'; document.body.append(l); l.click(); l.remove();
setTimeout(() => { if (a.state == 'running') open_.push('sound'); if (!open_.length) document.body.innerHTML = '<h1>shut</h1>' }, 700)
</script>""")
    shows("asks", 0)
    # A page moving for ever is taken as it is; one that never lets go, hoards memory or draws nothing is a chip.
    page("moving", "<h1 id=n></h1><script>let i = 0; setInterval(() => n.textContent = i++, 10)</script>")
    shows("moving", 0, 5)
    page("loop", "<h1>x</h1><script>for (;;) alert(1)</script>")
    if shows("loop", -2, 7)["took"] > 6000:
        bad("a page that loops was not ended in time")
    page("hoard", "<h1>x</h1><script>const a = []; function f() { for (let i = 0; i < 20; i++) { const b = new Uint8Array(1 << 25); b.fill(i + 1); a.push(b) } setTimeout(f) } f()</script>")
    if shows("hoard", -2, 6)["peak"] > 6000:
        bad("a page hoarded memory")
    page("empty", "<body>")
    shows("empty", -2, 5)
    if sum(k.endswith(".none") for k in kept()) != 3:
        bad(f"what cannot be drawn is not noted: {kept()}")
    # Written over as it is run: shown, but nothing kept for what the file is now.
    before = kept()
    page("swap", "<h1 id=n></h1><script>let i = 0; setInterval(() => n.textContent = i++, 10)</script>")
    ask("![](swap.html)", 2)
    page("swap", "<h1>Another</h1>")
    time.sleep(3)
    ran += 1
    if kept() != before:
        bad("a page written over as it was drawn is kept")
    # No one sees the window: nothing runs, one that runs is let go, and it is drawn once seen again.
    page("away", "<h1>Away</h1>")
    put("cover on", 0.3)
    ask("![](away.html)", 3)
    if state()["ran"] != ran:
        bad("a page ran with the window covered")
    put("cover off", 3)
    ran += 1
    if state()["ran"] != ran:
        bad(f"a page did not run once the window was seen: {state()}")
    page("half", "<h1 id=n></h1><script>let i = 0; setInterval(() => n.textContent = i++, 10)</script>")
    ask("![](half.html)", 2)
    put("cover on", 0.5)
    s = state()
    if s["code"] != -3 or s["left"]:
        bad(f"a page went on with the window covered: {s}")
    put("cover off", 5)
    ran += 2
    if state()["ran"] != ran or state()["code"] != 0:
        bad(f"a page let go was not drawn again: {state()}")
    # A local server is never run unasked.
    ask(f"![](http://localhost:{PORT}/)", 3)
    if state()["ran"] != ran or heard:
        bad("a local server was reached unasked")
    end()

    # Another start in the other theme: only the page near the sight that follows it is run.
    start("dark")
    ran = 0
    time.sleep(1)
    ran = state()["ran"]
    shows("plain", 0, 2, 0)
    shows("themed", 0)
    if not any("-dark" in k for k in kept()):
        bad(f"themed kept as {kept()}")
    if os.path.exists(os.path.expanduser("~/Downloads/final-e2e.html")):
        bad("a page downloaded")
    end()
except Exception as e:
    bad(repr(e))
finally:
    # This HOME's window and server, and nothing else, go as it ends.
    if win and win.poll() is None:
        end()
    for pid in subprocess.run(["pgrep", "-f", "--", "--serve"], capture_output=True, text=True).stdout.split():
        env = subprocess.run(["ps", "eww", "-o", "command=", "-p", pid], capture_output=True, text=True).stdout
        if f"HOME={HOME}" in env.split():
            os.kill(int(pid), signal.SIGTERM)
print("ended")
