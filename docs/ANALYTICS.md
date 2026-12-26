# Analytics

By the owner's decision, Final always sends its developer's PostHog project what people do in it and how much, and says nothing of it in the window: there is no notice, no switch and no setting. What is sent never includes what was said or where. This file is the catalogue: every event the app can send, when, and what it carries, for building dashboards. `usage.blood` holds the same list (`Name`), and `usage_tests.blood` fails when the two differ.

## The line

**Sent**: the event's name from this catalogue; the agent kind and the model as the model list names it (one the app does not know is `other`); the reasoning level; token counts, cost where the agent gives one, context size, durations and the number of commands a turn ran; counts (chats, bots, tabs, groups, machines, folders); a machine's provider kind and whether a place is this Mac; the state of the interface as booleans and fixed values; the app's version and build, macOS's version, the CPU, the language's code and the window's size as a bucket; outcomes, a failure as a kind from a fixed list.

**Never sent**, under any name: messages, prompts, replies, thinking, commands or their output, file contents, diffs, file, folder, repository, branch or worktree names and paths, chat titles, bot names, notes or instructions, machine and host names, user names, addresses, ssh details, command lines, the person's own / commands, search queries, an agent's or a tool's own error text, anything typed into a field. Every property is a number, a boolean, a value of a fixed list, or a `token` (a model id, a level, a version, a language: checked against what the app knows, else `other`, and never longer than 64 characters); `Props` in `usage.blood` cannot hold a free string, and a test proves it.

**Who**: a random id (UUID v4) made on the first launch and kept in `~/.final/usage/id`, the same across launches; nothing else: no name, email, hardware or serial id. Every event sets `$geoip_disable`, so PostHog adds no location. PostHog still sees the connection's IP address as any web request does; to keep none, turn on discarding client IP data in the project's settings (Settings › Project › General).

**When it is silent**: with no project key or host in `posthog.blood` (the repository's state), nothing is recorded or sent. With `FINAL_DEBUG=1` (test windows and agents' harnesses) nothing reaches PostHog: events are written to `$HOME/.final/analytics`, and sent only to a listener on this Mac (`FINAL_USAGE_KEY` with `FINAL_USAGE_HOST=http://127.0.0.1:<port>`). Nothing else turns it off.

## How it goes

The window records an event as it handles what was done (`usage_events.blood` maps each message to its events), keeps them in memory, and every 10 seconds adds them to `~/.final/usage/spool` (at most 2,000 lines; past that the oldest go and `events_drop` counts them). A child of its own (`final --usage-send`) posts up to 100 at a time to PostHog's batch endpoint (`POST <host>/batch/`, `{"api_key", "batch": [...]}`), each with its `uuid` (v7) and `timestamp`; an answer of 5xx, 404, 408 or 429 (after `Retry-After`) or no answer is tried again after 15 seconds, doubling to 30 minutes, with jitter; any other 4xx drops the batch. At quit what is left goes with a sender that outlives the window. Only the window on the person's Mac sends; a server on another machine has no network code, and what happens there is known by the lines the window already gets. Turns are counted as the window sees them end: one that runs while no window is open is not. The iPhone app sends nothing, and neither does the terminal client (`final tui`), which has no network code.

## Every event carries

| property | type | |
|---|---|---|
| `app_version` | token | Final's version (`dev` run bare) |
| `app_build` | u64 | its build number |
| `os_major`, `os_minor` | u64 | macOS's version |
| `arch` | enum | `arm64`, `x86_64`, `other` |
| `language` | token | the first preferred language's code (`en`, `uk`), `und` for none |
| `window` | enum | the window's width: `small`, `medium`, `large`, `huge` (under 900, 1300, 1800 points, more) |
| `via` | enum | how it was started: `window`, `menu`, `context_menu`, `slash`, `cli` |
| `$lib`, `$lib_version` | | `final` and its version |
| `$geoip_disable` | bool | always `true` |

`app_launch` also sets them on the person (`$set`).

The **chat props** of an event about a chat: `agent` (`claude`, `codex`, `antigravity`, `grok`), `model` (token: the model list's id, `default` for none, `other` for one the app does not know), `model_ran` (token: the id the agent said it ran, kept only when it is a known family's, else `other`), `level` (token), `place` (`mac`, `ssh`, `tailscale`, `orbstack`, `boat`), `bot` (bool: a bot), `kid` (bool: a chat a bot started).

## Values

| property | values |
|---|---|
| `outcome` | `ok`, `failed`, `stopped`, `cancelled` |
| `failure` | `signed_out`, `rate_limited`, `overloaded`, `context_full`, `session_lost`, `agent_missing`, `network`, `refused`, `timeout`, `other` |
| `theme` | `light`, `dark` |
| `list_group` | `date`, `model`, `place`, `nothing` |
| `list_sort` | `active`, `created` |
| `row_part` | `model`, `time`, `worktree` |
| `side` | `left`, `right`, `top`, `bottom`, `centre` |
| `step` | `up`, `down`, `next`, `back`, `top`, `end` |
| `pane` | `transcript`, `chats` |
| `by` | `click`, `key`, `drag`, `list` |
| `change` | `first`, `add`, `remove` |
| `command` | `new`, `model`, `update`, `stop`, `context`, `continue`, `fresh`, `rename`, `attach`, `search`, `bot`, `project`, `folder`, `machine`, `branch`, `worktree`, `own`, `other` |
| `noun` | `window`, `tab`, `group`, `other` |
| `verb` | `focus`, `close`, `open`, `frame`, `move`, `width`, `height`, `other` |
| `viewer_act` | `close`, `zoom_in`, `zoom_out`, `fit`, `actual`, `toggle`, `next`, `prev` |
| `picture_act` | `attach`, `copy`, `show`, `again`, `copy_path`, `open` |
| `surface` | `chat`, `bot`, `kid`, `bots_head`, `chats_head`, `project`, `row`, `tidy`, `tidy_row`, `storage`, `sidebar`, `tab`, `strip`, `title`, `seam`, `message`, `reply`, `code`, `table`, `tool`, `run`, `selection`, `transcript`, `draft`, `attached`, `where`, `line`, `model`, `meter`, `picture`, `choice`, `thought`, `link`, `other` |
| `press` | `copy`, `quote`, `cut`, `paste`, `select_all`, `other` |
| `path_act` | `open`, `reveal`, `open_with`, `copy_path` |

## Events

### App

| event | when | properties |
|---|---|---|
| `app_launch` | The window opens (once its server has answered). | first: bool, theme: enum, reduce_motion: bool, sidebar_open: bool, chats: u64, bots: u64, tabs: u64, groups: u64, machines: u64, list_group: enum, list_sort: enum, place: enum; and `$set` of the common properties on the person |
| `app_update` | The window opens on a build other than the last launch's. | from_build: u64, from_version: token |
| `app_activate` | Final comes to the front (after its first two seconds). | — |
| `app_quit` | The window closes. | session_ms: u64 |
| `events_drop` | Events were dropped because the queue or the spool was full. | count: u64 |
| `storage_review_toggle` | The storage review (at the sidebar's foot) opens or closes. | open: bool, count: u64 (warnings) |
| `storage_clear_ask` | Clear… is asked for a cache or log. | — |
| `storage_clear_back` | Back from its confirmation. | — |
| `storage_clear` | The clearing is confirmed. | count: u64 (megabytes cleared) |
| `storage_show` | Show in Finder on a row of the review. | — |
| `storage_dismiss` | The storage banner is dismissed. | count: u64 (warnings) |

### Phones

| event | when | properties |
|---|---|---|
| `phones_toggle` | The Phones sheet (File › Phones…) opens or closes. | open: bool |
| `phone_add` | Add a Key is begun (never the key). | — |
| `phone_machine_pick` | A machine is checked for a phone. | place: enum |
| `phone_let_in` | A phone's key is let in on the machines checked. | — |
| `phone_remove_ask` | Removing a phone is asked. | — |
| `phone_remove` | The removal is confirmed. | — |
| `phone_back` | Back in the Phones sheet. | — |
| `phone_pair` | Pairing is begun. | — |
| `phone_code_show` | The pairing code is shown. | — |
| `phone_grant` | A phone asking to pair is added. | — |
| `phone_deny` | A phone asking to pair is refused (Not Mine). | — |

### Turns

| event | when | properties |
|---|---|---|
| `message_send` | A message is sent (Enter, ⌘Enter). | first: bool, queued: bool, interrupt: bool, images: u64, pastes: u64, the chat props |
| `turn_start` | A turn is seen to start live (a message, a bot woken by what it started). | wake: bool, the chat props |
| `turn_end` | A turn is seen to end live: how it ended and what it took. | outcome: enum, failure: enum, tokens: u64, input_tokens: u64, output_tokens: u64, cached_tokens: u64, cost_usd: f64, context_tokens: u64, context_window: u64, duration_ms: u64, tools: u64, asks: bool (it ended asking the person something), the chat props |
| `turn_stop` | Stop is asked of a working chat. | the chat props |
| `turn_retry` | Retry after a failed turn. | the chat props |
| `chat_continue` | Continue in a New Chat. | the chat props |
| `chat_continue_agent` | Another agent's model is picked in a started chat's model list: a new chat on it in the same folder, the draft moved there. | the new chat's props |
| `context_toggle` | What Fills the Context opens or closes. | open: bool |

### Chats

| event | when | properties |
|---|---|---|
| `chat_new` | A new chat. | — |
| `chat_open` | A chat is opened from the list. | bot: bool, archived: bool, found: bool, place: enum |
| `chat_step` | The previous or next chat (⌘[ ⌘]). | step: enum |
| `chat_next_unseen` | Next Unseen (⌘J). | — |
| `chat_archive` | A chat is archived. | bot: bool |
| `chat_unarchive` | A chat is unarchived. | bot: bool |
| `chat_rename_start` | Rename is started. | bot: bool |
| `chat_rename` | Renaming ends: kept or cancelled (never the title). | outcome: enum (ok or cancelled) |
| `transcript_jump` | Newest Message (⌘↓, the jump button). | — |
| `item_toggle` | A transcript item or group opens or closes. | open: bool |
| `text_copy` | Text is copied (⌘C, a copy button). | — |
| `quote` | A selection is quoted into the draft (⇧⌘C). | — |
| `draft_recall` | An earlier message is recalled into the draft (↑ ↓). | step: enum |
| `mention_take` | An @ mention is taken. | — |
| `mention_close` | The @ list is closed. | — |
| `slash_take` | A / command is taken (its built-in name; the person's own are `own`). | command: enum, by: enum |
| `paste_image` | An image is pasted. | — |
| `paste_text` | Long text is pasted as an attachment. | — |
| `paste_remove` | A pasted text is removed. | — |
| `paste_peek` | A pasted text is shown or hidden. | open: bool |
| `attach_open` | The + (attach files) panel opens. | — |
| `attachment_remove` | An attachment is removed. | — |
| `attach_refused` | A file attached to a chat on another machine is not put in the draft: too large to send there, or it did not read or copy. | place: enum |
| `image_open` | An image is opened. | — |
| `viewer_action` | The image viewer is zoomed, fitted, shown at actual size, stepped to the next or previous picture, or closed (its pointer's pans and wheel aside). | viewer_act: enum |
| `picture_action` | A picture of a reply, or the viewer's, is attached to the draft, copied, shown in Finder, fetched again, its path copied, or opened in its app. | picture_act: enum |
| `file_open` | A file named in the transcript is opened. | — |
| `link_open` | A link is opened. | — |
| `job_kill` | A command left running is stopped. | — |
| `diagram_source` | A diagram in a reply shows its source, or its drawing again. | open: bool (the source shown) |
| `diagram_open` | A diagram in a reply opens large in the image viewer (its click, its button, its menu). | — |
| `path_open` | A path in the transcript is clicked: opened as Finder would, or shown in Finder with ⌘. | far: bool |
| `answers_show` | The question the chat waits on offers choices: its reply's list items, or two buttons, are live. | count: u64 |
| `answer_pick` | One of them is sent as the person's answer (a click, Enter on it, ⌃ and its number, its menu), or kept for one of several questions; never its words. | index: u64 (from 0), count: u64, question: u64 (which of several, from 0) |
| `answer_back` | Back to the question before, of a reply that asks several. | question: u64 |
| `answers_done` | The last of several questions is answered: their picks go as one message. | count: u64 |
| `answers_leave` | Escape returns a reply that asks several questions to its text, before they were all answered. | count: u64, question: u64 |
| `answer_type` | The person sends an answer of their own while the choices were live. | count: u64, the chat props |
| `archived_toggle` | Archived chats are shown or hidden. | open: bool |
| `chats_toggle` | The Chats section opens or closes. | open: bool |
| `arrange_toggle` | The chat list's arrangement opens or closes. | open: bool |
| `list_group` | The chat list is grouped. | list_group: enum |
| `list_sort` | The chat list is sorted. | list_sort: enum |
| `list_show` | A part of the rows' second line is shown or hidden. | row_part: enum, on: bool |
| `search_open` | Search is focused (⌘F). | — |
| `search_start` | The first character is typed into search (never the query). | — |
| `search_clear` | Search is cleared. | — |
| `store_note_seen` | The store's note is put away. | — |

### Bots

| event | when | properties |
|---|---|---|
| `bot_new` | A new bot is begun (its sheet opens). | — |
| `bot_create` | A new bot's first message is sent (it is made). | folders: u64, the chat props |
| `bot_avatar_shuffle` | A bot's avatar is drawn again. | — |
| `bot_agents_toggle` | A bot's Subagents list opens or closes. | open: bool, count: u64 |
| `bot_agent_start` | A chat a bot started is seen live. | count: u64 (working at once), the chat props |
| `bot_agent_stop` | The person stops a chat a bot started. | — |
| `bot_folders_toggle` | A bot's folders open or close (a new bot's: the project list that picks its one folder). | open: bool, folders: u64 |
| `bot_folder_change` | A bot's folder is set, added or removed. | change: enum |
| `bot_folder_pick` | Folders are picked for a bot. | — |
| `bot_schedules_toggle` | A bot's schedules open or close. | open: bool, count: u64 |
| `schedule_create` | A bot's schedules grow (it made one). | count: u64 |
| `schedule_fire` | A schedule of a bot ran. | count: u64 |
| `schedule_remove` | The person removes a schedule. | — |
| `bot_far_open` | A bot of another machine is opened. | — |
| `bot_fresh` | Start Fresh on a bot. | the chat props |
| `bot_agent_ask` | Another agent's model is picked in a started bot's model list, which asks before it moves. | agent: enum (the one it would move to) |
| `bot_agent_back` | Cancel on that question. | — |
| `bot_agent_change` | The bot moves to another agent, starting fresh on its model. | the chat props (after the move) |

### Tabs

| event | when | properties |
|---|---|---|
| `tab_new` | A new tab (⌘T). | — |
| `tab_open` | A chat opens in a new tab. | — |
| `tab_pick` | A tab is picked. | — |
| `tab_close` | A tab is closed. | tabs: u64 |
| `tab_close_others` | Close Others, or Close to the Right. | side: enum |
| `tab_step` | The next or previous tab. | back: bool |
| `tab_move` | A tab is moved in its strip. | — |
| `tab_drop` | A dragged tab is dropped on a group's zone. | side: enum |
| `tab_move_group` | A tab is moved to the next or previous group. | back: bool |
| `tab_drag` | A tab drag ends. | — |
| `drag_cancel` | A drag is cancelled (Escape). | — |
| `group_split` | A group is split. | side: enum, groups: u64, by: enum |
| `group_focus` | A group is focused. | — |
| `groups_even` | Group sizes are evened. | by: enum |
| `group_resize` | A seam between groups is moved. | by: enum |

### Window

| event | when | properties |
|---|---|---|
| `sidebar_toggle` | The sidebar is shown or hidden. | open: bool |
| `sidebar_resize` | The sidebar's width is dragged. | — |
| `focus_walk` | The keyboard moves between areas (F6, ⌃Tab). | step: enum |
| `composer_focus` | Go to Composer (⌘L). | — |
| `page_scroll` | The transcript is paged. | step: enum |
| `list_close` | An open list is closed. | — |
| `scrollbar_drag` | A scrollbar drag ends. | pane: enum |
| `reload` | Reload. | — |
| `context_action` | An item of a context menu (a secondary click) is taken; what its messages do records too, with `via` `context_menu`. | surface: enum, action: the catalogue's name of what it did (none for a model taken, which records `model_pick`), press: enum |
| `path_action` | An item of a path's own menu is taken (a secondary click on a path in the transcript, or a click on another machine's). | path_act: enum, far: bool |

### Models

| event | when | properties |
|---|---|---|
| `models_toggle` | The model list opens or closes. | open: bool |
| `model_pick` | A chat's model or level changes. | the chat props |
| `models_retry` | Retry on an agent in the model list that failed or did not answer with its models. | agent: enum |

### Places

| event | when | properties |
|---|---|---|
| `places_toggle` | The Line list (branch or worktree) opens or closes. | open: bool |
| `place_pick` | A folder or worktree is picked for a chat. | worktree: bool |
| `worktree_name_open` | The New worktree level opens or closes. | open: bool |
| `worktree_name_shuffle` | Another worktree name is drawn. | — |
| `worktree_plan` | A new worktree is planned. | from_branch: bool |
| `worktree_create` | A planned worktree is made, or failed. | outcome: enum, place: enum |
| `branch_switch` | A branch is switched to. | — |
| `worktrees_review_toggle` | The merged worktrees' review opens or closes. | open: bool, count: u64 |
| `worktree_check` | A worktree in the review is checked or unchecked. | — |
| `worktrees_remove` | The review's Remove is pressed. | count: u64 |
| `worktrees_removed` | The removal ended. | count: u64 (removed), outcome: enum |
| `worktrees_dismiss` | The merged worktrees' banner is dismissed. | count: u64 |
| `projects_toggle` | The project list opens or closes. | open: bool, at_chip: bool |
| `project_open` | A folder is opened. | place: enum, bot: bool |
| `folder_browse` | Open Folder… (the system panel). | bot: bool |

### Machines

| event | when | properties |
|---|---|---|
| `machines_open` | Add Machine… (the providers). | — |
| `machine_folders_open` | A machine's folders are listed. | place: enum |
| `folder_make` | A folder is made on a machine from its folder list (Create <name> here), to be picked. | place: enum |
| `provider_open` | A provider's machines are listed. | place: enum |
| `machines_back` | Back in the machine list. | — |
| `machines_close` | The machine list is closed. | — |
| `machine_forget` | A machine is forgotten. | place: enum |
| `machine_stay` | A machine is set to stay connected or not. | place: enum, on: bool |
| `machine_rejoin` | Try Again on a lost machine. | — |
| `terminal_open` | Terminal is opened for a machine (a sign-in, also an agent's from the model list, or a key). | place: enum, login: bool |
| `machine_add` | A machine is added. | place: enum, machines: u64 |
| `machine_link` | A machine's link comes whole. | place: enum, machines: u64 |
| `machine_lose` | A machine's link is lost. | place: enum |

### Agents

| event | when | properties |
|---|---|---|
| `agents_panel_toggle` | The CLIs' panel opens or closes (Update CLIs…, or the model list's CLIs… or How to Install…). | open: bool |
| `agent_update` | An agent's update is asked. | agent: enum, place: enum |
| `agents_update_all` | Update All. | — |
| `agents_ask` | A machine is asked again what it has. | place: enum |
| `agents_check` | Check again. | — |
| `agent_update_end` | An agent's update ended. | agent: enum, place: enum, outcome: enum, failure: enum |

### CLI

| event | when | properties |
|---|---|---|
| `cli_command` | A `final window` command reaches the window. | noun: enum, verb: enum, ok: bool |

## Not events

What is typed (a draft, a name, a search, a field of a list), a highlight moving in a list, a scroll or a drag as it goes (its end is one), focus given back, and the window's own wakes record nothing: `usage_exempt` in `usage_events.blood` lists them, and its test fails on a message that is neither mapped nor listed there.
