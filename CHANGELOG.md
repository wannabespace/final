# Changelog

## Next

On Linux

- Final runs on Linux, x64 and arm64, from Ubuntu 22.04 on: an AppImage, which updates itself, and a .deb. Chats on the
  machine itself and on those you reach by ssh, and the `final` command.
- Dictation and reading the text of a picture stay on the Mac.

On Windows

- Final runs on Windows 10 and 11, x64: chats on the PC itself and on the machines you reach by ssh, the `final`
  command, and updates of its own. It needs Git for Windows, as Claude Code's commands do.
- Dictation, reading the text of a picture and opening as you sign in to the computer stay on the Mac.
- A phone or another computer cannot open the chats of a Windows PC yet.

The command line

- `final` manages every chat and agent from any shell, so an agent of another app can set Final up: `final list` shows
  them and `final add` makes an agent that lasts, with its folders, model and first message.
- `final status`, `set`, `send`, `stop`, `read` and `chat --id` take any chat by its id or name, `final schedule --for`
  another agent's schedules, and `final archive` and `final restore` put one away and back. A subagent still reaches
  only what it started.
- `final spawn --on` is `final spawn --machine`, as in `final machines`. `--machine best` lets Final choose where a
  subagent works: this machine or one you gave the project, whichever is free and has the fewest chats at work. It says
  where and why, starts nothing and never takes a machine that costs money.

Your chats are kept at once

- With many commands at work at the same moment, a message or a reply could wait seconds to be written down, and was lost
  if the computer went off right then. It is written at once now, and a save takes less time.
- A list of chats that cannot be read says so, on the phone too, and is never shown as empty.

Pictures in a message

- A picture you paste, drop or pick leaves "[Image 1]" in your words, at the caret, and its thumbnail bears the number, so
  you can write "make [Image 1] look like [Image 2]" and the agent knows which is which. Take a picture out and the others
  are numbered anew. It is so on the phones and in the terminal too.
- In the window a click on the tag in a message you sent opens its picture.

Every worktree

- The list under the branch has every worktree of the repository, wherever it lies and whatever made it, on this Mac and
  on your other machines, those on no branch too. Two whose folders have one name show as much of the path as tells
  them apart. On phones as well.
- A chat in such a worktree is under its project everywhere, also once the worktree is gone: Continue goes on in the
  project's folder.
- A project opened through a link and the same folder opened by its own path are one project, by the name you opened it
  by first, with all its worktrees.
- The worktrees of a bare repository are one project: the worktree on its main branch, else the first.
- Archiving a chat takes away only a worktree that Final made.

What all your machines used

- Usage… in the settings counts the chats of every machine as one, or of one you pick, by model, project or machine. A
  machine that cannot be asked now is named as left out, and none is started for it. Days are your own, whatever a
  machine's time zone.
- Dollars are reckoned for every model of every CLI from the makers' list prices, or shown for none: then the page says
  which model has no price. It is what the use would cost by API key, not what you paid.
- The bars of 30 days are all drawn: the last days were missing.

On iPhone, iPad and Android

- What comes in a chat lifts the rows over it smoothly, where each step and reply threw the chat up in one frame.
- A new chat's first message sends the composer down with its caret, and the keyboard stays.
- Steps, thoughts and subagents open from the line you tapped, which stays under your finger, and turn back from where
  they are.
- A question keeps its card while your answer is on its way, on iPhone and iPad.
- A search of the chats that finds nothing says so.
- Chats move to their place in the list as they are archived, restored or used.
- The first screen is one sentence and one button: any Mac or Linux machine with SSH will do. Later machines are added
  by the + over the list.
- On Android a reply comes by whole blocks, as on the Mac, and a picture is thrown away by a flick.

Subscriptions on every machine

- The limits at the foot of the sidebar list every sign-in of every CLI on every machine you added, with what is left and
  when it resets. One that several machines are on is one line with its newest reading; a machine that does not answer
  says so. "Limits…" in the app's menu opens them at any time.
- A chat on another machine speaks of that machine's sign-ins and API key at once, never of this Mac's.
- Ways on from a limit: only a sign-in with room is offered, the one with most left first, and one that would run on an
  API key says so.
- A reading older than an hour says when it was read, a limit of one model alone is named, and what a CLI does not tell
  is never shown as full.
- A sign-in changed in a terminal shows within seconds, on the phones too.

## 0.2.1

Updates by themselves

- An update that changes only the window leaves Final's server, and the agents it keeps at rest, running.
- A new version goes in when you quit Final, and the next start is that version.
- Left open and unused for half an hour, with no chat at work on this Mac and nothing half done, Final restarts into it
  behind the app you are in. Your chats, drafts and the caret come back as they were.

Your chats across versions

- A later version can change how Final keeps your chats and still open the ones you have. A copy of them as they were
  goes to `~/.final/backup` first. A Final older than your chats leaves them alone and says to update.

Keys

- ⌘D opens a new chat at the right of this one, ⇧⌘D under it. Dictation is ⇧⌘M now, and the branch or worktree ⇧⌘B.

Many chats

- With tens of thousands of chats Final starts without a pause, answers a key at once and rests while you do.
- When macOS is short of memory, Final lets go of the chats and pictures it does not show. They come back as you
  open them; a chat with a draft or a message on its way stays.
- Grouped by project, two projects whose folders have the same name are two groups, told apart by their path or their
  machine. On a phone as well, and on Android a worktree's chat is under its project.

Chats of a machine that is off

- This Mac keeps other machines' chats to read while they are off: those active or opened here in the last 30 days,
  lasting agents, and what works or waits for you, up to 500 MB in all, the longest unused going first. An older chat
  stays in the list, and opens once its machine answers. Nothing is ever removed on the machine itself.
- A machine you forget takes its copies off this Mac at once, the files its replies showed too. On a phone as well.
- Search asks the machines that are connected too, so what was said in an older chat there is found. On one that is
  off, it is found by its title.
- Final opens faster with thousands of chats on other machines.

Machines

- A machine only this Mac reaches, one of its OrbStack or behind a jump host, can be added to your other computers too:
  they go to it through this Mac while it is awake. One that is stopped is not started by that.
- A change of network or a lost link is noticed in about ten seconds while you look at Final, and mended by itself. One
  that is back within half a minute shows nothing at all; one that lasts, or that a message of yours waits for, is said
  in one calm line, with nothing red. A machine that did not answer is tried again every quarter of a minute.
- A chat of another machine opens with its messages at once, with no empty moment first.
- A message sent as the network drops and comes back reaches the agent once: what the old link still delivers does not
  count. From the phones as well.
- A machine that does not answer no longer holds up the files and branches of the others, and Final never starts a stopped
  one to look at a folder. A picture that did not come from a machine comes once it answers.
- What an agent has said stays when Final's server there is stopped in the middle of a reply.

Subagents on other machines

- One at its limit there can go on with another CLI of that machine, as one here can: you choose it, and its agent
  still gets its commits and hears how it ends. This Mac needs a link to that machine to know its CLIs.
- Once you archive one, its folder there goes too, also when what Git ignores in it is only a copy of what the
  project's own folder has. A folder with changes that are not committed always stays.
- What else Git ignores there, such as `node_modules` or an `.env`, keeps the folder. The machine's page in Machines
  says how much and what, with a button to remove it, which asks first. With the machine off, it goes once
  the machine answers.
- A clean-up cut by a lost link is finished on the next one.

Phones

- On Android a message sent while the machine cannot be reached stays in the chat as "Not sent", with Edit and Remove,
  survives the app's end, and goes once when the link is back. Retry sends the pictures again too.
- On Android the model list says what is left of each agent's limits and, where an agent has several accounts, which one
  the chat runs on. The context sheet has the limits too.
- On Android a worktree that could not be made says why and leaves your message in the field, and the line where a chat
  was compacted opens to the hand-over.
- On Android a chat that asked you something says that it needs you until you answer, also once you have opened it.
- On both phones the pictures and files in a subagent's reply show and open when it works on another machine.
- Final is an iPad app too, and fits an iPhone Duo opened: every chat of every machine on the left, grouped by project,
  the open one on the right. Machines are a row over the list. Narrow or folded, it is the iPhone's one column.
- With a keyboard on an iPad or iPhone: Return sends or takes the first row of a list, Shift+Return is a new line, ⌘N a
  new chat, ⌘. stops.
- iPhone: the message field and its / and @ lists have the phone's own soft corners, one inset on every side and a round
  Send, which is only a faint arrow while there is nothing to send.

Small things

- A chat opened from a search by a line said in it opens at that line, its words selected, however far back it is.
- The @ list finds a file by small letters in any alphabet and without its accents: "resume" finds "Résumé".
- A device's long name is cut between words, and counts letters: one in Cyrillic is no longer cut at half.
- What moves no longer jumps: a message you send lifts the chat and comes to rest, a working turn grows without a hitch,
  the sidebar's rows close to the end, and a question's page turned back half way goes back from where it is.
- A command shown while it is written no longer has an "r" where a line ends the Windows way, and an emoji in it is whole.
- An agent's schedule reads times as cron does: names of months and days (`MON-FRI`), `@daily` and the like, and a day
  that comes less than once a year. One meaning changes: `0 9 */2 * 1`, a step on the day with a weekday, runs on
  the days that are both, where it ran on either.

## 0.2.0 (2026-12-31)

The command centre

- ⌘K opens one place with every chat, agent and command, and your projects, machines, models and settings. With
  nothing typed it shows what needs you first, then your latest chats and agents and a few commands. Type and the best
  match is first; what was said in a chat is found too, under the rest. Enter opens, ⌘Enter opens a chat to the
  side, → shows what else a chat's row can do. It works with the sidebar hidden, and leaves it hidden.
- The sidebar's list groups by Project, which was called Place. By date is still how it begins.
- The sidebar's search is on ⌘F now. Pressed again, it selects what was typed.
- Typed in the wrong keyboard layout, a name is found in both all the same.
- In the terminal, Ctrl+K has the commands under the chats.

In the terminal

- `final` opens Final in the terminal you are in, on the chat you used last there: `final ~/app` in a folder,
  `--chat <id>` on a chat, `--new` and `--list`. The same on a Mac, on Linux and over ssh.
- An agent's `final help` lists `final window`, `tab` and `group`, by which it opens, moves and sizes
  Final's windows and the chats in them. New: `window move`, `window size`, and `frame` on `top`, `bottom`, `center`.
- It was drawn anew. What you said stands apart from the replies, a finished turn's commands fold into one line
  (Ctrl+O opens them), long prose keeps a readable width, and the message box says the model, the folder, the
  branch and how full the context is.
- What needs you, works, waits for a limit or was not sent has a mark and a word of its own, and the keys under the
  message box are those that act now. Esc stops a turn. `/context` says what the context holds, the tokens and the cost.
- A new chat says where it will work and on what, with your last chats an arrow key away.
- It takes your terminal's own colours, light or dark, and draws well without any.

Agents

- An agent asks how it stands with `final status`: model, context, tokens, cost, limits, folders, what it left
  running. `final set` changes its name, model and folders, or a subagent's name and model; the chat says who did it.
- An agent's subagents are folded under it in the sidebar and on the phones until you open them with its chevron, and
  stay as you left them. Shut, the agent's row says what goes on in them, what failed and what waits for a limit.
- Ten thousand chats take half the memory in the window and a fifth in the server, and pictures leave memory with
  the chat that shows them.
- The window's top is lower by 8 points: less empty room over the search and in a chat's title strip.
- The rows of the sidebar no longer bounce while many chats start and end at once: each is in its place at once.
- Sixteen subagents of an agent work at once, not four, each started a moment after the one before. The agent's
  chat shows them where it started them: what each does now, for how long, what it asks and what it wrote to
  another, in columns once they are many, and as one line once all ended. A press opens one.
- Agents write to one another with `final send`: a subagent to the agent that started it or to its other subagents,
  a lasting agent to another, by name or id. The message shows who sent it, and a press opens that chat. An
  agent steers its own subagents as often as it needs; of the others, after 8 in a row with no word from you the
  next is refused. One you stopped or archived is not woken.

Accounts

- Codex and Grok keep several sign-ins, as Claude Code does: add one in the settings, pick it in the model list. Each has
  its own limits and its own login, and a chat goes on when its account changes. Where its maker does not take the
  old session up under the new account, the chat goes on in a new one, told what came before. Antigravity's CLI
  keeps only one sign-in.
- A turn that reaches a limit goes on by itself as another of the CLI's sign-ins, the one with most left, in the same
  chat and on the same model, and the chat says so. With all of them out it waits for the first to reset. A new chat
  takes one that is still open. It never takes an API key, another CLI or another model.

At a limit

- Subagents that wait for one limit are one line in their agent's chat, "5 wait for the limit · back at 15:45", with
  Try Now, Continue on… and Stop Waiting once for all of them. Their agent is told once: who waits, until when, and
  which other models could run.
- A subagent that goes on on another CLI goes on under the same agent, in a copy that has read all it did.
- With nowhere to go on, the alert says why ("Codex is at its limit until 16:00, Grok is signed out.") and offers
  Choose a Model…. After "Still limited", with no credit left or on an error Final does not know, the ways are there too.
- The iPhone and Android apps have the same buttons, and `final` in the terminal has them as a list: `/limit`.
- Codex's own words of a limit that also offer more credits are read as a limit, so the chat waits for the reset. A
  reset said by its date ("Dec 28 at 3pm") is understood.

Your other devices

- A machine you add can be added to your phones and other computers too: its page lists them, each with Add, and
  the foot of the sidebar asks once. Nothing is given unasked. The device then has the machine in its list, says
  which Mac added it, and can remove it. Only public keys move.
- An OrbStack or Boat machine goes to a phone through this Mac, while it is awake.
- Taking a device out takes the machine off its list as well.
- Two computers connected to one machine no longer end each other's server when their Finals are not the same build.
- A Boat sandbox that was deleted says so, and is not tried again.
- Check for Updates… lists your devices, each with the version of Final on it: this Mac, your machines, your other
  computers, your phones. One press brings up to date those that can be from here: a machine once its turns end, and
  another Mac's own Final is told to look for its update. A stopped machine is not started for it.
- After this Mac updates, the foot of the sidebar says once how many devices are behind.
- Where a machine has a newer Final than this Mac, or another computer put one here, Final says which to update, with the
  button for it.

Merged worktrees

- The review of merged worktrees lists those on your other machines too, of every repository your chats and projects
  know there, under each machine's name and free room and with the size of each. On a machine without a Trash
  they are removed for good; one with work of its own, a process or a running chat in it is never offered.

Search

- ⌘K searches with the sidebar hidden too: it opens the sidebar.

Continue

- A chat you stopped goes on from where it was: the play button where Stop stood, Continue beside "Stopped after",
  its row's play button or right click, Chat > Continue or `/continue`, in the terminal and on the phones too. An
  agent goes on with the subagents that Stop had stopped. A new chat is `/new`; Continue in a New Chat is in
  the Chat menu and the right click.

Subagents

- A subagent's question shows in the chat of the agent that started it too, with its choices and a field for your
  own words: answer there or in the subagent. Both say who answered, you or the agent. When the agent leaves one
  unanswered, its chat needs you. In the terminal and on the phones too.

Dictation

- The microphone in the composer, or ⌘D, writes what you say where the caret is, as you say it. Press it again or
  Escape to stop: the words stay, and nothing is sent until you send it. Send while it listens takes the last words
  along.
- It hears 78 languages with small models that run on your Mac. The first press asks which language and downloads
  its model (30 to 40 MB). What you say never leaves your Mac and is never written to its disk.
- Right-click the microphone, or open Dictation… in the settings, for the language, the microphone and the models kept.

On the phones

- A subagent on another machine says which, in its row and its chat, and why it failed. Stop works on one whose
  machine does not answer.
- iPhone: a short chat opens at its end, not with its last rows under the composer, or empty at the largest text size.
- With the largest text, names, accounts and machines go on to the next line in place of being cut.
- iPhone: a message written with no link shows in its chat as not sent, with Edit and Remove, and goes once the link is
  back, its pictures too, also when the app was closed meanwhile. A chat says when its machine cannot be reached.
- iPhone: Retry sends a message with its pictures. A worktree that could not be made keeps what you wrote and says why.
- iPhone: a check in the background looks at each machine anew, so a turn that ended while the app slept rings.
- iPhone: the model sheet picks which of a CLI's accounts a chat runs on and says what is left of each CLI's limits; the
  context sheet says each limit and when it resets. The context's percentage is there while the first turn runs.
- iPhone: the line of a compaction opens to the hand-over.

Files on the phones

- iPhone and Android: a card says a file's size before you tap it, then how far it is, with Cancel. A fetch that was
  cut off goes on from where it stopped, a file opened again is not fetched again, and there is no size limit but the
  phone's room.
- iPhone: a video or a sound is heard with the ringer off, large videos and WebM play, and one the phone cannot play
  says so, with Share, in place of a black player.
- Android shows a reply's videos, sounds, tables, texts and folders, where it said "It is not a picture this phone
  can show", and opens a PDF or a document in the phone's app for it.
- GIF and animated WebP move once opened, and SVG shows. A very large picture shows whole.
- Share in every viewer saves a file to Photos or Files or hands it on. Tap a path in a reply to Open it.

## 0.1.5 (2026-12-29)

MCP servers

- Settings has MCP Servers…: add a server by its address or its command, sign in to it in the browser, see how
  each stands and remove it. Its sign-in and keys are kept in the Keychain.
- Every agent reaches them with a command in its shell, `final mcp`, so none of their tools fill its context. An
  agent lists servers and calls them; only you add one, sign in or remove it.
- `final mcp` works in your terminal too, and on other machines, which have their own servers.

After a restart

- A chat that was at work when the Mac restarted, or when Final's server ended, goes on by itself, where it was.
  It is told what happened, and its transcript says "Went on after a restart".
- Final's server starts as you log in, with no window. macOS says so once, and Login Items in System Settings
  turns it off. Nothing runs before you log in.
- A turn cut again and again with nothing done, or more than a day ago, waits for you with Continue. A message its
  CLI may not have read is never sent twice: Final says so, and Retry sends it.

What you used

- Usage… in the settings at the sidebar's foot says what every chat of this Mac used in the last 7 or 30 days: the
  tokens in all, a bar a day, and each model with its turns, tokens and, for Claude Code, cost. The limits and the
  meter's panel lead there too. It is read from your own chats and sent nowhere.

What a reply shows

- An HTML file a reply shows is a picture of the page, in the chat, in place of a chip. Final runs the page
  once, unseen, with no network, sound or dialogs and only the files of its folder, takes the picture and
  closes it. A click opens the page itself, as before.
- A page that draws nothing, never finishes or takes too much memory stays a chip with Run page.
- No page, in the viewer either, can make peer connections or speak before you press something in it.

Finding what was said

- `final recall`, which a model searches all chats with, shows the place in a long reply that says what was asked, not
  the reply's start.

A project's own instructions

- Every model is told where a project keeps its instructions for agents, `AGENTS.md` and `CLAUDE.md`. Nothing of them
  is loaded for it: it reads them when it needs them.

Anonymous usage

- Final now tells us which features are used and how much each turn used: never what you write, a name, a path
  or a title. The privacy policy says what.

## 0.1.4 (2026-12-29)

Talking to an agent

- A message sent while an agent works goes in between two of its steps, with every CLI. Codex, Antigravity
  and Grok used to keep it until the turn ended.
- Each waiting message has Interrupt, Edit and Remove. Interrupt stops the running step and has that message
  read now; the others keep their order. The terminal has /now, /edit and /remove, and the phones have all
  three.
- A message is sent once, even if Final or a CLI stops. One that may not have been read says "Maybe not read"
  and waits for you.
- An agent's model just changes, to any model of any CLI, with no question. Its next turn runs on it.
- A click on a file attached to a message opens it. Only its x, or Backspace, takes it out.

Chats and groups

- A chat's title is inside its card, and every chat on screen has its row lit in the sidebar.
- A chat dragged to the outer quarter of a group splits it on that side; in the middle it takes its place.
- Search marks what it found, in the sidebar and in every list, and shows the line of a chat that says it.
  It ignores case and accents in every script.
- A selection goes on from one message or reply into the next, and Copy and Quote take all of it.

Machines and CLIs

- A machine signed in to another Claude account says so: its page names who Claude Code is signed in as there, and
  a chat placed there says it in the model list and beside its limits, unless it is an account of this Mac's.
- A chat on another machine picks among that machine's Claude accounts, where it has several, as one here does.
  The one picked last is kept for each machine, and its limits are its own.
- A stopped machine fades its own chats and nothing else, and New Chat goes to one that can be reached.
- A machine's page says which CLIs are missing there, with a link to how to install each, or signed out, with Sign In.
- The CLIs panel updates Antigravity and Grok too, says when a newer one is out, and starts a machine that
  sleeps. It installs none: it says where one is missing.

Lists and dialogs

- A list stands right on the button that opened it, whatever card is over the message box.
- An API key and a sign-in code are asked for in Final's own dialog.
- The limits' panel shows every account from the start and says which are still being read.

The command

- `final` alone prints its help and opens no window: use the Dock, or `final <folder>`. On Linux the terminal
  client is `final tui`.
- The help is one screen of commands in groups, each with its own page (`final help <command>`), and a wrong
  word is answered with the nearest right one.

## 0.1.3 (2026-12-28)

- Every list, panel and set of choices is one Tab stop, and the arrows move in it: Tab goes from its
  button into a list, through it and out, which closes it. In the model list the arrows pick the reasoning
  level once Tab is on it. A press outside a list closes it as it goes down and does what it does there.
- The chat list's arrangement is a menu: letters find a row, a press can be held and let go on one, a
  pick closes it, and Space turns one on and leaves it open.
- A list without a search field goes to a row by the letters it starts with, and Page Up and Page Down
  go ten rows in every list. VoiceOver says how many rows a search found.
- A chat's title strip, the composer's row of buttons and a message's or a reply's actions are one Tab stop
  each, with Left and Right among their buttons.
- A list opened from its button by a key gives the keyboard back to that button as it closes.
- A sound is moved by the keyboard too: Tab to its scrubber, then the arrows, Page keys, Home and End.
- In a picture open large Tab goes to its bar, one stop, where Left and Right go from button to button;
  everywhere else they step through the pictures, as before.
- A list's search finds letters under their accents: "resume" finds "résumé". A press on a scrollbar's
  track pages, and the pointer is the I-beam over a command's output and a field not yet clicked.
- A table open large has a lit row, by a press or the arrows, that stays its row as the table is sorted.
- What is written is kept a fifth of a second after the last key, and a message its machine has not
  answered for is the chat's draft again however the window ended.
- Retry after a failed turn runs that turn before the messages that waited behind it, which say "Not sent"
  while nothing runs.
- A press made as the pointer arrives is never lost: about one in ten on a line of the transcript was.
- Stepping through what a reply shows passes over a page and a local server, which run only on their own
  press, and the arrows step on from a PDF or a video clicked in. A press on a large table's edge no longer
  closes it. Tab in the viewer goes between what is shown and its bar, never to the window under it, with a
  ring on the button that has the keyboard.
- A sound pauses as anything else plays or opens large, and on Escape once nothing nearer is open; each
  sound keeps its own place.
- A long reply answers a right click wherever it shows, a chat's row has its own menu whatever it is, and
  the search field has Cut, Copy, Paste and Select All.
- A list opened by a click gives the keyboard back to the message box as it closes, wherever the click fell.
- The model list keeps two lines of tiles in a short window, brings the row lit clear of the list's fades,
  and Escape clears what is typed before it closes. A default says the model it stands for, and a key the
  maker refused says so there.
- A limit's banner is never a sentence cut short, and Try Now tells the model that you asked.
- A machine that says nothing is said not to answer after forty seconds, and a link that ends in silence
  says so, with its message "Not sent".
- Open to the Side works beside a new chat, and a reply's Fork says "From Here" as soon as the next message goes.
- The settings check the Claude account picked, and change it, with a chat of another CLI in view too.
- `final tui` keeps what is typed as it is typed, a new chat's too, so a terminal closed on it loses nothing.
- `final read` says which machine keeps a chat that is not this one's.
- A queued message that says "Not sent" has Edit, which puts it back in the message box, and Remove, in its
  row and in its own right click.
- A new chat's first message is no draft again at the next launch once it was sent.
- With the @ or / list open the window rests, the keyboard in the message box.
- A click in another app no longer closes the list or the panel open in Final.
- What a click opened large gives the keyboard back to the message box as it closes, with no ring on the
  picture. An agent's menu says Copy Agent ID.

## 0.1.2 (2026-12-28)

- Final compacts every chat's context itself, on every CLI, once a turn ends past 400K tokens or three
  quarters of a smaller window: the model writes a hand-over, a new session begins with it and the last
  messages word for word, and the chat goes on where it was. A context its CLI refuses as full goes on by
  itself the same way. One quiet line in the transcript says so and opens to what was kept.
- Compact Now, in the meter's panel, the Chat menu and /compact, does it when asked. An agent moved to
  another CLI or folder hands over the same way.
- A hand-over that meets a limit, an overload or a sign-in leaves the chat in the session it had.

## 0.1.1 (2026-12-28)

- Claude Code signs in inside Final, with no Terminal window: the settings say to finish in the browser,
  open it again, copy its link, take the code it may show in a native sheet, and say why in Claude Code's
  words when it fails. Another CLI, or another machine, still signs in in Terminal.
- One address is one Claude account: signing in twice as the same one keeps the first and says so, and a
  second sign-in there already is shows on its row, to remove.
- The line about a CLI's limit opens what is left of each CLI near one, over it, with what can be done.
- The sidebar's foot says the most pressing thing first: a disk nearly full, a limit reached, a new version,
  a limit near, merged worktrees.
- What a control opens stands against it, says so to VoiceOver, and closes at a second press. A failed
  key's Replace Key… opens its sheet at once.

## 0.1.0 (2026-12-28)

The first release of Final, a native Mac chat client for CLI coding agents.

- Chats with Claude Code, Codex, Antigravity and Grok, each on the agent its model belongs to, read
  the same way: replies, the shell commands the model ran and their output, its thoughts.
- Freehand: the model gets one shell, its own memory and a meter of context, tokens, cost and time
  after every turn; nothing else is turned on in the agents.
- A server that keeps every chat and goes on with a turn while no window is open, and what ended
  unseen: the done dot outlives a restart and the Mac and the phone agree on it.
- News from the other folders: the project list marks what works or ended unseen there, the
  project row shows a dot, the Dock badge counts every folder, and ⌘J opens the next unseen chat.
- Banners: a turn that ends while Final is behind another app shows macOS's banner with how it
  ended; a click opens the chat. None for the chats an agent started, or for an agent still waiting on them.
- Limits: a turn stopped at a usage limit says so plainly with its reset, waits rather than fails,
  and goes on by itself in the same chat when the limit resets, with no window open and across a
  restart, one chat at a time; Try Now, Stop Waiting, or continue now on another model or CLI. What
  is left shows where the maker tells it: Codex on a ChatGPT login, and Claude Code on a
  subscription, Grok and Antigravity read with their own usage commands, which start no turn; it
  says why where it is unknown.
- An agent's context is compacted by its CLI at 400K tokens, or sooner on a model that holds less:
  it goes on in the same chat and searches its earlier turns (`final recall`) for what the summary
  left out. Moved to another CLI or folder, it is told where its earlier turns are.
- A quote from the Changes diff names its file and lines, and takes the lines whole with their marks.
- Final updates itself: a new version is downloaded and proved quietly, a line at the sidebar's foot says
  it is ready, and a press restarts into it, with chats, groups and drafts as they were and turns going on
  in the server meanwhile. Check for Updates… is in the app's menu and the mini settings. A version that
  does not start well is swapped back.
- Final in a terminal: `final tui` opens this machine's chats in the terminal, live beside the
  window and the phone (type in one, watch the others), on the Mac and on Linux, over ssh too.
- In the terminal, the chat list (Ctrl+K: those that need you first, then working, ended unseen and the
  rest, filtered as you type, through what the chats say too), / commands (a new chat in any folder,
  the model, rename, archive), earlier turns as you scroll up, drafts kept per chat and across runs,
  and on Linux plain `final` opens it.
- In the terminal, replies as Markdown with diffs coloured, questions answered with their number and
  Enter, Ctrl+O for commands' output, the commits a turn made, /fork, /attach, /show and /transcript,
  and no colour with NO_COLOR.
- `final help` says that `final chat --id` reaches any chat from any shell: a cron job or a hook
  can wake an agent.
- An agent controls what it starts: `final spawn` alone lists its subagents with what each does
  now, `final send` gives one a message and `final stop` stops one with what it started, each
  shown in both transcripts; a subagent that ends asking is told as a question, and the person's
  Stop reaches what a chat started too.
- An `ssh -i …` line typed in the machine list offers its `~/.ssh/config` block to copy; Final
  still never writes that file.
- A Help menu, whose search finds every command of the menus.
- The sidebar: chats grouped by day or model and sorted by last activity or creation, rename,
  archive with a way back, search through what the chats say.
- The model list says what it knows of the highlighted model in a panel beside it: the CLI and
  maker, context, longest reply, reasoning, images, how it is paid and the maker's list price per
  million tokens, fetched once a day from LiteLLM's public list (a plain request that carries
  nothing) over a table kept in the app, and what picking it does; the phone shows it in a line.
- The composer: queued messages, pasted images and long text as chips, files of the folder with @,
  quoting the transcript, the model list with reasoning levels. No microphone: dictation, which
  understood only English, was taken out of the Mac and the phone, so Final asks for neither the
  microphone nor speech recognition.
- Several chats side by side or one over another: each group shows one chat under one title strip
  with its name and status, and a chat is dragged to split, to take a place, to change places or out
  into a window of its own.
- What is uncommitted where a chat works, as its lines added and removed beside the branch.
- A started chat's branch switches from the composer, in its folder or its worktree, or to a new one;
  git's refusal is said in its words, and it waits while a chat works there.
- Other machines: folders on SSH hosts, Tailscale devices, OrbStack machines and Boat sandboxes,
  each with its own Final server, which Final puts there.
- Failures said inline with what to do: sign in, retry, open Terminal.
- Final's own look: paper and ink on a pixel grid, dithering where a value lies between two inks,
  a one-time first launch, and the Flag F mark as the app icon.
- Focus as a browser's: the ring only where the keyboard brought focus, an edit that ends whatever
  takes the keyboard away, and a window behind another app that greys its selection and takes no keys.
  Arrows inside lists, Home and End to their ends, no list off the window, buttons shown
  only under the pointer shown for the keyboard too, Shift-click to extend a selection, the I-beam
  and the hand where a browser shows them, and a finished reply read out to VoiceOver.
- Final.app for Apple silicon, built by `./marrow release` into a zip and a DMG.