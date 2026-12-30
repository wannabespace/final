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

`final` opens the chats of the machine you are on in the terminal, the same ones the window and
the phone show, live in all of them: type in one and watch the others. `final ~/app` opens a folder's,
`--new` starts a chat, `--chat <id>` opens one, `--list` the chat list; on another machine,
`ssh -t <machine> final`. The window opens from the Dock, or with `final window open`.
Enter sends, Esc stops a turn, Ctrl+D leaves, Ctrl+K lists the
chats with those that need you first, and / lists the commands: a new chat in any folder, the model,
rename, archive, fork, attach a picture, show in the window. Replies read as Markdown with their
diffs; a question with choices is answered with its number and Enter; Ctrl+O shows every command with its output.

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

`release/RELEASE.md` is how a version is released; `AGENTS.md` is how the project is built and why.

## License

MIT (`LICENSE`).
The Geist fonts it carries are under the SIL Open Font License
(`assets/fonts/OFL.txt`); `THIRD_PARTY_NOTICES.md` lists everything it bundles.
