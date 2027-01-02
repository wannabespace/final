# The source, by folder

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
| `server/bots/` | What a bot starts and schedules, here and on other machines (`far.blood`) |
| `server/store/` | The database, its backups and what is read from it |
| `cli/` | The `final` command: its verbs, its help, the windows driven from a shell |
| `cli/term/` | Final in a terminal, `final` there |
| `mcp/` | `final mcp`: MCP servers listed, called and signed in to |
| `kit/` | The components, a copy of MarrowKit's: buttons, rows, panels, colours, motion |
| `lib/` | Plain pieces any app could use: Markdown, diffs, paths, SQLite, a QR code |
| `tests/` | Tests of many things at once: the layers, the design rules, focus, hover, every panel's place, this map |
| `headless/` | How the server is built for Linux, and for Windows on Windows |
| `servers/` | What that builds, and the dictation helper; nothing in Git |
| `ios/`, `android/` | The phone apps |
| `assets/`, `site/`, `docs/`, `release/` | Icons and fonts, the site, the analytics' catalogue and notes, releasing |

## Where do I look for…

| To change | Look in |
| --- | --- |
| how a message or a reply is drawn | `chat/transcript.blood`, its Markdown in `lib/markdown.blood` |
| going to the line a search found | `chat/found_place.blood` |
| a command the model ran | `chat/command_card.blood`, a run of them `chat/steps_section.blood` |
| the field a message is typed in, and its row of chips | `chat/composer_view.blood`, what is in it `chat/composer.blood` |
| what happens when a message is sent | `chat/sending.blood`, then `server/chats/queue_e2e_tests.blood` and `server/server.blood` |
| a key or a menu item | `window/keys.blood`; a right click's menu `window/context_menu.blood` |
| the command centre (⌘K) | `window/command_centre.blood`, drawn in `window/command_centre_view.blood` |
| the / commands | `chat/slash_commands.blood` |
| what a click or a key does | `Msg` in `window/messages.blood`, done in `window/update.blood` |
| a chat's row in the sidebar | `sidebar/chat_row.blood`, their order `sidebar/chat_list.blood` |
| the model list | `models/model_list_view.blood`, a model's facts `models/model_facts.blood` |
| the project list and the machines | `machines/project_list_view.blood`, `machines/machines_panel_view.blood` |
| who connects here, and a machine added to them | `machines/devices.blood`, what the server keeps of it `server/devices.blood` |
| branches and worktrees | `worktrees/line_list.blood`, `worktrees/folder_scripts.blood` |
| a page of the settings | `settings/settings_view.blood` |
| a picture, a PDF, a page or a sound in a reply | `files/reply_files.blood`, the viewer `files/viewer.blood` |
| how a CLI is started or read | `server/agents/claude.blood`, `server/agents/agent_kinds.blood`, `server/agents/codex_antigravity_grok.blood` |
| which Final each device runs, and updating them | `settings/fleet.blood`, what a server says of itself `server/about.blood` |
| what the model is told | `prompt` in `server/agents/claude.blood` |
| what is kept on disk | `server/store/store.blood`, a chat's records `server/chats/records.blood` |
| a verb of `final` | `cli/commands.blood`, its help `cli/help.blood` |
| a colour, a size or how a thing moves | `kit/theme.blood`, `kit/motion.blood` |
| the window where it is not a Mac | `docs/LINUX.md`, `window/desk.blood`, `window/drawn_menu.blood`, `lib/this_system.blood` |
| how a command is started on Windows, and its paths | `lib/on_windows.blood` |
