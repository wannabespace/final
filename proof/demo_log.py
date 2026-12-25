# PROOF ONLY: writes a synthetic chat log, as the server keeps one (server/chat.blood: a cwd line,
# then records: user as a JSON string, claude as one line of Claude Code's stream-json), so a
# window shows a transcript without any agent installed. Usage: demo_log.py <cwd> <out.log>
import json, sys

cwd, out = sys.argv[1], sys.argv[2]
S = "sess-demo"
def claude(obj): return "claude\t" + json.dumps(obj, separators=(",", ":"))
def user(text): return "user\t" + json.dumps(text)

reply1 = "\n".join([
    "# A synthetic transcript",
    "",
    "Written by `proof/demo_log.py`, with **no agent** installed. Some `inline code`, a list:",
    "",
    "- one",
    "- two, with a [link](https://example.com)",
    "",
    "```sh",
    "echo hello from a code block",
    "ls -la | head",
    "```",
    "",
    "| column a | column b |",
    "|---|---|",
    "| 1 | 2 |",
])
long_reply = "\n".join("Line %d of 100 in one reply (upstream #2751 counts 64)." % i for i in range(1, 101))
lines = [
    "cwd\t" + cwd,
    user("Show what the window can draw"),
    claude({"type": "system", "subtype": "init", "session_id": S, "model": "claude-opus-5-5", "tools": ["Bash"]}),
    claude({"type": "assistant", "message": {"model": "claude-opus-5-5", "content": [
        {"type": "thinking", "thinking": "I will list the folder first."},
        {"type": "text", "text": "Looking at the folder."},
        {"type": "tool_use", "id": "t1", "name": "Bash", "input": {"command": "ls -la", "description": "List the folder"}}],
        "usage": {"input_tokens": 1200, "cache_read_input_tokens": 800, "output_tokens": 30}}, "session_id": S}),
    claude({"type": "user", "message": {"role": "user", "content": [
        {"tool_use_id": "t1", "type": "tool_result", "content": "total 8\ndrwxr-xr-x  2 runner runner 4096 .\n-rw-r--r--  1 runner runner   12 a.txt", "is_error": False}]}, "session_id": S}),
    claude({"type": "assistant", "message": {"content": [{"type": "text", "text": reply1}],
        "usage": {"input_tokens": 1500, "output_tokens": 120}}, "session_id": S}),
    claude({"type": "result", "subtype": "success", "duration_ms": 4200, "total_cost_usd": 0.02, "session_id": S,
        "model_usage_since_last_result": {"claude-opus-5-5": {"inputTokens": 2700, "costUSD": 0.02}}}),
    user("Now one reply of a hundred lines"),
    claude({"type": "assistant", "message": {"content": [{"type": "text", "text": long_reply}],
        "usage": {"input_tokens": 1800, "output_tokens": 900}}, "session_id": S}),
    claude({"type": "result", "subtype": "success", "duration_ms": 3100, "total_cost_usd": 0.03, "session_id": S,
        "model_usage_since_last_result": {"claude-opus-5-5": {"inputTokens": 1800, "costUSD": 0.03}}}),
]
with open(out, "w", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
