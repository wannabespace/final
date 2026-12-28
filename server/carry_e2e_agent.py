#!/usr/bin/python3
"""A stand-in for each agent's CLI (its name says which), for server/carry_e2e_tests.blood.

It speaks its CLI's own protocol on stdio and plays a model that knows only what its session holds: the
commands it ran there, and those the note a session begins with tells it of. Told to work, it runs the
first of STEPS commands it does not know to be done, each with a large output, until all are. What it is
given and does goes to $HOME/log/<chat>, a JSON line each; a file $HOME/slow makes it dwell where a test
stops the server, and $HOME/mode says how it takes an interrupt when not as it should: "ignore" (nothing
comes of it), "refuse" (it answers an error, where its protocol answers one), "fail" (the turn ends as
failed), "die" (it exits) or "lose" (it exits, and has no such session after). A context past its window it refuses, as the makers do.
"""
import json, os, queue, re, sys, threading, time

NAME = os.path.basename(sys.argv[0])
HOME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[0]))))
CHAT = os.environ.get("FINAL_CHAT", "")
STEPS, WINDOW = 12, 200000
# What a session holds from the start, in tokens, and how many bytes of a command's output reach it: each
# comes to its line with room left for a hand-over.
BEGINS, OUTPUT = {"codex": (120000, 40000), "grok": (10000, 120000)}.get(NAME, (60000, 120000))
lock = threading.Lock()


def log(what, **more):
    if CHAT:
        with lock, open(os.path.join(HOME, "log", CHAT), "a") as f:
            f.write(json.dumps({"what": what, "agent": NAME, **more}) + "\n")


def say(o):
    sys.stdout.write(json.dumps(o) + "\n")
    sys.stdout.flush()


def mode():
    try:
        with open(os.path.join(HOME, "mode")) as f:
            return f.read()
    except OSError:
        return ""


def dwell(s):
    time.sleep(s * (4 if os.path.exists(os.path.join(HOME, "slow")) else 1))


class Session:
    def __init__(self, sid=None):
        self.id = sid or "%s-%d" % (NAME, time.time_ns())
        self.done, self.context = [], BEGINS
        if sid:
            with open(self.path()) as f:
                self.done, self.context = json.load(f)
        self.save()

    def path(self):
        return os.path.join(HOME, "log", "session-" + self.id)

    def save(self):
        with open(self.path(), "w") as f:
            json.dump([self.done, self.context], f)


class Agent:
    """What the protocols share: the model. Each gives begin, context, text, tool, result and end."""

    def __init__(self):
        self.stop, self.session = threading.Event(), None
        self.turns = queue.Queue()
        threading.Thread(target=self.work, daemon=True).start()

    def interrupted(self):
        """Takes an interrupt: true when it answers that it does."""
        log("interrupt")
        if mode() not in ("ignore", "refuse"):
            self.stop.set()
        return mode() != "refuse"

    def work(self):
        while True:
            text, about = self.turns.get()
            self.stop.clear()
            self.begin(about)
            cut = self.turn(text)
            log("end", cut=cut)
            self.end(cut, about)

    def turn(self, text):
        s = self.session
        note, _, said = text.partition("The next message:\n\n")
        if not said:
            note, said = "", text
        log("got", session=s.id, note=note, said=said)
        # What a new session is told it did.
        for m in re.finditer(r"You ran: step-(\d+)\n  (?:Output:|\(It ended)", note):
            s.done.append(int(m.group(1)))
        # One whose end the note says was not seen, or the one it says may be missing, it looks for before
        # it runs it again; more than one missing it was not told of.
        if note:
            with open(os.path.join(HOME, "log", CHAT)) as f:
                ended = {int(x) for x in re.findall(r'"ended".*"step": (\d+)}', f.read())}
            told = {int(x) for x in re.findall(r"You ran: step-(\d+)\n  \(Its end was not seen", note)}
            told_done = set(s.done) | {int(x) for m in re.findall(r"HANDOVER done: ([\d, ]*)\.", note) for x in m.split(",") if x.strip()}
            missing = ended - told_done - told
            s.done += ended & told
            if len(missing) == 1 and "may be missing here" in note:
                s.done += missing
        for m in re.finditer(r"HANDOVER done: ([\d, ]*)\.", note):
            s.done += [int(x) for x in m.group(1).split(",") if x.strip()]
        s.save()
        self.context(s.context)
        if "[final] Your context holds" in said:
            dwell(0.4)
            if self.stop.is_set():
                return True
            self.text("HANDOVER done: %s. Next: go on with the steps." % ", ".join(str(x) for x in sorted(set(s.done))))
            s.context += 2000
            s.save()
            self.context(s.context)
            dwell(0.3)
            return False
        if "work" in said:
            first = "first part" in said
            for k in range(1, STEPS + 1):
                if k in s.done:
                    continue
                if self.stop.is_set():
                    if mode() in ("die", "lose"):
                        os._exit(1)
                    # The CLI takes a moment to end a turn it interrupts.
                    dwell(0.3)
                    return True
                tid = "call-%d" % time.time_ns()
                self.tool(tid, "step-%d" % k)
                log("ran", step=k)
                time.sleep(1.5 if mode() in ("ignore", "refuse") else 0.1)
                log("ended", step=k)
                s.done.append(k)
                s.context += OUTPUT // 4
                s.save()
                self.result(tid, "step-%d\n" % k + "x" * OUTPUT)
                self.context(s.context)
                time.sleep(0.25)
                if s.context > WINDOW:
                    return "full"
                if first and s.context >= WINDOW * 3 // 4:
                    self.text("The first part is done.")
                    return False
            self.text("All steps done.")
        else:
            self.text("Heard: " + said[-60:])
        return False


class Claude(Agent):
    def begin(self, about):
        say({"type": "user", "isReplay": True, "message": {"role": "user", "content": [{"type": "text", "text": "x"}]}})
        if not self.session:
            a = sys.argv
            if mode() == "lose" and "--resume" in a:
                say({"type": "result", "subtype": "error_during_execution", "is_error": True, "startup_failure_reason": "resume_target_not_found", "errors": ["No conversation found"]})
                os._exit(1)
            self.session = Session(a[a.index("--resume") + 1] if "--resume" in a else None)
        say({"type": "system", "subtype": "init", "model": "claude-haiku-4-5", "session_id": self.session.id})
        self.used = 0

    def message(self, content):
        say({"type": "assistant", "message": {"role": "assistant", "content": content, "usage": {"input_tokens": 10, "cache_read_input_tokens": self.used - 10}}})

    def context(self, n):
        self.used = n
        self.message([])

    def text(self, t):
        self.message([{"type": "text", "text": t}])

    def tool(self, tid, command):
        self.message([{"type": "tool_use", "id": tid, "name": "Bash", "input": {"command": command, "description": command}}])

    def result(self, tid, out):
        say({"type": "user", "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": tid, "content": out, "is_error": False}]}})

    def end(self, cut, about):
        why = {"result": "Prompt is too long"} if cut == "full" else {}
        say({"type": "result", "subtype": "error_during_execution" if cut else "success", "is_error": bool(cut), **why, "duration_ms": 1000, "total_cost_usd": 0.001,
             "model_usage_since_last_result": {"claude-haiku-4-5": {"inputTokens": 10, "outputTokens": 5, "cacheReadInputTokens": self.used, "cacheCreationInputTokens": 0, "contextWindow": WINDOW, "costUSD": 0.001}}})

    def read(self, o):
        if o.get("type") == "control_request":
            sub = o["request"]["subtype"]
            if sub == "interrupt" and not self.interrupted():
                say({"type": "control_response", "response": {"subtype": "error", "request_id": o["request_id"], "error": "Not now"}})
                return
            models = {"models": [{"value": "haiku", "resolvedModel": "claude-haiku-4-5", "description": "Haiku 4.5 · Stub"}]}
            say({"type": "control_response", "response": {"subtype": "success", "request_id": o["request_id"], "response": models if sub == "initialize" else {}}})
        elif o.get("type") == "user":
            c = o["message"]["content"]
            self.turns.put((c if isinstance(c, str) else next(b["text"] for b in c if b["type"] == "text"), None))


class Rpc(Agent):
    def answer(self, o, result):
        say({"jsonrpc": "2.0", "id": o["id"], "result": result})

    def refuse(self, o, why):
        say({"jsonrpc": "2.0", "id": o["id"], "error": {"code": -32603, "message": why}})

    def note(self, method, params):
        say({"jsonrpc": "2.0", "method": method, "params": params})


class Codex(Rpc):
    def begin(self, about):
        self.tid = "turn-%d" % time.time_ns()
        self.answer(about, {"turn": {"id": self.tid}})

    def item(self, state, item):
        self.note("item/" + state, {"threadId": self.session.id, "turnId": self.tid, "item": item})

    def context(self, n):
        last = {"inputTokens": n, "cachedInputTokens": 0, "outputTokens": 0, "totalTokens": n}
        self.note("thread/tokenUsage/updated", {"threadId": self.session.id, "turnId": self.tid, "tokenUsage": {"last": last, "modelContextWindow": WINDOW}})

    def text(self, t):
        self.item("completed", {"type": "agentMessage", "id": "m", "text": t})

    def tool(self, tid, command):
        self.item("started", {"type": "commandExecution", "id": tid, "command": "/bin/zsh -lc " + command, "status": "inProgress"})

    def result(self, tid, out):
        self.item("completed", {"type": "commandExecution", "id": tid, "status": "completed", "exitCode": 0, "aggregatedOutput": out, "durationMs": 150})

    def end(self, cut, about):
        why = {"message": "Codex ran out of room in the model's context window.", "codexErrorInfo": "contextWindowExceeded"} if cut == "full" else {"message": "Interrupted"} if cut and mode() == "fail" else None
        turn = {"id": self.tid, "status": "failed" if why else "interrupted" if cut else "completed", "error": why, "durationMs": 1000}
        self.note("turn/completed", {"threadId": self.session.id, "turn": turn})

    def read(self, o):
        m = o.get("method")
        if m == "initialize":
            self.answer(o, {"userAgent": "stub"})
        elif m == "config/read":
            self.answer(o, {"config": {}})
        elif m == "model/list":
            self.answer(o, {"data": [{"id": "gpt-5", "displayName": "GPT-5"}]})
        elif m == "thread/resume" and mode() == "lose":
            self.refuse(o, "no rollout found")
        elif m in ("thread/start", "thread/resume"):
            self.session = Session(o["params"].get("threadId"))
            self.answer(o, {"thread": {"id": self.session.id}, "model": "gpt-5"})
        elif m == "turn/start":
            self.turns.put((o["params"]["input"][0]["text"], o))
        elif m == "turn/interrupt":
            if self.interrupted():
                self.answer(o, {})
            else:
                self.refuse(o, "no active turn to interrupt")
        elif "id" in o:
            say({"jsonrpc": "2.0", "id": o["id"], "error": {"code": -32601, "message": "no " + str(m)}})


class Acp(Rpc):
    used = 0

    def models(self):
        m = "grok-4" if NAME == "grok" else "gemini-pro-high"
        return {"currentModelId": m, "availableModels": [{"modelId": m, "name": m, "_meta": {"totalContextTokens": WINDOW}}]}

    def begin(self, about):
        pass

    def update(self, **u):
        self.note("session/update", {"sessionId": self.session.id, "update": u})

    def context(self, n):
        # Grok says its context only as a turn ends.
        self.used = n
        if NAME == "agy":
            self.update(sessionUpdate="usage_update", used=n, size=WINDOW)

    def text(self, t):
        self.update(sessionUpdate="agent_message_chunk", content={"type": "text", "text": t})

    def tool(self, tid, command):
        given = {"command": command} if NAME == "grok" else {"CommandLine": command}
        self.update(sessionUpdate="tool_call", toolCallId=tid, title=command, status="in_progress", rawInput=given)

    def result(self, tid, out):
        self.update(sessionUpdate="tool_call_update", toolCallId=tid, status="completed", rawOutput={"output_for_prompt": out, "exit_code": 0})

    def end(self, cut, about):
        use = {"inputTokens": self.used, "outputTokens": 5, "cachedReadTokens": 0}
        more = {"_meta": {"totalTokens": self.used, "usage": use}} if NAME == "grok" else {"usage": use}
        if cut == "full" or cut and mode() == "fail":
            self.refuse(about, "This model's maximum prompt length is %d tokens." % WINDOW if cut == "full" else "Cancelled")
            return
        self.answer(about, {"stopReason": "cancelled" if cut else "end_turn", **more})

    def read(self, o):
        m = o.get("method")
        if m == "initialize":
            self.answer(o, {"protocolVersion": 1, "agentCapabilities": {}, "_meta": {"modelState": self.models()}})
        elif m == "session/resume" and mode() == "lose":
            self.refuse(o, "no such session")
        elif m in ("session/new", "session/resume"):
            self.session = Session(o["params"].get("sessionId"))
            self.answer(o, {"sessionId": self.session.id, "models": self.models()})
        elif m == "session/prompt":
            self.turns.put((o["params"]["prompt"][-1]["text"], o))
        elif m == "session/cancel":
            self.interrupted()
        elif "id" in o:
            self.answer(o, {})


if "usage" in sys.argv or "--version" in sys.argv:
    sys.exit(1)
if sys.argv[1:] == ["debug", "models"]:
    print('{"models":[]}')
    sys.exit(0)
agent = {"claude": Claude, "codex": Codex, "agy": Acp, "grok": Acp}[NAME]()
for line in sys.stdin:
    agent.read(json.loads(line))
# Its server is gone, and so is it, whatever its turn does.
os._exit(0)
