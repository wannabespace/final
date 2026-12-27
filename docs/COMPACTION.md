# Final's own compaction

The owner's decision: automatic compaction is Final's, not the CLI's. Today a bot is compacted by its
CLI (three different means, three different summaries) and a chat by no switch of Final's, though
Codex, Antigravity and Grok compact a full one whatever they are told. This is the design that puts
one mechanism in their place, the same for every CLI, for an agent to build from. Nothing here is
built yet; AGENTS.md changes with each step, not before.

## The mechanism

Final never edits a CLI's context: no protocol lets it. What it can do, for every CLI alike, is
**begin a new session that starts with a note**. That is already how a bot moves to another CLI
(`Server.fresh`, `Chat.moved_note`) and how a fork without a session copy starts
(`Chat.copy_note`). Compaction is the third caller of the same thing, so there is one of it:

1. **The line.** `line = min(COMPACT_AT, window * 3 / 4)`: 400K on a 1M window, 204K on Codex's
   272K, 150K on 200K. Every CLI's own point is past it (below).
2. **The reading.** `est` = the last context reading (`Event.Context`) plus a quarter of the bytes
   of every tool result and message recorded since it. So one huge result is seen when it lands,
   not at the request that would overflow.
3. **When.** The server checks `est >= line` at three moments only: as a turn ends, as a tool's
   result lands in a running turn with no other call open (a *boundary*), and before it starts a
   turn. Never while a command runs: the context does not grow then.
4. **The hand-over turn.** In the old session, while it still holds everything, Final starts one
   turn of its own whose message is facts (text below). The model's reply is the hand-over. It is
   skipped when there is no room for it (`est > window * 17 / 20`), when the turn before failed,
   and after one try.
5. **The cut.** One record, `carried`, ends the old session and is the only commit point: before
   it the chat is as it was, after it the session is empty and the agent's process goes
   (`renew`, as `fresh` does now).
6. **The note.** The next message of the chat, whoever sends it, is led by `Chat.carried_note()`:
   the hand-over if there is one, then Final's retelling of the last part word for word
   (`Chat.retold`), then where the rest is. It is built from the log each time it is needed, so
   nothing is stored twice and a restart changes nothing.
7. **Going on.** A turn Final cut at a boundary goes on at once in the new session, as a turn the
   server starts. A turn that had ended starts nothing: the note waits for the next message.

The hand-over is the model's; the retelling is Final's and needs no model, so the cut always
works: full context, a refusal, a failed turn, a limit, a crash all end in the retelling alone.

## 1. When

### The numbers

| | value | why |
|-|-|-|
| `COMPACT_AT` | 400K tokens | as today for bots: past it every request is slow and dear |
| `LINE_SHARE` | 3/4 of the window | leaves a quarter for the turn's last step and the hand-over |
| `HANDOVER_ROOM` | `est <= 17/20` of the window | Codex acts at 18/20; under it a hand-over turn fits |
| `HANDOVER_WAIT` | 5 minutes | a hand-over turn past it is cut at its next boundary |
| `HANDOVER_MOST` | 40 KB | of a hand-over carried (`ends_of`) |
| `CARRY_MOST` | `min(COPY_MOST, line)` bytes | the retelling: about a quarter of the line in tokens |
| unknown window | 200K | until the CLI says (opencode's `UNKNOWN_WINDOW` too) |

The window is `meter.window`. Claude Code says it only in a result, so a chat's first turn runs on
200K until then; Codex (`modelContextWindow`) and ACP (`usage_update.size`) say it early: the
peer's context line gains it (`context_line(context, window)`, `Event.Context { tokens, window }`).

### Between turns

As a turn ends (`Server.record`, where `was && !busy`), before its parent is told and before
`wake`: if `est >= line`, the turn did not fail and the person did not stop it, the hand-over
turn starts at once. At once because the CLI's prompt cache is warm then: the same request an
hour later is paid in full. A turn the person stopped starts nothing (their Stop means stop); a
failed one neither. Those chats, a chat held at a limit and one found past the line by a new
build are caught before their next turn starts (`Server.begin(c)`, called by `send`, `wake_with`
and `resume`): hand-over turn first, the message waits as `queued`.

While a chat is carrying, `Chat.ask` only records `queued` and pushes nothing to the outbox: what
the person sends then is the new session's, sent after `carried` by the code that already sends a
stopped turn's queue again (`server.blood`, "Messages a turn that failed or was cut off left
queued go first").

### Within a turn

A turn of three hundred commands passes the line in its middle. At the first boundary with
`est >= line` the server records `cut` and sends the interrupt each protocol has:

| CLI | interrupt | the session after it | checked |
|-|-|-|-|
| Claude Code | `control_request` `interrupt` | same process, next message goes on; the answer lists `still_queued` | answered idle by 2.1.352 in a stand-in home; mid-turn not run |
| Codex | `turn/interrupt` | `turn/completed`, thread open | method present in 0.179.0 (`turn/steer` too); mid-turn not run |
| Antigravity, Grok | `session/cancel` | `session/prompt` answers `cancelled`; session open | ACP's text; both binaries carry the method |

This is `Chat.interrupt` with another record: `cut` is `stop` that Final sent, so the turn's end
says nothing ("Stopped" is the person's), counts as no end (no unread, no banner, no parent told)
and leaves `go` set. Then the hand-over turn, `carried`, and the go-on turn.

**Nothing done twice.** The interrupt is sent only at a boundary, when no command is open, so
what it aborts is a model request, not a command. The new session knows what ran only from the
note, which holds the last commands word for word. Should a call have started before the
interrupt landed, its row ends `CUT_OFF` as now and the note says in a sentence that it did not
finish. A command still running when the line is passed is waited for, however long.

**Nothing lost.**

- *Detached jobs* are processes of the machine, not of the session: they run on, as they do when
  an idle CLI is ended today. Their commands are in the retelling.
- *Messages queued in the CLI* before the cut (written to Claude Code's stdin, or in `Peer.held`)
  are the old session's: it takes them as its next turn, as after any stop, and the cut comes
  again at that turn's first boundary or end. The hand-over turn starts only once the chat is
  idle with an empty queue. No loop: the queue only drains.
- *A subagent's end, a schedule*: `wake` waits while the chat is busy, as now, and the chat is
  busy from `cut` to the go-on turn's end. After a cut between turns, `wake` runs after
  `carried` and its message is the new session's first.
- *A limit*: a hand-over turn that fails on one is `carried` without it, and the hold falls on
  the chat as on any failed turn; `Server.resume` sends its fact in the new session.
- *The person's Stop* at any step interrupts what runs, clears `go`, and if a hand-over was
  asked the cut is still recorded, without it. Nothing is started.
- *One huge result*: `est` is past `HANDOVER_ROOM` in one step, so there is no hand-over turn:
  interrupt, `carried`, go on. If the CLI was faster (a failure that says the context is full:
  Codex's `contextWindowExceeded`, Claude Code's "Prompt is too long", the words Freehand's
  `overflow` lists), the failed turn is `carried` and goes on once.

**A crash or a restart at every step.** The log is the state; `carried` is the one commit.

| the server dies | the chat after a restart |
|-|-|
| after `cut`, before the turn's end | idle, as after any turn a crash cut; past the line, so `begin` hands over before its next turn |
| after that end, before the hand-over turn | the same |
| in the hand-over turn | its last turn is a hand-over with no `carried`: `begin` (and a server's load) records `carried` now, with that turn's reply if it had one, else none. One try, never a second |
| after `carried`, before the go-on turn | idle in a new session; the note leads its next message and says the turn before was stopped and has not gone on |
| after the first message, before the CLI's `init` | the note is owed until an `Event.Init` follows a `carried` (`Chat.owes_note`), so it goes again |

A crash loses the go-on, as a crash loses any running turn today; it loses no message and runs no
command again.

## 2. What is carried

| | (a) the model's hand-over | (b) Final's retelling | (c) both |
|-|-|-|-|
| going on with the work | intent, state, what its commands taught it | the last part exactly; nothing of the older part | best |
| the person's own words | paraphrased | exact | exact |
| cost, time | one turn that reads the whole context | none | (a)'s |
| a full context, a refusal, a failure | fails | cannot fail | (b) is left |

**(c), with (b) as the floor.** Nobody ships (b) alone, and each of them keeps a tail beside the
summary:

- Codex: a summary by its own prompt ("Create a handoff summary for another LLM"), the newest
  user messages up to `COMPACT_USER_MESSAGE_MAX_TOKENS` (20,000), led by a fixed prefix; at 90%
  of the window at the latest.
  [openai_models.rs](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/protocol/src/openai_models.rs),
  [compact.rs](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/core/src/compact.rs),
  [prompt.md](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/prompts/templates/compact/prompt.md)
- Freehand: none by default; the model edits its own transcript file, which the loop then sends.
  Optional rolling summary (`keep_recent_tokens` 20,000 kept native, `reserve_tokens` 16,384) and
  a last-resort one when the context no longer fits.
  [README](https://github.com/microsoft/FreeHand#readme),
  [compaction.py](https://github.com/microsoft/FreeHand/blob/HEAD/src/freehand/runtime/compaction.py),
  [prompt.md](https://github.com/microsoft/FreeHand/blob/HEAD/src/freehand/prompt.md)
- opencode: a summary by template, 15,000 tokens kept verbatim, 15% (at least 16K) kept free,
  summarized in the background ahead of the threshold.
  [compaction.ts](https://github.com/sst/opencode/blob/HEAD/packages/core/src/session/compaction.ts)
- Claude Code: a summary in the session, at the window less a buffer; `DISABLE_AUTO_COMPACT` and
  `autoCompactEnabled` turn the automatic one off, `DISABLE_COMPACT` the manual one too (its
  2.1.352 binary's own words).

Freehand's rule holds: the model is told facts and decides what to write. No template, no
headings asked for. The hand-over turn's message (`Chat.handover_ask`):

> [final] Your context holds 204K of 272K tokens, and no session of Final's goes past 204K. A new
> session begins after this turn. It starts with your reply to this message, then the last 51K
> tokens of this conversation word for word (messages, replies, commands and the ends of their
> output). Nothing else of this context goes with it. All of it stays in <transcript> (commands
> without their output), which `final recall` searches. Your turn was stopped between two
> commands for this; the new session goes on with it.

Its last sentence is "Your turn had ended." after a turn's end; a bot's names its folder. The
model may run commands in that turn (write notes, check a state): it is a turn like any other,
metered, bounded by `HANDOVER_ROOM` and `HANDOVER_WAIT`.

The note (`Chat.carried_note`, which takes the place of `moved_note` and `copy_note`):

> [final] This session goes on from an earlier one of this chat, which held 204K tokens.
> Your hand-over, written at its end:
> <handover>…</handover>
> Its last part, word for word:
> <conversation>…</conversation>
> The rest is in <transcript> (commands without their output), which `final recall` searches.
> The turn was stopped between two commands; this turn goes on with it.

`Chat.retold` changes in two ways: it walks back no further than the last `carried` and then
leads with that cut's hand-over (so a second compaction, and a fork of a compacted chat, carry
the first one's hand-over on); and the hand-over turn itself is left out of it.

**Costs, and what the CLIs' own compaction keeps that this cannot.**

- *One more turn* each time: a request that reads the whole context (cached when it follows the
  turn at once, which is why it does) and writes a page. The CLIs pay the same for their summary.
  The new session then writes its prefix to the cache once, a quarter of the line at most.
- *An interrupted request* in a mid-turn cut, and the stop being visible to the model. Claude
  Code and Codex compact inside a turn unseen. Mended by the boundary rule and the go-on turn.
- *Command output* older than the retelling is nowhere the model can reach: the transcript's
  Markdown keeps commands without it. The CLIs' summaries are written with it in view, and so is
  the hand-over; both messages say so plainly. (Owner's decision 4.)
- *Codex's remote compaction* carries state Final never sees; *Claude Code* re-attaches what it
  had read. With one shell tool both come to command output: the line above.
- *Pictures* the person sent are paths in the retelling, as in `copy_note` today.
- *A tuned summary prompt.* The hand-over is whatever the model thinks it needs. That is the
  point, and the risk: step 2 ends with the owner reading a few real ones (Tests).

## 3. For whom

**Bots and chats alike**: one line, one note, one sentence in the runtime description. "A full
one goes on in a new chat" goes: a chat no longer ends full.

- *The person's own way*: the meter panel's last row, for a chat and a bot, is **Compact now**
  ("A new session that starts with a hand-over"), `/compact` in the composer's list, off while
  the chat works. It sends `compact <id>`; the server runs the hand-over turn and the cut
  whatever the reading. `room_note` says "It is compacted at 204K." from half full on. Continue
  in a New Chat leaves the panel and stays where else it is (`/continue`, the row's menu).
- *Refusing it*: not offered. Three CLIs compact a full context whatever they are told, so
  "never" could not be kept.
- *A fork*: from the end it copies the session as now, the note inside it. From a point before a
  cut it forks the older session (Claude Code's and Codex's still hold it) and is cut again at
  its first turn if it is past the line. With no session copy it starts on `carried_note`
  without a hand-over turn: the origin's session is not the fork's to add a turn to.
- *Another CLI's model, another first folder* (`App.move_bot`, `Server.set_folders`): the same
  note, so a moved bot starts on its last part instead of a pointer. With step 5 the old CLI is
  asked for a hand-over first, where it can still run (idle, room, its last turn not failed).
  `fresh` is read from older logs and no longer written.
- *Continue on another CLI at a limit* (`App.continue_on`) is a new chat with a draft, and stays.

## 4. What the person sees

One quiet row, `Kind.Carry`, in the place it keeps (`view/carried.blood`, as `view/started.blood`):

- while it is made: the spinner and "Compacting…", the hand-over streaming inside it for whoever
  opens it; the working line stays away, as it does under a section;
- after: "Compacted · 204K → about 31K tokens", which opens to the hand-over (Markdown, "written
  by <model>"), what was kept word for word ("the last 14 messages and 9 commands"), where the
  rest is (a path that opens), what the turn cost, and the new session's start (its `started`
  record is drawn here, not as a line of its own).

Nothing jumps: the row is the hand-over turn's own first item, so the cut changes its words, not
its place; a cut inside a turn reads commands, the row, commands. The go-on turn's `wake` draws
nothing. Neither turn marks the chat unread, rings, counts for the Dock or is read as a question
(`Chat.quiet_turn`; `asks_as` is as before it). The title strip says "Compacting" while it runs.

The meter: `carried` sets `meter.context` to the note's bytes over four plus what the session
began with, said as "about" until the new session's first reading; `base` and `base_at` start
again there. The hand-over turn's tokens, cost and time are added like any turn's.

### Records

| record | written | read |
|-|-|-|
| `cut\t` | as Final interrupts a turn at a boundary | `stopping` without the notice; sets `go` |
| `wake\t"Compacting"\t"handover"` | the hand-over turn begins | a `Kind.Wake` whose `detail` makes it the row |
| `carried\t<why>\t<from>\t<kept>\t<go>` | the cut; why: `line`, `asked`, `full`, `moved`; context before; the retelling's bytes | session "", `renew`, the meter, the row's words, `owes_note` |
| `wake\t"Going on"\t"carried"` | the go-on turn begins | a `Kind.Wake` that draws nothing; clears `go` |

All four go with a fork's copy: they are what happened in the chat, not what it is, so
`own_kind` and `fork_records` stay as they are.

- *Older windows and phones* know `wake` and pass over a second field and an unknown record:
  they show "Compacting" as a turn the server began, the hand-over as its reply, "Going on", and
  the context falling with the next reading. One banner more than a new window rings.
- *Older servers* never write these. A window shows Compact now only to a server whose `build`
  knows `compact`; else the panel is today's.
- *Twins*: `Chat.swift` and `Chat.kt` read the three records and `quiet_turn`; the phones draw
  the row closed, with its words, and no banner. `final tui` prints it dim.
- *Analytics*: `chat_compacted` (why, whether a hand-over was written, tokens before and after,
  the CLI), `compact_asked` for the row and the command; their lines in `docs/ANALYTICS.md`.
- *`started`*: written for the new session as for any; `resumed` false. `measure_start` already
  takes the first message off the first request; the note is that message.

## 5. The runtime description

One sentence for every chat on every CLI, in place of both of today's:

> When your context reaches 400K tokens, or three quarters of a smaller window, Final asks you
> for a hand-over and begins a new session with it and the last messages word for word; the rest
> stays in the transcript, which `final recall` searches.

A bot's "what you keep there lasts when your context does not" stays. `final recall` is
unchanged. The meter line each message starts with already says the context against the window.

## 6. The CLIs' own compaction

Set the same for a chat and a bot:

| CLI | switch | its own point | Final's line |
|-|-|-|-|
| Claude Code | `DISABLE_AUTO_COMPACT=1`, `DISABLE_COMPACT=1`, `autoCompactEnabled` false | none | 150K of 200K, 400K of 1M |
| Codex | `model_auto_compact_token_limit` as large as it takes | 90% whatever is set: 244.8K of 272K | 204K |
| Antigravity | `AGY_CLI_AUTO_COMPACT_OVERRIDE=100%` | a full window | 3/4 |
| Grok | `GROK_AUTO_COMPACT_THRESHOLD_PERCENT=100` | a full window | 3/4 |

`CLAUDE_CODE_AUTO_COMPACT_WINDOW`, `COMPACT_ROOM`, `Peer.compacts`, `Peer.compacting` and
`Peer.flush`'s `/compact` go. What stays is the reading of a CLI that compacted all the same
(`compact_boundary`, Codex's `contextCompaction`, Grok's `auto_compact_completed`, Antigravity's
context falling by half, now for chats too): the transcript says "Context compacted by Codex",
the meter takes the new reading, and Final's line is simply not met.

## 7. Tests

- **Pure** (`server/carry_tests.blood`): the line for each window and none; `est` after a result
  of any size; `carried_note` with and without a hand-over, after a second cut, for a fork and a
  move; every prefix of a cut's records replayed gives a chat that is idle or working, never
  between (the crash table, a row a test).
- **Each protocol** (`rpc_tests`, `claude_tests`): a boundary is told from an open call, two
  calls at once included; the interrupt each CLI gets; the switches of the table above.
- **Stand-ins** (`server/carry_e2e_tests.blood`, run with `FINAL_E2E_BIN`, a scratch HOME): one
  script a protocol, as `term/e2e_tests.blood`'s Claude Code, driven by a file of steps (a reply
  that reports N tokens, a command of S seconds that appends its id to `ran`, a result of B
  bytes) and writing every message it is given, with its session, to `got`. Scenarios, on all
  four: the line met at a turn's end; in a turn's middle; while a command runs; by one result
  past `HANDOVER_ROOM`; a hand-over turn that fails, is refused (an empty reply), runs past
  `HANDOVER_WAIT`; a message, a subagent's end, a schedule and a Stop at each step; a limit in
  the hand-over turn. With `FINAL_DEBUG=1`, `FINAL_DIE_AT=<n>` ends the server after its n-th
  record of the chat is kept: each scenario runs once for every n, the server starts again, a
  message is sent. Held for all: no id twice in `ran`; each message of the person once in `got`;
  exactly one `carried` a cut; the chat ends idle.
- **Quality with no model** (`server/carry_quality_tests.blood`): chats made by a generator, with
  marked facts of four kinds (the person's requirement, a decision in a reply, a path in a
  command, a value in an output) at three ages (the last turn, five turns back, fifty). A fact
  is *kept* if the note holds it, *found* if `final recall` on its own words lists it in its
  first five. The table is asserted: the last turn's, all kept; a requirement, a decision and a
  path of any age, kept or found; an old output's value, neither (the honest gap, so the test
  fails when someone closes it and the texts must change).
- **Quality with one**: by hand, by the owner's leave, since it costs: five real chats past the
  line on each CLI, compacted with Compact now, each then asked three things only its older part
  answers. Not run for this design.

## Steps, each shippable

1. **One note, one record.** `Chat.carried_note` for `moved_note` and `copy_note`; `carried`
   written where `fresh` was; `retold` stops at a cut; the row in the window, `final tui`, the
   twins. No change in when. Forks and moved bots start better at once. The quality test.
2. **Bots, between turns.** The line, `est`, `Server.begin`, the hand-over turn, `compact <id>`
   and Compact now for a bot; the CLIs' own off for bots; a bot's sentence. Stand-ins and
   `FINAL_DIE_AT`. Then the owner's reading of real hand-overs.
3. **Within a turn.** `cut` at a boundary, the go-on turn, the full-context failure.
4. **Chats.** The same switches and sentence for all; the panel, `room_note`, `/compact`;
   AGENTS.md's Freehand list, Bots, Forks and What a chat begins with rewritten.
5. **Moves.** A hand-over turn on the old CLI before a bot moves to another CLI or folder.

## Decisions for the owner, with defaults

1. Chats too, at the same line as bots. *Default: yes.* The cost: a 1M chat is cut at 400K.
2. The hand-over turn right at a turn's end, though the chat may never go on. *Default: yes*, a
   cached request then against a full-price one later.
3. No way to refuse it. *Default: none.*
4. Command output in the transcript's Markdown (its ends, `COPY_OUTPUT`), so recall finds it.
   *Default: no*: memory grows several times; the messages say what is not there.
5. A verb for the model to compact itself (`final compact`), Freehand's "the model prunes its own
   history". *Default: no*: it has its folder, its notes and the hand-over turn.
6. The line's share. *Default: 3/4.*

## Not verified

- An interrupt in the middle of a real turn on each CLI and the session going on after it: read
  from the protocols and the binaries, not run (it costs a turn).
- That `DISABLE_COMPACT=1` also keeps Claude Code from compacting after an API refusal ("reactive"
  in its binary). If not, it shows as "Context compacted by Claude Code".
- Whether Antigravity and Grok at 100% compact or fail; either is handled.
- How good a hand-over written to facts alone is, against a CLI's templated summary.
- Claude Code's own summary: what it re-attaches is from its documentation as remembered, not
  from this build's source.
