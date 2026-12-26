<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/lockup-white.svg">
    <img src="assets/brand/lockup.svg" alt="Final" height="60">
  </picture>
</p>

Final is a native Mac chat client for coding CLIs: Claude Code, Codex, Antigravity and Grok.
Each chat runs on the CLI its model belongs to, and every CLI reads the same way. It follows
[Freehand](https://github.com/microsoft/FreeHand): the model gets a shell, its own memory and a
meter, and decides everything else. No other tools, no plugins, no approval prompts, no automatic
compaction, and after every turn you and the model see the context, the tokens, the cost and the time.

<p align="center">
  <img src="assets/brand/screenshot-dark.png" alt="A chat in Final, dark" width="49%">
  <img src="assets/brand/screenshot-light.png" alt="A chat in Final, light" width="49%">
</p>

## Install

Download `Final-<version>.dmg` from the releases, open it and drag Final to Applications. Open it
from Applications (not from the disk image), so it keeps one place on disk for the command line
tool it links to `~/.local/bin/final`.

A build that is not notarized yet is stopped by Gatekeeper the first time: macOS says Apple could
not verify Final is free of malware, with Done and Move to Trash. Click Done, open System Settings,
Privacy & Security, click Open Anyway beside the line about Final, and confirm once.

To update, download the new DMG and replace the app. Your chats and the models' memory stay in
`~/.final`; a server still running a turn finishes it, and the new app replaces it once no turn runs.
Deleting the app leaves `~/.final` as it is.

## Requirements

- macOS 15 or later on Apple silicon. Intel Macs are not supported.
- At least one of these CLIs, installed and signed in:
  [Claude Code](https://code.claude.com/docs/en/setup), [Codex](https://github.com/openai/codex),
  [Antigravity](https://antigravity.google) or Grok's CLI (`grok`).

## Other machines

A folder on another machine opens like a local one: an SSH host, a Tailscale device, an OrbStack
machine or a Boat sandbox. That machine runs its own Final server, which keeps its chats and goes on
while no window is there; Final puts itself there (Linux on arm64 or x86_64, or another Mac) when needed.

## In a terminal

`final tui` opens the chats of the machine you are on in the terminal, the same ones the window and
the phone show, live in all of them: type in one and watch the others. `final tui --new` starts a
chat, `--chat <id>` opens one, `--list` the chat list; on another machine, `ssh -t <machine> final tui`
(on Linux, plain `final` in a terminal). Enter sends, Ctrl+C stops a turn, Ctrl+D leaves, Ctrl+K lists the
chats with those that need you first, and / lists the commands: a new chat in any folder, the model,
rename, archive, fork, attach a picture, show in the window. Replies read as Markdown with their
diffs; a question with choices is answered with its number and Enter; Ctrl+O shows commands' output.

## Keyboard

Enter sends, Shift-Enter breaks the line, Escape stops the turn. ⌘N new chat, ⌘B sidebar,
⌘[ and ⌘] previous and next chat, ⌘J the next chat that ended unseen, in any folder, ⌘K search the chats, ⌘D the changes in the folder, ⌘O open a
folder, ⇧⌘O another machine, ⇧⌘C quote the selection, @ a file of the folder, Up and Down in an
empty draft the messages sent before.

## Building from source

Final is written in [Blood](https://github.com/anomalyco/blood). Install the toolchain with
`sh install.sh`, then:

```sh
blood test && blood check && blood lint && blood build   # makes ./final
blood run -- ~/some/project                              # runs it on a folder
release/build.sh                                         # Final.app, its zip and DMG in dist/
```

`release/RELEASE.md` is the release checklist; `AGENTS.md` is how the project is built and why.

## License

Final has no license chosen yet. The Geist fonts it carries are under the SIL Open Font License
(`assets/fonts/OFL.txt`); `THIRD_PARTY_NOTICES.md` lists everything it bundles.
