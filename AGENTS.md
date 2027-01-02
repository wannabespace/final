# AGENTS.md

**The owner's rule for this file and each folder's: only what cannot be seen in the code or googled. A decision somebody would undo in good faith, a trap, a command nobody would guess. Delete the rest; what belongs to one line of code is a comment there.**

Everything is in English. `docs/MAP.md` says where things are.

## Decisions

- Above all: the least code and the least outward API. A new command, flag, field or public name has to earn its place; first delete, then reuse what Blood or MarrowKit has, then write.
- [Freehand](https://github.com/microsoft/FreeHand): the model gets a shell, its own memory and a meter, and decides the rest. No other tools, skills, hooks or approval prompts. Final tells it facts, never rules.
- Every CLI is a dumb API: Final decides, once for all of them. What a CLI adds is turned off by flags, environment or protocol, never in its own config.
- When torn, do less. Left out on purpose: tabs, a diff viewer, tooltips, a switch for analytics.
- Nothing that may cost money happens by itself: no other model, CLI or key, no stopped machine started. Another sign-in of the same CLI is not that: a turn at a limit goes on there.
- `server/` never connects to the network.
- A person reads "agent" and "subagent" where the code says bot and kid.
- The `final` command is for agents, those of other apps too: from any shell it manages every chat and agent, by id or name. What gives access (an MCP server's sign-in, keys, accounts) stays the person's, and a subagent keeps to what it started.
- No message is sent by itself, and one the agent may have read is never sent again by itself.
- A reply comes in by whole blocks, never letter by letter. Uncommitted changes show only in the Line list.
- No users yet: nothing is kept for older builds. `LINES` (`server/serve.blood`) goes up when the server's lines change.

## Working here

- Tests never touch the person's `~/.final`, Keychain, clipboard or Trash. A live window: `window/AGENTS.md`.
- Before a view: `.agents/skills/final-ui/SKILL.md`.
- A change to the server's lines, a chat's records or the scripts goes into `ios/FinalKit` and `android/kit` too.
- After changing a colour, glyph, motion step, the version or a model's facts: `swift ios/gen.swift`, `swift android/gen.swift`.
- From a chat of Final: `FINAL_CHAT= blood run`.
- Found and not done now, a bug or a limit: an issue on GitHub at once (`gh issue create`), one each, after a look whether it is there: what a person sees, the numbers, why not now, the way you would take. Each has a label: `bug`, `enhancement` or `documentation`, with `critical` where people can lose data, money, access or safety, and `blocked` where it waits for an account, a device or somebody else. The repository is public: no names, paths or chats of a person, and a hole in security goes to the owner instead.
- Before a commit: what `gate.yml` runs.
- A new Blood: MarrowKit first (its `prim` reads unpromised parts of `ui`), then `blood toolchain use X.Y.Z`, `gate.yml`'s version, `blood pkg update`.
