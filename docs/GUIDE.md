# Using Final

Everything the [README](../README.md) leaves out. `final help` says the rest in your terminal.

## Install

Download [Final for Apple silicon](https://dl.marrowkit.com/d/wchq0tw3ykrv/latest/mac-arm64/dmg)
(macOS 15 or later, notarized by Apple), open it and drag Final to Applications. Open it from
Applications (not from the disk image), so it can update itself and keeps one place on disk for the
command line tool it links to `~/.local/bin/final`.

Final updates itself: once a new version is here and proved, it is what starts the next time you open Final. Left
open, Final restarts into it once nobody has used it for half an hour or the screen is locked, no chat works on this
Mac and nothing is half done; it stays behind the app you are in. A line at the sidebar's foot offers to restart at
once, and Check for Updates… in the Final menu looks for one. Your chats and the models'
memory stay in `~/.final`; a server still running a turn finishes it, and the new app replaces it once
no turn runs. An update that changes only the window leaves the server running.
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

While a machine is off, its chats stay in the list, and this Mac has a copy to read and search of those active or
opened here in the last 30 days, of lasting agents and of what works or waits for you, up to 500 MB for all machines.
An older chat opens once its machine answers. Forgetting a machine removes its copies here, and nothing there.

A machine added here can be added to your other devices on its page (Machines). One only this Mac reaches, in its OrbStack
or behind a jump host, they reach through this Mac while it is awake.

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

Sign-ins and values are kept in the Keychain (on Linux in files only you can read, on Windows encrypted for you alone). An agent can list servers
and call them; adding, signing in and removing are yours.

## Subagents

An agent's subagents are folded under its row in the sidebar: the chevron, or → and ← on the row, opens and shuts
them, and Final keeps it so. Shut, the agent's row says how many work and whether one failed or waits for a limit.

## In a terminal

`final` opens the chats of the machine you are on in the terminal, the same ones the window and
the phone show, live in all of them: type in one and watch the others. `final ~/app` opens a folder's,
`--new` starts a chat, `--chat <id>` opens one, `--list` the chat list; on another machine,
`ssh -t <machine> final`.
Enter sends, Esc stops a turn, Ctrl+D leaves, Ctrl+K lists the
chats with those that need you first, then the commands, and / lists the commands alone: a new chat in any folder, the model,
rename, archive, fork, attach a picture, show in the window. Replies read as Markdown with their
diffs; a question with choices is answered with its number and Enter; Ctrl+O shows every command with its output.

## From scripts and other agents

Every chat and agent is managed from any shell, by you, a script or an agent of another app: `final list` shows them,
`final add` makes an agent that lasts, and `set`, `schedule --for`, `send`, `read`, `stop`, `archive` and `restore` take
one by its id or name. `final <command> --help` says more.

To have a project's agents back on a new machine, keep a Markdown file for each in the repository, say
`.agents/triage.md`: what it is for, its model, when it runs. Then, once for each, or asked of any agent:

```sh
final add Triage --in ~/app "Read .agents/triage.md and set yourself up by it"
```

The agent sets its own model and schedules. Run again, a name that is there is refused. `final list --agents --json`
prints the agents you have, their schedules whole, to write such files from.

MCP servers, API keys and accounts are yours to add: a chat's own shell does not.

## Keyboard

⌘K opens the command centre: every chat, agent and command in one list, with the projects, machines, models and
settings. With nothing typed it shows what needs you, your latest chats and a few commands. Enter opens or does
the row, ⌘Enter opens a chat beside this one, → its other actions (rename, archive, stop); Escape goes back.

Enter sends, Shift-Enter breaks the line, Escape stops the turn. ⌘N new chat, ⌘B sidebar,
⌘[ and ⌘] previous and next chat (in a subagent, its agent's others), ⌘J the next chat that ended unseen, in any folder, ⌘F search the chats, ⌘D dictate, ⌘O open a
folder, ⇧⌘O your machines, ⇧⌘C quote the selection, @ a file of the folder, Up and Down in an
empty draft the messages sent before.
