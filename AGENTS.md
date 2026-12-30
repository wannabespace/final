# AGENTS.md

Everything in this repo is written in English: code, comments, UI text, docs, commit messages.

## What matters most: Freehand and simplicity

This project is a native chat client for CLI coding agents: Claude Code (stream-json, `server/agents/claude.blood`), and Codex, Antigravity and Grok (their JSON-RPC protocols on stdio, `server/agents/codex_antigravity_grok.blood`, which turns them into Claude Code's lines so the chat reads every agent the same way). Every CLI is used as a dumb API: its adapter only turns "give this in now", "stop the step" and "start a turn" into its protocol and its events into Final's, and says as a fact what it cannot do; what is decided is decided by Final, once, for all of them. A chat runs on the agent its model belongs to, picked in the model list, and keeps it once started; the list still shows every agent's models, and another agent's model there starts a new chat in the same place with the draft (`App.continue_on`), nothing of the old chat sent, or in a bot is only its next model (Bots, `bots/AGENTS.md`). It is written in [Blood](https://github.com/anomalyco/blood) with its `ui` package (read the Blood skill before writing `.blood` code). Every decision follows two principles.

### 1. Freehand (Microsoft Research)

https://github.com/microsoft/FreeHand

Freehand's rule: **give the model a shell, its own memory and a meter, and let it decide everything else.**

- One tool: a shell (`Bash` in Claude Code). No other built-in tools, MCP servers, skills, plugins, hooks or slash commands. An MCP server the person adds is a command in that shell, `final mcp` (MCP servers, `mcp/AGENTS.md`), never a tool of an agent. What an agent cannot turn off is noted beside its switches in `server/agents/codex_antigravity_grok.blood`. The composer's / list (`chat/slash_commands.blood`) is not an agent's slash command: each of its commands is a window action the person could reach otherwise (a row of `window/keys.blood`'s shortcuts), and the person's own (`~/.final/commands`, which the window reads and the server never does) only put ordinary text in the draft to read, edit and send; nothing reaches the model that the person did not send.
- A short system prompt (~200 words) that only describes the runtime. No rules, workflows or reminders. A project's own instructions are not loaded (each CLI's loading of them is off): the description says as a fact that they are in AGENTS.md or CLAUDE.md files, and reading them is the model's.
- Automatic compaction is Final's, never an agent's (Compaction, `server/AGENTS.md`): one line, one mechanism and one sentence in the runtime description for every CLI, each CLI's own switched off or set out of reach. The model writes what goes on; Final carries the rest word for word and summarises nothing.
- A meter: after every turn the model and the user see context size, tokens (with the cached share), cost (where the agent gives one) and elapsed time.
- No approval prompts inside the loop. The user draws the safety boundary outside (container or VM), not with dialogs.
- Turn off everything in each agent that can be turned off (CLI flags, environment variables, setting sources, protocol parameters), never by changing the agent's own config or state: what an agent must read lives in Final's folder for it under `~/.final`. A chat's agent definition Final writes there (Antigravity's and Grok's, `profile_path`) is written before each start and removed when that agent stops and as a server starts (`drop_profiles`); what the agents keep there themselves (sessions, conversations) is theirs and stays, but Antigravity's log of each launch goes to `/dev/null` (`--log-file`), and Grok trims its own `logs/unified.jsonl`. An API key the person gave Final reaches its CLI by environment or protocol for that launch, never written to a CLI's config (Settings and API keys, `settings/AGENTS.md`).

### 2. Simplicity

- Least code, fewest dependencies, fewest abstractions.
- Do not add a feature the app can do without.
- The human-facing side (UI) may be comfortable; the model-facing side stays minimal.
- When torn between doing more and doing less, do less.

## Where things are

A folder is what one sees in the app. `docs/MAP.md` has a line for each and says where to look for the common things; `tests/map_tests.blood` fails on a folder that is not in it and on a source file in the root. A thing's logic, its view (`…_view.blood`), its native code and its tests lie side by side. What touches many of them at once is in `tests/`.

How each area works, and why, is in its folder's own AGENTS.md. **Read it before changing anything there, and change it with the code**:

| Read | For |
| --- | --- |
| `bots/AGENTS.md` | Bots: identity, folder, subagents, `final spawn`, `send`, `stop`, `schedule`, a new bot, drafts' rows |
| `chat/AGENTS.md` | Forks, Copying, What the window reads in replies: paths, outputs, diffs, questions, how a reply comes in |
| `chat/dictation/AGENTS.md` | Dictation |
| `files/AGENTS.md` | Files and pictures in replies, pages run in a sandbox, sounds, the viewer |
| `sidebar/AGENTS.md` | A disk nearly full |
| `models/AGENTS.md` | Limits |
| `machines/AGENTS.md` | Other machines, the project list, the model list and its panel, sending over a link, the CLIs' versions, Copies of their chats, What a machine lacks |
| `worktrees/AGENTS.md` | Worktrees |
| `settings/AGENTS.md` | Settings and API keys, Usage, Several Claude accounts, Updates |
| `mcp/AGENTS.md` | MCP servers |
| `usage/AGENTS.md` | Analytics |
| `window/AGENTS.md` | Groups, Context menus, Focus and keys, Testing the window live (`FINAL_DEBUG`, the inject lines) |
| `server/AGENTS.md` | The queue, Compaction, After a restart, What a chat begins with |
| `cli/AGENTS.md` | Windows from a shell, The command's help, The terminal |
| `kit/AGENTS.md` | Layers, MarrowKit, What goes in lib/ and in kit/ |
| `ios/AGENTS.md` | iOS, pairing a phone, the server's lines (`hello`, `lazy`, `pages`, `news`), the database |
| `android/AGENTS.md` | Android |
| `release/AGENTS.md` | Brand and release |

UI is written by `.agents/skills/final-ui/SKILL.md`; read it before any view.

## Rules in short

- Everything of the app is in one namespace, so a file moves without a word of code changing. A folder has no namespace of its own.
- `server/`, `cli/` and `mcp/` name no `ui` (but its text and its measures, where `tests/layers_tests.blood` allows it) and nothing of the window; `kit/` names nothing of the app; `lib/` knows no `App`, `Chat` or `Msg`.
- Nothing connects to the network but the window's and `final mcp`'s own few requests, each told where it is made; never `server/`.
- A new shortcut, menu item, / command, panel, list or event has its row in the one table that holds them, and a test that fails without it.
- `kit/` is a copy: a file `kit/kit.lock` calls `same` is changed in MarrowKit and pulled, never here.
- A change to the server's lines, a chat's records or the scripts has its twin in `ios/FinalKit` and `android/kit`, in the same change.
- No test or test window touches the person's `~/.final`, Keychain, clipboard or Trash.

## Blood workflow

- Run `blood guide` for syntax and laws, `blood guide std` for typed std signatures, `blood guide ui` for the UI kit, `blood guide list` for all topics.
- The compiler is pinned (`toolchain` in `workspace.blood`, which `headless/build.sh` reads): `blood` switches to that version wherever it runs here, and fetches it when it is missing. To move to a new release, `blood toolchain use X.Y.Z` at the root and `sh .github/install-blood.sh --version` in `.github/workflows/gate.yml`, then `blood pkg update` (ui, ui.app and md follow the compiler's tag); read its UPGRADE.md first.
- Inner loop: edit, then `blood test`. Finish gate: `blood check`, `blood lint`, `blood build`, `sh kit.sh check` (the packages pinned, the kit as its lock says), which the CI gate runs too.
- Run the app with `blood run` (optionally `-- <dir>` for the working directory Claude gets; from a chat of Final, with `FINAL_CHAT=` emptied, since nothing opens in an agent's shell but by `final window open`; from any other shell `final [<folder>]` is the terminal client, and `final --window <folder>` the window alone, as the tests start it).
- Before writing a general-purpose piece yourself, check Blood's own packages (`blood guide packages`, `blood map 'NAME.*' --docs`).
