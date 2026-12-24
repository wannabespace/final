# AGENTS.md

Everything in this repo is written in English: code, comments, UI text, docs, commit messages.

## What matters most: Freehand and simplicity

This project is a native chat client for CLI coding agents: Claude Code (stream-json, `claude.blood`), and Codex, Antigravity and Grok (their JSON-RPC protocols on stdio, `rpc.blood`, which turns them into Claude Code's lines so the chat reads every agent the same way). A chat runs on the agent its model belongs to, picked in the model list, and keeps it once started. It is written in [Blood](https://github.com/anomalyco/blood) with its `ui` package (read the Blood skill before writing `.blood` code). Every decision follows two principles.

### 1. Freehand (Microsoft Research)

https://github.com/microsoft/FreeHand

Freehand's rule: **give the model a shell, its own memory and a meter, and let it decide everything else.**

- One tool: a shell (`Bash` in Claude Code). No other built-in tools, MCP servers, skills, plugins, hooks or slash commands. What an agent cannot turn off is noted beside its switches in `rpc.blood`.
- A short system prompt (~200 words) that only describes the runtime. No rules, workflows or reminders.
- No automatic context compaction: the model manages its own context.
- A meter: after every turn the model and the user see context size, tokens (with the cached share), cost (where the agent gives one) and elapsed time.
- No approval prompts inside the loop. The user draws the safety boundary outside (container or VM), not with dialogs.
- Turn off everything in each agent that can be turned off (CLI flags, environment variables, setting sources, protocol parameters), never by changing the agent's own config or state: what an agent must read lives in Final's folder for it under `~/.final`.

## Other machines

A folder on another machine is an address in place of its path: `ssh://<host>/<path>` (a host of `~/.ssh/config` or one typed as `user@host[:port]`, a tailnet device, an OrbStack machine as `<machine>@orb`, the ssh host OrbStack defines) or `boat://<sandbox>/<path>` (`remote.blood`). That machine runs its own Final server, which keeps its chats and memory and goes on with them while no window is there. The window runs `final --attach` there over `ssh` or `boat ssh` (`attach.blood`), which starts the server and joins the two; when `~/.final/bin/build` there is not this app's build, the window puts Final there first, and the server there is replaced once no turn runs. The chat's agent has to be installed and signed in on that machine; the model list there offers only the agents whose command is on its PATH, and a chat whose agent is missing or signed out says so.

Machines come from providers. **A provider is one `Provider` variant in `remote.blood` and its arm in each of that enum's methods, and nothing else**: its name and glyph, the command on this Mac it needs (one that is missing is left out of the list), the script that lists its machines and how that output reads, which addresses are its, whether its machines are asked what they have as they are listed, and how it signs in. The machine list only asks those, so adding a provider never touches the picker. A provider's list runs only when it is opened, off the frame loop, so many providers cost nothing. The ones shipped: SSH (the config's hosts, with the files it includes, and anything typed: this is how an AWS instance or any server is reached), Tailscale, OrbStack and Boat. A machine is reached by its address's scheme (`connect_args`): `ssh` with `BatchMode`, so it never asks; Terminal (`terminal_script`) is where a password, a key's passphrase or a new host key is answered, and once it is in, its `LocalCommand` touches `~/.final/joined`, on which the window connects again at once. What ssh needs to know about a machine (a key, a jump host, a port, a user) lives in `~/.ssh/config`, which Final reads and never writes. Not there: the list of what commands leave running, and worktrees. The list of what commands leave running is also Claude Code's only: it comes from `CLAUDE_CODE_SHELL_PREFIX`, which the other agents have no equivalent of.

Another Mac gets the app's own executable. Linux gets `servers/final-linux-<arch>` from beside it, which `headless/build.sh` builds: the server's files with `headless/main.blood` and no `ui`, for arm64 and x86_64, each linked static against musl, so it runs on any Linux of that architecture (an old glibc, Alpine). musl's and gcc's files come from a Linux tree of that architecture: the OrbStack machines `final-build-arm64` and `final-build-amd64`, whose files OrbStack shows at `~/OrbStack/<machine>` (made once as `build.sh`'s header says; `MUSL_ROOT_<arch>` names another). An Intel Mac gets nothing yet: Blood's `x86_64-apple-darwin` build fails in its assembler. So `chat`, `claude`, `rpc`, `memory`, `procs`, `server`, `agent`, `attach`, `remote`, `vision` and `lib/editor` must not use `ui`; what only the window needs is in `app.blood` and `lib/editor_view.blood`. Build the servers again after changing any of them.

## Brand and release

The mark is the Flag F (the final-ui skill's Brand section; sources and `build.sh` in `assets/brand`). The window finds its files (`assets`, `servers`) beside the executable, or in `Contents/Resources` when it is Final.app's (`resources_dir` in `main.blood`), so `blood run` and the app work alike. `release/build.sh` makes Final.app, its zip and DMG in `dist/`, signed ad hoc, or given a Developer ID identity and a notarytool profile, signed, notarized and stapled; `release/RELEASE.md` is the checklist. The version is `package.blood`'s, the build number the count of commits.

## Blood workflow

- Run `blood guide` for syntax and laws, `blood guide std` for typed std signatures, `blood guide ui` for the UI kit, `blood guide list` for all topics.
- Inner loop: edit, then `blood test`. Finish gate: `blood check`, `blood lint`, `blood build`.
- Run the app with `blood run` (optionally `-- <dir>` for the working directory Claude gets).
- Testing the UI live without touching the real chats: run the window with another `HOME` (its own server; link `~/.claude`, `~/.claude.json` and `~/Library/Keychains` into it for Claude's login, and `~/.codex`, `~/.gemini` and `~/.grok` for the other agents') on a scratch folder. With `FINAL_DEBUG=1` the window reads `$HOME/.final/inject`, one message a line (`draft <text>`, `send`, `new`, `continue`, `paste`, `stop`, `models`, `findmodel <text>`, `modelstep up|down`, `modellevel`, `entermodel`, `takemodel <row>`, `context`, `select <chat>`, `toggle <item>`, `group <item>`, `places`, `place <path|+|>`, `findplace <text>`, `menustep up|down`, `menutake`, `changes` (opens or closes the Changes view), `changefile <path>` (picks a file in it), `openfile <path>`, `projects`, `project <path>`, `arrange` (opens or closes the chat list's arrangement), `groupby date|model|none`, `sortby active|created`, `show model|time|worktree` (toggles a part of the rows' second line), `look [<place>]`, `provider <key>` (a provider's machines, `""` the first level), `back` (Escape in the machine list), `forget <machine>` (the address with no path, as a used-before row's button), `type <text>`, `enter`, `quote <text>`, `showpaste <n>`, `unpaste <n>`, `search <text>`, `rename <chat>`, `retitle <text>` (types the title being edited and keeps it, as Enter does), `openimage <path>`, `recall up|down`, `mstep`, `mtake`, `retry`, `replay hello|dawn` (plays the first launch's set piece or a new chat's sunrise again), and to look at failures without breaking anything `error <cause>|<raw text>` (an error item ending the chat), `farfail <why>` (the failed link card over the composer) and `trouble <place>|<why>` (a machine that did not answer, in the machine list); `draft` and `quote` read a backslash-n as a newline), as typing would send them, and the pointer and keys as the Mac sends them, to see hover, press and focus: `move x y`, `down x y`, `up x y`, `click x y` (window points; move before a press, as a mouse does), `wheel <dy>` (scrolls up by dy points under the pointer, down when negative), `tab`, `backtab`, `key up|down|escape|enter` (to the focused control, as a key press). `FINAL_THEME=dark` or `light` holds that theme whatever macOS shows. `FINAL_FRAMES=1` (with `FINAL_DEBUG=1`) writes one line a presented frame to `$HOME/.final/frames`, kept once a second: the milliseconds since launch and since the frame before, those `draw` took and those after it (layout, paint, present), the turn's, the process's cycles, the phases that ran (B build, L layout, P paint), the node count and the inject lines that caused it; `FINAL_FRAMES=shots` also saves each frame in the second after an inject line as `$HOME/.final/shots/<n>.png`, to compare a transition frame by frame (saving slows those frames). `ui` text inherits no font or color, and `view_tests.blood` checks every run is set in the app's faces.
- Before writing a general-purpose piece yourself, check Blood's own packages (`blood guide packages`, `blood map 'NAME.*' --docs`).
- Hand-written general-purpose code (things any app could reuse, like Markdown rendering) lives in `lib/`, one file per piece with its `_tests.blood` next to it. The app's own files stay in the root.

### 2. Simplicity

- Least code, fewest dependencies, fewest abstractions.
- Do not add a feature the app can do without.
- The human-facing side (UI) may be comfortable; the model-facing side stays minimal.
- When torn between doing more and doing less, do less.
