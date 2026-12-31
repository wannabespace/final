# Analytics

A released Final.app sends its developer's PostHog project what people do in it and how much. By the owner's decision it always does: the window has no switch for it. The privacy policy (`site/privacy.html`) says so. What is sent never includes what was said or where. This file is the catalogue: every event the app can send, when, and what it carries, for building dashboards. `usage/catalogue.blood` holds the same list (`Name`), and `usage/usage_tests.blood` fails when the two differ.

## The line

**Sent**: the event's name from this catalogue; the agent kind and the model as the model list names it (one the app does not know is `other`); the reasoning level; token counts, cost where the agent gives one, context size, durations and the number of commands a turn ran; counts (chats, bots, groups, machines, folders); a machine's provider kind and whether a place is this Mac; the state of the interface as booleans and fixed values; the app's version and build, macOS's version, the CPU, the language's code and the window's size as a bucket; outcomes, a failure as a kind from a fixed list.

**Never sent**, under any name: messages, prompts, replies, thinking, commands or their output, file contents, diffs, file, folder, repository, branch or worktree names and paths, chat titles, bot names, notes or instructions, machine and host names, user names, addresses, ssh details, command lines, the person's own / commands, search queries, an agent's or a tool's own error text, anything typed into a field. Every property is a number, a boolean, a value of a fixed list, or a `token` (a model id, a level, a version, a language: checked against what the app knows, else `other`, and never longer than 64 characters); `Props` in `usage/catalogue.blood` cannot hold a free string, and a test proves it.

**Who**: a random id (UUID v4) made on the first launch and kept in `~/.final/usage/id`, the same across launches; two Macs that both run Final, once one is connected to the other, go by the lower of their two ids from then on (`SAME_USER`, with the ask of how full its disk is), so that a person is one user, and a machine only connected to sends nothing and is no user; nothing else: no name, email, hardware or serial id. Every event sets `$geoip_disable`, so PostHog adds no location. PostHog still sees the connection's IP address as any web request does; to keep none, turn on discarding client IP data in the project's settings (Settings › Project › General).

**When it is silent**: built and run from the source (no app's version), or with no key or host in `usage/posthog.blood`, nothing is recorded or sent. With `FINAL_DEBUG=1` (test windows and agents' harnesses) nothing reaches PostHog: events are written to `$HOME/.final/analytics`, and sent only to a listener on this Mac (`FINAL_USAGE_KEY` with `FINAL_USAGE_HOST=http://127.0.0.1:<port>`). 

## How it goes

The window records an event as it handles what was done (`usage/usage_events.blood` maps each message to its events), keeps them in memory, and every 10 seconds adds them to `~/.final/usage/spool` (at most 2,000 lines; past that the oldest go and `events_drop` counts them). A child of its own (`final --usage-send`) posts up to 100 at a time to PostHog's batch endpoint (`POST <host>/batch/`, `{"api_key", "batch": [...]}`), each with its `uuid` (v7) and `timestamp`; an answer of 5xx, 404, 408 or 429 (after `Retry-After`) or no answer is tried again after 15 seconds, doubling to 30 minutes, with jitter; any other 4xx drops the batch. At quit what is left goes with a sender that outlives the window. Only the window on the person's Mac sends; a server on another machine has no network code, and what happens there is known by the lines the window already gets. Turns are counted as the window sees them end: one that runs while no window is open is not. The iPhone and Android apps send their own, once the person agrees (Phones, below); the terminal client (`final` in a terminal) sends nothing: it has no network code.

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
| `failure` | `signed_out`, `rate_limited` (a throttle), `usage_limit`, `no_credit`, `spend_limit`, `overloaded`, `context_full`, `session_lost`, `agent_missing`, `network`, `refused`, `timeout`, `server_end` (cut off as Final's server or the computer went, and not gone on from), `other` |
| `theme` | `light`, `dark` |
| `list_group` | `date`, `model`, `place`, `nothing` |
| `list_sort` | `active`, `created` |
| `row_part` | `model`, `time`, `worktree` |
| `side` | `left`, `right`, `top`, `bottom`, `centre`, `window` |
| `step` | `up`, `down`, `next`, `back`, `top`, `end` |
| `pane` | `transcript`, `chats` |
| `by` | `click`, `key`, `drag`, `list` |
| `change` | `first`, `add`, `remove` |
| `command` | `new`, `model`, `update`, `settings`, `stop`, `context`, `compact`, `continue`, `fork`, `fresh`, `rename`, `attach`, `search`, `bot`, `project`, `folder`, `machine`, `branch`, `worktree`, `own`, `other` |
| `noun` | `window`, `tab`, `group`, `other` |
| `verb` | `focus`, `close`, `open`, `frame`, `move`, `width`, `height`, `other` |
| `viewer_act` | `close`, `zoom_in`, `zoom_out`, `fit`, `actual`, `toggle`, `next`, `prev`, `page_prev`, `page_next`, `play`, `sort` |
| `fork_kind` | `session`, `transcript` |
| `fork_at` | `end`, `reply`, `message` |
| `compact_why` | `line`, `asked`, `full`, `moved` |
| `page` | `list`, `machine`, `phone`, `computer`, `remove`, `left` |
| `picture_act` | `attach`, `copy`, `show`, `again`, `copy_path`, `open`, `reload`, `network`, `browser`, `leave`, `play`, `seek` |
| `file_kind` | `image`, `pdf`, `video`, `audio`, `web`, `table`, `text`, `model`, `doc`, `folder`, `other` |
| `shown_as` | `picture`, `still`, `card`, `chip`, `row`, `table`, `text`, `missing` |
| `fence` | `html`, `svg`, `csv`, `math` |
| `surface` | `chat`, `bot`, `kid`, `bots_head`, `chats_head`, `row`, `tidy`, `tidy_row`, `settings`, `key`, `mcp`, `sidebar`, `search`, `strip`, `title`, `seam`, `message`, `queued`, `reply`, `code`, `table`, `tool`, `run`, `selection`, `transcript`, `draft`, `attached`, `where`, `line`, `model`, `meter`, `mic`, `picture`, `choice`, `thought`, `link`, `other` |
| `press` | `copy`, `quote`, `cut`, `paste`, `select_all`, `other` |
| `path_act` | `open`, `reveal`, `open_with`, `copy_path` |
| `key_fault` | `invalid`, `credit`, `rate`, `disabled` |

## Events

### App

| event | when | properties |
|---|---|---|
| `app_launch` | The window opens (once its server has answered). | first: bool, theme: enum, reduce_motion: bool, sidebar_open: bool, chats: u64, bots: u64, groups: u64, machines: u64, list_group: enum, list_sort: enum, place: enum; and `$set` of the common properties on the person |
| `app_update` | The window opens on a build other than the last launch's. | from_build: u64, from_version: token |
| `app_activate` | Final comes to the front (after its first two seconds). | — |
| `app_quit` | The window closes. | session_ms: u64 |
| `update_check` | Check for Updates… is asked. | — |
| `update_ready` | A new version of Final is downloaded, proved and ready. | — |
| `update_restart` | It is taken with a restart. | count: u64 (chats working then) |
| `update_dismiss` | The foot's line about it is dismissed. | — |
| `update_back` | A version did not start well and the one before it is back. | — |
| `events_drop` | Events were dropped because the queue or the spool was full. | count: u64 |
| `storage_dismiss` | The disk warning (at the sidebar's foot) is dismissed. | count: u64 (disks nearly full) |

### Settings

Never a key, its length, its prefix or its last characters: only which CLI and what happened.

| event | when | properties |
|---|---|---|
| `settings_toggle` | The mini settings at the sidebar's foot open or close (the gear, ⌘,, /settings). | open: bool |
| `key_set` | A CLI's API key is kept from the sheet. | agent: enum, place: enum, replaced: bool |
| `key_remove_ask` | Removing a CLI's key is asked (its confirmation). | agent: enum |
| `key_remove_back` | Back from that confirmation. | — |
| `key_removed` | The removal is confirmed. | agent: enum, place: enum |
| `account_pick` | One of a CLI's sign-ins is picked. | — |
| `account_sign_in` | Signing a CLI in starts in the settings (Add Claude Account…, Add Codex Account…, Sign In…, Try Again). | — |
| `account_code` | The code its login asks for is given (never the code). | — |
| `account_sign_end` | That sign-in ended: signed in, failed, out of time (`stopped`) or left (`cancelled`). | outcome: enum, known: bool (its address was one of the accounts already) |
| `account_remove_ask` | Taking a sign-in off this Mac is asked (its confirmation). | — |
| `account_remove` | That removal is confirmed. | — |
| `dictation_toggle` | Dictation's panel (its language, its models) opens or closes. | open: bool |
| `dictation_language` | A language to dictate in is picked. | model: the name of the model that hears it, from Final's own table |
| `dictation_fetch` | The download of a model ended. | model: as above, duration_ms: u64, outcome: enum |
| `dictation_remove` | A model is taken off the disk. | model: as above |
| `dictation_microphone` | The microphone's row there is pressed, which opens System Settings. | — |
| `dictation_start` | A dictation starts. | — |
| `dictation_end` | It ended (`cancelled` before it listened, `failed` when it ended by itself); never a word of it, nor its language. | duration_ms: u64, count: u64 (how many words), outcome: enum |
| `mcp_open` | The MCP servers' page of the settings opens. | — |
| `mcp_add` | An MCP server is added there (never its name, address or command). | count: u64 (how many there are now) |
| `mcp_check` | One is asked again how it stands. | — |
| `mcp_value` | A value one takes is kept from the sheet (never the value or its name). | — |
| `mcp_sign_in` | Signing in to one starts. | — |
| `mcp_sign_end` | That sign-in ended: signed in, failed or left (`cancelled`). | outcome: enum |
| `mcp_remove_ask` | Removing one is asked (its confirmation). | — |
| `mcp_remove` | That removal is confirmed. | — |
| `key_refused` | A turn that ran on an API key failed on it. | agent: enum, key_fault: enum, and the chat props |

### Phones

| event | when | properties |
|---|---|---|
| `phone_remove_ask` | Removing a phone's way in is asked. | — |
| `phone_remove` | The removal is confirmed; count is of machines. | count: int |
| `phone_address` | The pairing code is shown for this Mac's other address. | — |
| `phone_grant` | A phone asking to pair is added. | — |
| `phone_deny` | A phone asking to pair is refused (Not Mine). | — |
| `device_add` | A machine is added to a phone or another computer that connects here. | `place` |
| `device_drop` | A computer that connects here is taken off that list. | — |
| `folders_sweep` | What subagents left on another machine is removed. | — |
| `news_dismiss` | The word of a machine learnt or to be offered is dismissed. | — |

### Turns

| event | when | properties |
|---|---|---|
| `message_send` | A message is sent (Enter, ⌘Enter). | first: bool, queued: bool, interrupt: bool, images: u64, pastes: u64, the chat props |
| `turn_start` | A turn is seen to start live (a message, a bot woken by what it started). | wake: bool, asked: bool (with a wake: one that started it ended on a question), resumed: bool (with a wake: it goes on by itself after Final's server or the computer restarted), the chat props |
| `session_start` | An agent session is seen to start live for a chat (its `started` record): what it began with, as counts. | resumed: bool, tools: u64, servers: u64, skills: u64, files: u64, plugins: u64, commands: u64, final_tokens: u64 (Final's runtime description at four bytes a token), the chat props |
| `turn_end` | A turn is seen to end live: how it ended and what it took. | outcome: enum, failure: enum, tokens: u64, input_tokens: u64, output_tokens: u64, cached_tokens: u64, cost_usd: f64, context_tokens: u64, context_window: u64, duration_ms: u64, tools: u64, asks: bool (it ended asking the person something), the chat props |
| `turn_stop` | Stop is asked of a working chat. | the chat props |
| `turn_continue` | Continue on a chat whose turn the person stopped. | the chat props |
| `limit_held` | A chat is seen held at a usage limit or a throttle, waiting to go on by itself. | wake: bool (its reset is known), count: u64 (minutes until it goes on), the chat props |
| `limit_resume` | A held chat goes on by itself as its limit resets. | the chat props |
| `limit_try_now` | Try Now on a held chat. | the chat props |
| `limit_stop_wait` | Stop Waiting on a held chat. | the chat props |
| `limit_continue` | Continue on another model or CLI from a chat stopped at its limit. | agent: enum (the CLI it goes on with), the chat props |
| `limit_dismiss` | The limits banner at the sidebar's foot is dismissed. | (none) |
| `limits_toggle` | The limits' popover over that banner opens or closes. | open: bool, count: u64 (CLIs and accounts near or at a limit) |
| `spent_toggle` | The usage page of the mini settings opens or closes. Nothing it says is sent. | open: bool |
| `spent_days` | It shows the other span of days. | count: u64 (7 or 30) |
| `turn_retry` | Retry after a failed turn. | the chat props |
| `queue_interrupt` | Interrupt (Send, with no turn running) on a queued message: it is read now. | the chat props |
| `queue_edit` | Edit on a queued message that was not read: it is the draft again. | the chat props |
| `queue_remove` | Remove on one. | the chat props |
| `chat_continue` | Continue in a New Chat. | the chat props |
| `chat_fork` | A chat is forked: Fork or Fork From Here under a reply, Edit in New Chat beside a message, Fork Chat, /fork, their menus. | fork_kind: enum, fork_at: enum, the chat props (the chat forked) |
| `chat_continue_agent` | Another agent's model is picked in a started chat's model list: a new chat on it in the same folder, the draft moved there. | the new chat's props |
| `context_toggle` | What Fills the Context opens or closes. | open: bool |
| `compact_asked` | Compact Now, in the meter's panel, the Chat menu, /compact. | the chat props |
| `chat_compacted` | A chat's context is cut and its agent begins a new session, seen live. | compact_why: enum, handover: bool (the model wrote one), context_tokens: u64 (what it held), given_tokens: u64 (about what the new session was given), the chat props |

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
| `viewer_action` | The viewer is zoomed, fitted, shown at actual size, stepped to the next or previous file or a PDF's next or previous page, a video in it played or paused with Space, a table in it sorted by a column, or closed (its pointer's pans and wheel aside, and a table's sideways scroll). | viewer_act: enum |
| `picture_action` | A file a reply shows, or the viewer's, is attached to the draft, copied, shown in Finder, fetched again, its path copied, or opened in its app; a page in the viewer is reloaded, given the network (for that page, until the window quits), opened in the browser, or the address it wanted to leave for is opened in the browser; a sound a reply shows is played or paused, or moved along, in its row. | picture_act: enum |
| `file_shown` | A file a reply names as a Markdown image is first shown, once the window knows how: its kind, how it shows (a picture, a still, a page's picture among them, a card of Quick Look's thumbnail, a chip, a sound's row, a table's first rows, a text's first lines; `missing` when it is not there), its size, and whether it is on another machine. Never its name or path. | file_kind: enum, shown_as: enum, bytes: u64, far: bool |
| `file_open` | A file named in the transcript, or carried by the draft, is opened. | — |
| `link_open` | A link is opened. | — |
| `job_kill` | A command left running is stopped. | — |
| `diagram_source` | A diagram in a reply shows its source, or its drawing again. | open: bool (the source shown) |
| `fence_preview` | A fence in a reply opens what it makes large in the viewer (an `html` page in its sandbox, an `svg` picture, a `csv` or `tsv` table) on its Preview, or a `math` fence shows its source or its formula again (`open`: the source shown). | fence: enum, open: bool |
| `diagram_open` | A diagram in a reply opens large in the image viewer (its click, its button, its menu). | — |
| `path_open` | A path in the transcript is clicked: opened as Finder would, or shown in Finder with ⌘. | far: bool |
| `answers_show` | The question the chat waits on offers choices: its reply's list items, or two buttons, are live. | count: u64 |
| `answer_pick` | One of them is sent as the person's answer (a click, Enter on it, ⌃ and its number, its menu), or kept for one of several questions; never its words. | index: u64 (from 0), count: u64, question: u64 (which of several, from 0) |
| `answer_back` | Back to the question before, of a reply that asks several. | question: u64 |
| `answers_done` | The last of several questions is answered: their picks go as one message. | count: u64 |
| `answers_leave` | Escape returns a reply that asks several questions to its text, before they were all answered. | count: u64, question: u64 |
| `answer_type` | The person sends an answer of their own while the choices were live. | count: u64, the chat props |
| `centre_toggle` | The command centre opens or closes (⌘K); what is typed there is never sent. | open: bool |
| `archived_toggle` | Archived chats are shown or hidden. | open: bool |
| `chats_toggle` | The Chats section opens or closes. | open: bool |
| `bot_fold` | The subagents under a bot's row open or shut. | open: bool, count: u64 |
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
| `bot_agent_message` | An agent gives another a message (`final send`), seen live in its transcript. | queued: bool (it was working, so it reads it at its next step), the chat props |
| `bot_agent_halt` | A bot stops chats it started (`final stop`), seen live in its transcript. | count: u64 (stopped by that call), the chat props |
| `bot_folders_toggle` | A bot's folders open or close (a new bot's: the project list that picks its one folder). | open: bool, folders: u64 |
| `bot_folder_change` | A bot's folder is set, added or removed. | change: enum |
| `bot_folder_pick` | Folders are picked for a bot. | — |
| `bot_schedules_toggle` | A bot's schedules open or close. | open: bool, count: u64 |
| `schedule_create` | A bot's schedules grow (it made one). | count: u64 |
| `schedule_fire` | A schedule of a bot ran. | count: u64 |
| `schedule_remove` | The person removes a schedule. | — |
| `bot_far_open` | A bot of another machine is opened. | — |
| `bot_agent_change` | Another agent's model is picked for a started bot, which its next turn moves to. | the chat props, the agent and model the ones picked |

### Groups

| event | when | properties |
|---|---|---|
| `chat_beside` | A chat opens to the side of the focused group (Open to the Side, a middle click). | — |
| `chat_drag` | A chat dragged by its row or its title is let go; its side where it landed, `window` out of the window, none where it landed nowhere. | side: enum |
| `drag_cancel` | A drag is cancelled (Escape). | — |
| `group_split` | A group is split. | side: enum, groups: u64 |
| `group_close` | A group is closed, or the only one's chat (`groups` 1). | groups: u64 |
| `group_focus` | A group is focused. | — |
| `group_swap` | The focused group changes places with the next or the previous one. | back: bool |
| `groups_even` | Group sizes are evened. | by: enum |
| `group_resize` | A seam between groups is moved. | by: enum |

### Window

| event | when | properties |
|---|---|---|
| `sidebar_toggle` | The sidebar is shown or hidden. | open: bool |
| `sidebar_resize` | The sidebar's width is dragged. | — |
| `focus_walk` | The keyboard moves between areas (F6). | step: enum |
| `composer_focus` | Go to Composer (⌘L). | — |
| `page_scroll` | The transcript is paged. | step: enum |
| `list_close` | An open list is closed. | — |
| `scrollbar_drag` | A scrollbar drag, or a press on its track, ends. | pane: enum |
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
| `place_pick` | A folder or worktree is picked for a new chat. | worktree: bool |
| `worktree_name_open` | The New worktree level opens or closes. | open: bool |
| `worktree_name_shuffle` | Another worktree name is drawn. | — |
| `worktree_plan` | A new worktree is planned. | from_branch: bool |
| `worktree_create` | A planned worktree is made, or failed. | outcome: enum, place: enum |
| `branch_switch` | A branch is switched to, from a new chat or a started one. | — |
| `branch_name_open` | The New branch level opens or closes. | open: bool |
| `branch_create` | A new branch is asked of the folder, from the Line list or its level. | from_branch: bool |
| `worktrees_review_toggle` | The merged worktrees' review opens or closes. | open: bool, count: u64 |
| `worktree_check` | A worktree in the review is checked or unchecked. | — |
| `worktrees_remove` | The review's Remove is pressed. | count: u64, far: bool (any on another machine) |
| `worktrees_removed` | The removal ended. | count: u64 (removed), outcome: enum, far: bool |
| `worktrees_dismiss` | The merged worktrees' banner is dismissed. | count: u64 |
| `projects_toggle` | The project list opens or closes at the composer's Where chip. | open: bool |
| `project_open` | A folder of the project list is picked: where a new chat starts, or a bot's folder. | place: enum, bot: bool |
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
| `machine_give` | A machine is given to the project's agents for subagents, or taken back. | place: enum, on: bool |
| `machines_toggle` | The Machines panel (File › Machines…) opens or closes. | open: bool |
| `machine_page` | A page of the Machines panel opens: the list, a machine's, a phone's or another computer's way in, taking a way in back, removing what subagents left. | place: enum, page: enum |
| `machine_rejoin` | Try Again on a lost machine. | — |
| `machine_start` | A stopped machine is started, for a message sent to it or by Start. | place: enum |
| `terminal_open` | Terminal is opened for a machine (a sign-in, also an agent's from the model list, or a key). | place: enum, login: bool |
| `machine_add` | A machine is added. | place: enum, machines: u64 |
| `machine_link` | A machine's link comes whole. | place: enum, machines: u64 |
| `machine_lose` | A machine's link is lost. | place: enum |

### Agents

| event | when | properties |
|---|---|---|
| `agents_panel_toggle` | The CLIs' panel opens or closes (Update CLIs…, or the model list's CLIs…). | open: bool |
| `agent_update` | An agent's update is asked. | agent: enum, place: enum |
| `agents_update_all` | Update All. | — |
| `agents_ask` | A machine is asked again what it has. | place: enum |
| `agent_update_end` | An agent's update ended. | agent: enum, place: enum, outcome: enum, failure: enum |
| `lacks_dismiss` | That a machine has no CLI ready (at the sidebar's foot) is dismissed. | place: enum |

### CLI

| event | when | properties |
|---|---|---|
| `cli_command` | A `final window` command reaches the window. | noun: enum, verb: enum, ok: bool |

## Phones

The iPhone and Android apps send a few of the events above to the same project, from the phone itself, with the same line: never a message, a reply, a title, a name, a path, a host, a user, an error's text, a search or anything typed. `ios/FinalKit/Sources/FinalKit/Usage.swift` and its twin `android/kit/…/Usage.kt` are the code, with tests on the same cases; each one's `Props` holds only numbers, booleans, values of enums and a `Token` only that file makes. The key and host are `usage/posthog.blood`'s `PHONE_KEY` and `HOST`: `ios/gen.swift` and `android/gen.swift` write them into the generated `Tokens.swift` and `Tokens.kt`, so run both after changing either.

**Consent**, unlike the Mac: Apple's App Review Guideline 5.1.1(ii) asks for it even for anonymous usage data. Nothing is recorded, queued or sent, and no id is made, before the person says Share. They are asked once, after the first launch's animation (Share how you use Final?, with Share and Don't Share alike; closing the sheet is Don't Share), and Share usage at the foot of Machines gives or takes it back at any time: off empties the queue and deletes the id, and on again makes a new one. With no key or host nothing is recorded and nobody is asked; only the Privacy Policy link is there.

**Who**: a random UUID made at Share, as `distinct_id`. `$lib` is `final-ios` or `final-android`, which tells the phones from the Mac (`final`). Every event also carries `app_version`, `app_build`, `os_major`, `os_minor` (iOS's or Android's version), `language`, `$lib_version` and `$geoip_disable`, and `app_launch` sets the first five on the person (`$set`); there is no `arch`, `window` or `via`.

**How it goes**: at most 500 events wait in a small file of the app's caches (past that the oldest go, uncounted), sent up to 100 at a time 10 seconds after one is recorded and as the app goes away, each with a `uuid` (v4). No answer, 404, 408, 429 and 5xx are tried again after 15 seconds, doubling to 30 minutes (or after `Retry-After`); any other 4xx drops the batch.

**Silent**: the demo (`final://demo`), and debug builds and tests, which never use the key above: a debug build sends only to a listener on the phone's own loopback, given as launch arguments (`-usagekey phc_test -usagehost http://127.0.0.1:<port>`; on Android the extras `usagekey` and `usagehost`).

The chat props are `agent`, `model`, `model_ran`, `level`, `place` (`ssh`, `tailscale`), `bot` and `kid`, as on the Mac.

| event | when | properties |
|---|---|---|
| `app_launch` | The app is in front for the first time since it started, or the person just agreed to share. | first: bool (the first of this id), theme: enum, reduce_motion: bool, machines: u64 |
| `app_activate` | The app comes back in front. | — |
| `machine_add` | A machine is added, typed or by pairing. | place: enum, machines: u64 |
| `machine_forget` | A machine is forgotten. | place: enum |
| `machine_link` | A machine's link of its every chat comes whole, once a launch. | place: enum, machines: u64 |
| `project_open` | A folder is opened, once a launch. | place: enum |
| `file_open` | A tap on a file a reply shows, once it is here or could not be shown; never its name. | kind: enum (image, pdf, video, audio, web, table, text, model, doc, folder, other), outcome: enum (ok, failed) |
| `chat_new` | A new chat comes on screen. | — |
| `chat_open` | A chat comes on screen, also on coming back to it. | bot: bool, archived: bool, place: enum |
| `chat_archive` | A chat is archived. | bot: bool |
| `chat_unarchive` | A chat is unarchived. | bot: bool |
| `chat_rename` | A chat or a bot is renamed (never the title). | outcome: enum (ok) |
| `message_send` | A message is sent. | first: bool, queued: bool, images: u64, the chat props |
| `turn_stop` | Stop is asked of a working chat. | the chat props |
| `turn_continue` | Continue on a chat whose turn the person stopped. | the chat props |
| `queue_interrupt` | Interrupt (Send, with no turn running) on a queued message: it is read now. | the chat props |
| `queue_edit` | Edit on a queued message that was not read: it is the draft again. | the chat props |
| `queue_remove` | Remove on one. | the chat props |
| `turn_end` | A turn a message of this phone began ends, counted once, by the link it was sent on; one that ended while the phone was away is counted as it links again, and lost if the app was closed. | outcome: enum, failure: enum, tokens: u64, cached_tokens: u64, cost_usd: f64, context_tokens: u64, context_window: u64, duration_ms: u64, tools: u64 (when the transcript was held throughout), asks: bool, the chat props |
| `model_pick` | A chat's model or level is picked. | the chat props |
| `answer_pick` | A choice a reply offers is taken; never its words. | index: u64 (from 0), count: u64, question: u64 (from 0) |
| `bot_new` | A new bot comes on screen. | — |
| `bot_create` | A new bot's first message is sent. | folders: u64, the chat props |

A turn sent from the phone while the Mac's window is open is counted by both, each under its own id and `$lib`: add up `turn_end` for one `$lib`, not both.

### Switching the phones on

The code ships switched off: with `PHONE_KEY` empty the phones collect nothing, and what the stores are told says so. The release that sets `PHONE_KEY` to `KEY`'s (then `swift ios/gen.swift` and `swift android/gen.swift`) changes these with it, and no earlier one does:

1. **The privacy manifest**, `ios/App/PrivacyInfo.xcprivacy`: the empty `NSPrivacyCollectedDataTypes` becomes

```xml
	<key>NSPrivacyCollectedDataTypes</key>
	<array>
		<dict>
			<!-- Which features are used: an app launch, a chat opened, a message sent (never its words). -->
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeProductInteraction</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<false/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAnalytics</string>
			</array>
		</dict>
		<dict>
			<!-- How much a turn used: tokens, cost, time, commands run, the model, how it ended. -->
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeOtherUsageData</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<false/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAnalytics</string>
			</array>
		</dict>
		<dict>
			<!-- A random id of this install, made when the person agrees and deleted when they stop. -->
			<key>NSPrivacyCollectedDataType</key>
			<string>NSPrivacyCollectedDataTypeDeviceID</string>
			<key>NSPrivacyCollectedDataTypeLinked</key>
			<false/>
			<key>NSPrivacyCollectedDataTypeTracking</key>
			<false/>
			<key>NSPrivacyCollectedDataTypePurposes</key>
			<array>
				<string>NSPrivacyCollectedDataTypePurposeAnalytics</string>
			</array>
		</dict>
	</array>
```

2. **The App Store privacy label** (App Store Connect, App Privacy): from Data Not Collected to three types, each with purpose Analytics, not used for tracking and not linked to the user: Usage Data, Product Interaction (which features are used); Usage Data, Other Usage Data (what a turn used); Identifiers, Device ID (the random id of the install). Not linked holds only while no event carries an account, a name or an address: switch on Discard client IP data in the PostHog project first, since every request shows it the phone's IP address.
3. **Google Play's Data safety form**: collects data, yes; shares it, no (PostHog processes it for the developer); encrypted in transit, yes. App activity, App interactions and Other actions, and Device or other IDs: collected, optional, for Analytics.
4. **The privacy page**, https://final.marrowkit.com/privacy: what is sent and never sent, that it is asked first and how to stop, the random id, and PostHog (EU) as the processor.
5. **The review notes**, `ios/TestFlight.md` and the stores' own: "It collects no data and has no analytics or accounts" becomes "It has no accounts. Once, it asks whether to share anonymous usage (which features are used and how much each turn used, never what is written, names or paths); nothing is collected before Share, and Share usage at the foot of Machines stops it."

## Not events

What is typed (a draft, a name, a search, a field of a list), a highlight moving in a list, a scroll or a drag as it goes (its end is one), focus given back, and the window's own wakes record nothing: `usage_exempt` in `usage/usage_events.blood` lists them, and its test fails on a message that is neither mapped nor listed there.
