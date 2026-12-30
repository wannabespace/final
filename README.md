<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/lockup-white.svg">
    <img src="assets/brand/lockup.svg" alt="Final" height="60">
  </picture>
</p>

Final is a native Mac chat client for coding CLIs: Claude Code, Codex, Antigravity and Grok.
Each chat runs on the CLI its model belongs to, and every CLI reads the same way. It follows
[Freehand](https://github.com/microsoft/FreeHand): the model gets a shell, its own memory and a
meter, and decides everything else. No other tools, no plugins, no approval prompts, and after every turn you and the model see the context, the tokens, the cost and the time.

<p align="center">
  <img src="assets/brand/screenshot-dark.png" alt="A chat in Final, dark" width="49%">
  <img src="assets/brand/screenshot-light.png" alt="A chat in Final, light" width="49%">
</p>

## Install

Download [Final for Apple silicon](https://dl.marrowkit.com/d/wannabespace/final/latest/mac-arm64/dmg)
(macOS 15 or later, notarized by Apple), open it and drag Final to Applications. Open it from
Applications (not from the disk image), so it can update itself and keeps one place on disk for the
command line tool it links to `~/.local/bin/final`.

Final updates itself: once a new version is here and proved, a line at the sidebar's foot offers to
restart into it, and Check for Updates… in the Final menu looks at once. Your chats and the models'
memory stay in `~/.final`; a server still running a turn finishes it, and the new app replaces it once
no turn runs.
Deleting the app leaves `~/.final` as it is.

A chat that was at work when the Mac restarted, or when Final's server ended, goes on by itself. Final's server
starts as you log in, with no window (System Settings ▸ Login Items turns that off; then it goes on once you open
Final). Nothing runs before you log in, so with FileVault a Mac that restarted alone waits at its login. Another
machine's chats go on once Final reaches it again. Stop is the way to stop a chat.

## Requirements

- macOS 15 or later on Apple silicon. Intel Macs are not supported.
- At least one of these CLIs, installed and signed in:
  [Claude Code](https://code.claude.com/docs/en/setup), [Codex](https://github.com/openai/codex),
  [Antigravity](https://antigravity.google) or Grok's CLI (`grok`).

## Other machines

A folder on another machine opens like a local one: an SSH host, a Tailscale device, an OrbStack
machine or a Boat sandbox. That machine runs its own Final server, which keeps its chats and goes on
while no window is there; Final puts itself there (Linux on arm64 or x86_64, or another Mac) when needed.

## MCP servers

Settings ▸ MCP Servers… or `final mcp add` adds an MCP server, by address or as a command. Every agent then
reaches it from its shell, with no tool of its own added to its context:

```sh
final mcp add docs https://docs.example.com/mcp   # signs in in the browser when it asks: final mcp login docs
final mcp add tickets --env TICKETS_KEY -- tickets-mcp
final mcp                                         # how each stands
final mcp tools docs search                       # one tool, whole
final mcp call docs search query="rate limits"
```

Sign-ins and values are kept in the Keychain (on Linux in files only you can read). An agent can list servers
and call them; adding, signing in and removing are yours.

## In a terminal

`final tui` opens the chats of the machine you are on in the terminal, the same ones the window and
the phone show, live in all of them: type in one and watch the others. `final tui --new` starts a
chat, `--chat <id>` opens one, `--list` the chat list; on another machine, `ssh -t <machine> final tui`.
Enter sends, Ctrl+C stops a turn, Ctrl+D leaves, Ctrl+K lists the
chats with those that need you first, and / lists the commands: a new chat in any folder, the model,
rename, archive, fork, attach a picture, show in the window. Replies read as Markdown with their
diffs; a question with choices is answered with its number and Enter; Ctrl+O shows commands' output.

## Keyboard

Enter sends, Shift-Enter breaks the line, Escape stops the turn. ⌘N new chat, ⌘B sidebar,
⌘[ and ⌘] previous and next chat, ⌘J the next chat that ended unseen, in any folder, ⌘K search the chats, ⌘D the changes in the folder, ⌘O open a
folder, ⇧⌘O your machines, ⇧⌘C quote the selection, @ a file of the folder, Up and Down in an
empty draft the messages sent before.

## Building from source

Final is written in [Blood](https://github.com/anomalyco/blood). Install the toolchain with
`sh .github/install-blood.sh`, then:

```sh
blood test && blood check && blood lint && blood build   # makes ./final
blood run -- ~/some/project                              # runs it on a folder
./marrow build                                           # Final.app, its zip and DMG in dist/, for this Mac
```

`release/RELEASE.md` is how a version is released; `AGENTS.md` is how the project is built and why, and each
folder has its own for what is in it.

## The source, by folder

A folder is what one sees in the app. A thing's logic, its view (`…_view.blood`) and its tests
(`…_tests.blood`) lie side by side.

| Folder | What is in it |
| --- | --- |
| `window/` | The window: its loop, its state, its messages, keys and menus, its groups, the lists and panels over it, and what a test drives it with |
| `chat/` | The chat in view: the transcript, the composer, drafts, questions, copying, forks, the meter |
| `chat/dictation/` | Speaking a message in place of typing it |
| `bots/` | Agents that last: who they are, their schedules and folders, what they have at work |
| `files/` | The files a reply names, shown in the transcript and opened large in the viewer |
| `sidebar/` | The list of bots and chats, its search and its arrangement, and the notices at its foot |
| `models/` | The models, what is known of each, and what is left of each CLI's limits |
| `machines/` | Other machines: links to them, copies of their chats, the Machines panel, phones, the CLIs' versions |
| `worktrees/` | The folder a chat works in: its branch, its worktrees and the scripts that read and change them |
| `settings/` | The mini settings: API keys, accounts, sign-ins, usage, MCP servers, updates |
| `usage/` | The analytics Final sends, and the only file with where they go |
| `server/` | The server, one a machine: its socket, its clients, its loop |
| `server/agents/` | Claude Code, Codex, Antigravity and Grok: how each is started, spoken to and read, and their limits, accounts and keys |
| `server/chats/` | A chat's records, titles, queue, forks, compaction, and going on after a restart |
| `server/bots/` | What a bot starts and schedules |
| `server/store/` | The database, its backups and what is read from it |
| `cli/` | The `final` command: its verbs, its help, the windows driven from a shell |
| `cli/term/` | Final in a terminal, `final tui` |
| `mcp/` | `final mcp`: MCP servers listed, called and signed in to |
| `kit/` | The components, a copy of MarrowKit's: buttons, rows, panels, colours, motion |
| `lib/` | Plain pieces any app could use: Markdown, diffs, paths, SQLite, a QR code |
| `tests/` | Tests of many things at once: the layers, the design rules, focus, hover, every panel's place, this map |
| `headless/` | How the server is built for Linux |
| `servers/` | What that builds, and the dictation helper; nothing in Git |
| `ios/`, `android/` | The phone apps |
| `assets/`, `site/`, `docs/`, `release/` | Icons and fonts, the site, the analytics' catalogue and notes, releasing |

Where do I look for…

| To change | Look in |
| --- | --- |
| how a message or a reply is drawn | `chat/transcript.blood`, its Markdown in `lib/markdown.blood` |
| a command the model ran | `chat/command_card.blood`, a run of them `chat/steps_section.blood` |
| the field a message is typed in, and its row of chips | `chat/composer_view.blood`, what is in it `chat/composer.blood` |
| what happens when a message is sent | `chat/sending.blood`, then `server/chats/queue_e2e_tests.blood` and `server/server.blood` |
| a key or a menu item | `window/keys.blood`; a right click's menu `window/context_menu.blood` |
| the / commands | `chat/slash_commands.blood` |
| what a click or a key does | `Msg` in `window/messages.blood`, done in `window/update.blood` |
| a chat's row in the sidebar | `sidebar/chat_row.blood`, their order `sidebar/chat_list.blood` |
| the model list | `models/model_list_view.blood`, a model's facts `models/model_facts.blood` |
| the project list and the machines | `machines/project_list_view.blood`, `machines/machines_panel_view.blood` |
| branches and worktrees | `worktrees/line_list.blood`, `worktrees/folder_scripts.blood` |
| a page of the settings | `settings/settings_view.blood` |
| a picture, a PDF, a page or a sound in a reply | `files/reply_files.blood`, the viewer `files/viewer.blood` |
| how a CLI is started or read | `server/agents/claude.blood`, `server/agents/agent_kinds.blood`, `server/agents/codex_antigravity_grok.blood` |
| what the model is told | `prompt` in `server/agents/claude.blood` |
| what is kept on disk | `server/store/store.blood`, a chat's records `server/chats/records.blood` |
| a verb of `final` | `cli/commands.blood`, its help `cli/help.blood` |
| a colour, a size or how a thing moves | `kit/theme.blood`, `kit/motion.blood` |

## License

MIT (`LICENSE`).
The Geist fonts it carries are under the SIL Open Font License
(`assets/fonts/OFL.txt`); `THIRD_PARTY_NOTICES.md` lists everything it bundles.
