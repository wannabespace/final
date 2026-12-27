# F: the app on the toolkit

Direction F of docs/toolkit/PLAN.md, designed against the merged tree (branch toolkit at d8c13d3,
A, B, C and D in). Everything below marked "proved" was applied to a scratch copy of that tree,
checked, tested whole and driven as a real window. The patches were then applied again to the
tree after D's second merge (bc6668c): they apply with no reject, the golden passes there before
them, and with F0, F1 and F2 all 1282 tests pass (the window was not driven again on bc6668c).
The implementer carries it out from this file
and the files beside it:

| file | what it is |
|---|---|
| f_panels_tests.blood.txt | the characterization test, copied to the root as panels_tests.blood (F0) |
| f_panels_tests.golden | its table, copied to the root as panels_tests.golden (F0) |
| f1.patch | step F1 whole, against d8c13d3 plus F0 (patch -p1) |
| f2.patch | step F2 whole, against F1 (patch -p1) |
| f_drive.sh, f_steps.txt | drives a hidden test window through a tour and keeps what it logged |
| f_compare.sh | compares two such runs |

Unchanged by every step: server/, term/, lib/, pkg/ (but one line of pkg/prim in F0), kit/, ios/,
android/, the server's lines, the chats on disk, what a model sees. model_tests.blood,
kit/kit_tests.blood and kit/base_tests.blood are D's and no patch here touches them.

## 0. The verdict on each step

| step | verdict | why |
|---|---|---|
| F0 baseline and one fix in prim | new | the proof needs a "before"; the merge of C broke the Phones sheet's focus |
| F1 panels on route.History | kept, shrunk | one value says which panel is open; twelve booleans and a 30-line ladder go |
| F2 prim.Root in the window loop | kept, as F2a (fields) and F2b (one frame call) | five owners and three loop passes become one call |
| F2c prim.root in draw | dropped | would change what an outside press and Escape do (B5); nothing gained tonight |
| F3 mailboxes as a queue, run split | dropped | pure code motion in the riskiest function; changes "the last wins" to "all run" |
| F4 timers on flow.Resource | dropped | Resource.due matches none of the five timers exactly; hour and day timers cannot be proved overnight; Resource.ask zeroes `came`, which "fetched today" reads |
| F5 kit components swapped in | dropped | first to cut by PLAN 5.F; needs eyes on pixels, and no screenshots are allowed |
| F6 visual pass | dropped | the same |

F1 and F2 together remove 12 fields and a ladder, 7 fields and about 70 lines of the window loop,
and add one file (panels.blood, 80 lines). That is the whole of F tonight. Each of F0, F1, F2a+F2b
is one commit that passes the gate alone and reverts alone (`git revert`), in that order only.

## 1. How sameness is proved

Two instruments, both run on today's code first and stable from run to run.

### 1.1 The table: panels_tests.blood

A test in the app's namespace. It holds one sample of every `Msg` variant (a test fails when a
variant has none: `msg_name` is an exhaustive match, so a new variant does not compile until it is
named), builds 26 states by sending messages (nothing open, each list, each level of each list,
with the pasted block's card, opened from the gear, on an agent), sends every sample to every
state, and writes for each state the distinct outcomes with the messages that give them. An
outcome is one line: which overlays are open, their attributes (`naming`, `branching`, `for_bot`,
`machines.open`, `model_all`, `settings.sure`, `at_gear`, `peek`), every layer of `App.layers()`
with its close message, root and home, what Escape is bound to, whether the catcher is drawn, the
focus asked for and the list's highlight. 1631 lines, 124,727 bytes, compared byte for byte with
panels_tests.golden; on a difference it writes panels_tests.actual beside it and fails.

Run: `blood test panels_tests.blood` (4 s). Three runs on the unchanged tree gave the same bytes.
The golden made on the tree before the merge passes unchanged on d8c13d3, and passes unchanged
after F1 and after F2 (the test's own reads of the flags are in the patches: `a.picking` becomes
`a.picking()`, `a.focus.ask` becomes `a.root.focus.ask`; the golden file is never edited).

What the table already says about today's code, which shaped F1: no outcome has two of the twelve
panels open (only `peek` stands with one), so one exclusive value is faithful; and attributes do
go stale (section 6), so the value carries no payload and the attributes stay fields.

### 1.2 The window: f_drive.sh and f_compare.sh

    sh docs/toolkit/f_drive.sh <built final> <out folder> [docs/toolkit/f_steps.txt]
    sh docs/toolkit/f_compare.sh <out before> <out after>

f_drive.sh makes a scratch HOME and a scratch git project under the out folder, copies the binary
there, starts it with FINAL_DEBUG=1 FINAL_HIDE=1 FINAL_FRAMES=1 FINAL_THEME=dark
FINAL_MOTION=still FINAL_OPEN=none FINAL_COPY=none FINAL_TERMINAL=none FINAL_TRASH= FINAL_AHEAD=off
FINAL_CHAT= and a bare PATH (no agent CLI, no network use, nothing of the real ~/.final), then
writes the tour's inject lines one at a time, each only after the window consumed the one before,
with frames kept coming. The tour (f_steps.txt, 150 lines) opens and leaves every panel and level
by keys and Escape, walks the Tab order, clicks in each region, walks a transcript, opens a list
under the pointer, an agent's sheet, splits groups, dumps two context menus, sends the window
behind and back, and walks the gallery. It keeps `focus`, `frame-faults`, `opened`, `copied`,
`menu`, `notified` and `menubar` in `<out>/got`, then stops the window and server it started
(by the path of its own copy of the binary). A run takes about 2 min 45 s.

f_compare.sh exits 0 when the focus files are equal line for line (every move of the keyboard,
how it came, every ring and its box), the menus and what would have been opened and copied are
equal, and "after" has no frame fault that "before" lacks. Two things are left out because they
are timing and not behaviour: lines `came=asked gone=true` (an asked focus given up after thirty
frames), and what follows the tour's last mark, `end` (closing the gallery asks for the draft,
which lands or not by timing: see section 6, bug 8).

Proved: on d8c13d3 plus F0, two runs of the base are "same"; base against F1+F2 is "same", twice
(110 compared focus lines, 0 frame faults in every run). Before the merge, three runs of the old
base and one of F1 alone were "same" too.

### 1.3 The gate for each step

    blood test panels_tests.blood          # the table, unchanged golden
    blood check && blood test && blood lint && blood build && sh pkg/check.sh
    sh docs/toolkit/f_drive.sh ./final /tmp/f-after && sh docs/toolkit/f_compare.sh /tmp/f-before /tmp/f-after

"before" is made once, in F0, from the F0 build, and kept for all steps. If a compare fails, run
the after build once more before judging: one difference that does not repeat is timing; the
same difference twice is the step's.

What neither instrument sees: pixels (no screenshots), the pointer's shape beyond the `cursor=`
lines, real agent turns (no CLI on the PATH), other machines. F touches none of those paths
except the caret's blink and a press's selection clearing (F2b), which the app's own tests
(copying_tests, keys_tests, view_tests, model_tests) cover; all 1278 tests pass after F2.

## 2. F0: the baseline, and one fix

1. `cp docs/toolkit/f_panels_tests.blood.txt panels_tests.blood` and
   `cp docs/toolkit/f_panels_tests.golden panels_tests.golden`. `blood test panels_tests.blood`
   must pass at once. If it fails on the merged tree as it stands then (D's later merge),
   read panels_tests.actual against the golden: a difference there is a behaviour change someone
   else merged; settle it before F1, and only then replace the golden with the actual.
2. pkg/prim/focus.blood, in `Focus.sync`, one condition added (a regression from C's merge):

       -    if opened && !f.ask.is_none() && !top.root.is_none() && !within(scene, f.ask, top.root) { f.ask = ui.Id.none() }
       +    if opened && !f.ask.is_none() && !top.root.is_none() && scene.rect_of(f.ask) is .Some(_) && !within(scene, f.ask, top.root) { f.ask = ui.Id.none() }

   Evidence: `within` is false when the asked node has no rectangle yet, which is the frame a
   panel opens in. `Msg.Phones` opens the sheet and asks for its Add button in one message; the
   ask was dropped, and the Phones layer has no home, so the keyboard went to the draft and Tab
   walked the composer under the sheet. Focus file before the merge: `at=sidebar@18,772,120x24
   came=asked`; on d8c13d3: `at=draft came=pointer`; with the line above: as before the merge.
   The same drop made the model list's and the settings' focus arrive as `came=keys` (the layer's
   home) instead of `came=asked`; with the fix they are as before the merge too. All of prim's
   and the app's tests pass with it (1278). Add to pkg/prim/focus_tests.blood a case: a scope
   opens in the frame its ask has no rect; the ask is kept.
3. `blood build`, then `sh docs/toolkit/f_drive.sh ./final /tmp/f-before` twice into two folders
   and compare them: they must be "same". Keep one as "before".
4. Commit: the test, its golden, the prim line and its test.

Abandon sign: the two base runs differ in the same place twice. Then the tour, not the app, is
at fault on that machine: cut the tour's part named by the mark printed, and go on.

## 3. F1: the panels are one value

`patch -p1 < docs/toolkit/f1.patch` (36 files; applies to d8c13d3 with no reject). If it no
longer applies after D's merge, redo it from these rules, which is how it was made.

### 3.1 The type (new file panels.blood, whole)

```blood
namespace final

/// A list or a panel that opens over the window. One is open at a time: opening one closes the
/// one before it. `None` is home, nothing open. Its levels (the Line list's naming, the project
/// list's machines, the settings' confirmation) are the panel's own state, as the pasted block's
/// card (`peek`), the @ and / lists and the viewer are not panels: they stand with one.
@derive(Copy, Eq, Show)
pub enum Panel {
    None
    /// The model list (`picking`).
    Models
    /// The Line list: branches and worktrees (`placing`).
    Places
    /// The project list, and the machines inside it (`choosing`).
    Where
    /// The chat list's arrangement (`arranging`).
    Arrange
    /// The merged worktrees' review.
    Tidy
    /// The mini settings.
    Settings
    /// What fills the context (`weighing`).
    Weights
    /// An agent's schedules (`timing`), folders (`foldering`) and what it started (`kidding`).
    Schedules
    Folders
    Kids
    /// The CLIs' versions, and the Phones sheet.
    Agents
    Phones
}

/// Whether panel `p` stays open through `msg`: its own steps keep it, anything else done in the
/// window closes it. A row a panel; a new panel has to say here what keeps it.
pub fn Panel.keeps(p: Panel, msg: Msg) -> bool {
    // Taking a row with Enter sends its own message, which closes the list.
    let listing = msg is Msg.MenuStep { .. } | Msg.MenuTo { .. } | Msg.MenuTake
    match p {
        Panel.None => true,
        Panel.Models => msg is Msg.ToggleModels | Msg.FindModel { .. } | Msg.ModelStep { .. } | Msg.ModelLevel { .. } | Msg.EnterModel | Msg.TakeModel { .. } | Msg.ModelAcross { .. } | Msg.ModelStop { .. } | Msg.ModelsAll,
        Panel.Places => listing || msg is Msg.TogglePlaces | Msg.FindPlace { .. } | Msg.NewTree | Msg.TreeName { .. } | Msg.TreeShuffle | Msg.TakeTree { .. } | Msg.NewBranch | Msg.TakeBranch { .. } | Msg.Branch { .. } | Msg.Switched { .. },
        Panel.Where => listing || msg is Msg.ToggleWhere | Msg.Look { .. } | Msg.MakeFolder { .. } | Msg.Provider { .. } | Msg.LookBack | Msg.LookIn | Msg.CloseMachines | Msg.Forget { .. } | Msg.Stay { .. } | Msg.TypePlace { .. } | Msg.EnterPlace | Msg.AddFolders,
        // The arrangement stays open while it is picked from, so each pick is seen in the list.
        Panel.Arrange => listing || msg is Msg.Arrange | Msg.GroupBy { .. } | Msg.SortBy { .. } | Msg.ToggleShow { .. },
        // The worktrees' review stays open through its own steps.
        Panel.Tidy => listing || msg is Msg.Tidy | Msg.TidyPick { .. } | Msg.TidyRemove | Msg.Focus { .. },
        Panel.Settings => listing || msg is Msg.Settings | Msg.AccountUse { .. } | Msg.AccountRemove { .. } | Msg.KeyUse { .. } | Msg.KeyRemove { .. } | Msg.KeyBack | Msg.KeySure | Msg.Focus { .. },
        Panel.Weights => msg is Msg.ToggleContext,
        // Removing one keeps the list up; anything else closes it.
        Panel.Schedules => listing || msg is Msg.ToggleSchedules | Msg.Unschedule { .. },
        // A change to the folders keeps their list up, to see it.
        Panel.Folders => listing || msg is Msg.ToggleWhere | Msg.BotFolder { .. } | Msg.FoldersBack | Msg.Project { .. },
        Panel.Kids => listing || msg is Msg.ToggleKids | Msg.StopKid { .. },
        // The agents' panel stays up through its own steps, and opens from the model list's foot.
        Panel.Agents => listing || msg is Msg.Agents | Msg.AgentUpdate { .. } | Msg.AgentsAll | Msg.AgentsAsk { .. } | Msg.Copy { .. } | Msg.TakeModel { .. } | Msg.EnterModel | Msg.Focus { .. },
        // The Phones sheet stays up through its own steps; a run going on keeps it as it is.
        Panel.Phones => listing || msg is Msg.Phones | Msg.PhonePick { .. } | Msg.PhoneRemove { .. } | Msg.PhoneSure | Msg.PhoneBack | Msg.PhonePair | Msg.PhoneCode | Msg.PhoneGrant | Msg.PhoneDeny | Msg.Copy { .. } | Msg.Focus { .. },
    }
}

/// Whether `p` is the panel open.
pub fn App.shows(a: App, p: Panel) -> bool { a.panels.now() == p }

/// Opens `p` in place of whatever is open (`on`), or closes it if it is the one open.
pub fn App.set_panel(mut a: App, p: Panel, on: bool) {
    if on {
        let _ = a.panels.reset()
        let _ = a.panels.push(p)
    } else if a.panels.now() == p {
        let _ = a.panels.reset()
    }
}

pub fn App.picking(a: App) -> bool { a.shows(Panel.Models) }
pub fn App.placing(a: App) -> bool { a.shows(Panel.Places) }
pub fn App.choosing(a: App) -> bool { a.shows(Panel.Where) }
pub fn App.arranging(a: App) -> bool { a.shows(Panel.Arrange) }
pub fn App.weighing(a: App) -> bool { a.shows(Panel.Weights) }
pub fn App.timing(a: App) -> bool { a.shows(Panel.Schedules) }
pub fn App.foldering(a: App) -> bool { a.shows(Panel.Folders) }
pub fn App.kidding(a: App) -> bool { a.shows(Panel.Kids) }
pub fn App.tidy_open(a: App) -> bool { a.shows(Panel.Tidy) }
pub fn App.settings_open(a: App) -> bool { a.shows(Panel.Settings) }
pub fn App.agents_open(a: App) -> bool { a.shows(Panel.Agents) }
pub fn App.phones_open(a: App) -> bool { a.shows(Panel.Phones) }
```

`route.History<Panel>` is used for exactly what it is good at here: a home (`Panel.None`), at most
one entry over it, `now()`, `can_back()`, `reset()`, `push()`. Depth is never more than one.
What was considered and refused: a panel's levels as further entries (`back_to`). The levels are
left by their own messages (`LookBack`, `FoldersBack`, `NewTree`, `NewBranch`, `KeyBack`,
`PhoneBack`, `ModelsAll`), each with side effects (a job stopped, a field cleared, a list
reread), and the table shows their attributes outliving their panel; moving them into the
history would be a rewrite of six handlers with no instrument that proves it. They stay fields.
`peek`, the @ and / lists and the viewer are not panels and stay as they are.

### 3.2 app.blood

Remove from `App`: `picking, placing, choosing, arranging, weighing, timing, foldering, kidding`
(eight `bool` fields). Add: `panels: route.History<Panel> = route.History.new(Panel.None),`.
Remove `open: bool` from the structs `Tidy`, `Settings`, `Upkeep` (the agents' panel) and
`Phones`. `Machines.open` stays: it is a level of the project list, not a panel.

### 3.3 The mechanical rewrite (root *.blood and view/*.blood, tests too)

With X any receiver (`a`, `s`, `app`):

| today | becomes |
|---|---|
| `X.picking = e` (and the seven others) | `X.set_panel(Panel.Models, e)` (Places, Where, Arrange, Weights, Schedules, Folders, Kids) |
| `X.tidy.open = e`, `X.settings.open = e`, `X.agents.open = e`, `X.phones.open = e` | `X.set_panel(Panel.Tidy, e)` and so on |
| `X.picking` read (and the seven others) | `X.picking()` |
| `X.tidy.open` read, and the three others | `X.tidy_open()`, `X.settings_open()`, `X.agents_open()`, `X.phones_open()` |

114 assignments and 274 reads. `e` is whatever stood right of `=`; `X.picking = !X.picking`
becomes `X.set_panel(Panel.Models, !X.picking())`. Hand edits the rewrite cannot make:

- versions.blood: `Upkeep { open: a.agents.open, … }` loses the field; in `fake_agents`,
  `Upkeep { open: true, … }` loses it and is followed by `a.set_panel(Panel.Agents, true)`.
- main.blood (the worktrees' scan taken) and tidy.blood (dismiss): a whole `a.tidy = Tidy { … }`
  used to close the review by resetting the struct; each is followed by
  `a.set_panel(Panel.Tidy, false)`.

### 3.4 update.blood: the ladder

The block that closed every overlay a message does not keep (one line per flag, after the
`sel.clear` line and before `let opens`) becomes:

```blood
    if a.phones_open() && !Panel.Phones.keeps(msg) { a.toggle_phones() }
    if !a.panels.now().keeps(msg) { let _ = a.panels.reset() }
    if !a.placing() {
        a.naming = false
        a.branching = false
    }
    if !a.choosing() && !(msg is Msg.Project { .. } | Msg.Browse) { a.for_bot = false }
    if !Panel.Settings.keeps(msg) { a.settings.sure = "" }
```

`Panel.keeps` is each old line's condition transcribed, row for row (where the old line read
`!listing &&`, the row reads `listing ||`). The Phones line stays first because closing that
sheet stops its children (`toggle_phones`). The last three lines are today's attribute rules
exactly, stale cases included (section 6 fixes them apart). The group-focus block further down
keeps its seven closes as `set_panel(…, false)` lines.

### 3.5 view/lists.blood

`App.list_open` is `a.panels.can_back()`. `App.layers` is an exhaustive match, so a new panel
does not compile until it says its layer:

```blood
    match a.panels.now() {
        Panel.None => (),
        Panel.Folders => out.push(…),      // each arm is today's `if a.foldering { out.push(…) }` body, unchanged
        Panel.Where => out.push(…),
        …
    }
    if a.peek is .Some(_) { … }            // then peek, the @ and / lists, the viewer, as today
```

### 3.6 Behaviour

The same for everything `update` can reach (the table, byte for byte). One difference outside
`update`: three places open a panel from the window loop or a debug line without closing another
(`take_cleared` reopening the review after a removal, `fake_agents`, the debug `look`). Today
the new panel stands beside whatever is open, two catchers and two layers at once; after F1 it
takes its place. That is the better behaviour and the table cannot reach it.

Proved: check, all tests (1123 on the pre-merge tree, then inside the 1278 with F2), the golden
unchanged, the window "same".

Risk: a read or write the regexes missed. It cannot compile (the fields are gone), so the risk is
only in the hand edits of 3.3. Abandon sign: the golden differs in a state's panel (not only in an
attribute). Back out: `git revert` of the one commit; nothing on disk changed format.

## 4. F2: prim.Root in the window loop

`patch -p1 < docs/toolkit/f2.patch` (28 files, on top of F1). Two parts, one commit; F2a alone
also builds and passes, if F2b has to be abandoned.

### 4.1 F2a: the fields move

`App` loses `scrolls: prim.Scrolls`, `sel: prim.Selection`, `focus: prim.Focus`,
`field_press: prim.FieldPress`, `caret_mark: u64`, `caret_since: i64`, `caret_off: bool` and
gains `root: prim.Root = prim.Root {},`. Renames, over root *.blood and view/*.blood:

| today | becomes |
|---|---|
| `X.focus.<key, sync, to, ask, at, came, open, hand, tries>` | `X.root.focus.<…>` |
| `X.sel` (the field, not `X.selects(`, `X.selected`) | `X.root.sel` |
| `X.scrolls` | `X.root.scrolls` |
| `X.field_press` | `X.root.field_press` |
| `X.caret_mark`, `X.caret_since`, `X.caret_off` | `X.root.caret.mark`, `.since`, `.off` |

Kept as they are, on purpose: `App.pressed_bits` and `App.press_text` (the transcript reads the
bits in six places; `Root.pressed` is not used, `FrameIn.quiet` carries the same fact), `App.give`
(still `a.root.focus.to(id)` plus the one plain `cmds.focus`, which design_tests counts),
`App.blurred`, `focus_kind`, `focus_box`, `a.ring`, the transcripts' own scrolls, `margin_press`,
`let_go`, `link_at` and the app's own cursor code.

### 4.2 F2b: one call a frame (main.blood)

In `sync_views`, three passes go: `prim.sync_scrolls(…)`, `a.sel.find(…)`, and
`a.focus.sync(…)`. Where `focus.sync` stood (after `composing`, `in_sheet`, `in_rename` and
`in_search` are computed, since `a.layers()` reads `a.composing`):

```blood
        let was = (a.root.focus.key, a.ring)
        let quiet: Vec<ui.Id> = if focus_kind(lw.session.scene, a, focused) == prim.Kind.Quiet { [focused] } else { [] }
        let out = a.root.frame(mut lw.session.scene, prim.FrameIn { now, key: a.active, press, held, still: a.still || lit, own, quiet }, a.layers(), draft_id(a))
        if out.again { changed = true }
        a.let_go()
        left = out.left
        let turn = out.turn
```

`own` is the list of scroll views the app reads itself (the transcripts, the sections), as it was
passed to `sync_scrolls`. `sync_views` gains three parameters, `press: Option<(u64, bool)>`,
`held: bool`, `lit: bool`. In `run`, the read of AppKit's press moves from after `sync_views`
to before it, so the frame call sees this turn's press as `clear_elsewhere` did:

```blood
        let down = Menu.down_take()
        if down >= 0 { a.margin = .Some(((down >> 32).to_f64().to_f32(), (down & 4294967295).to_f64().to_f32(), Menu.mouse_held() == 1)) }
        if down >= 0 {
            let kind = Menu.down_kind()
            a.pressed = .Some(((kind & 255).to_u64(), kind >= 256))
        }
        let press = a.pressed
        a.pressed = .None
        if sync_views(mut r, mut a, now, drawn_groups, press, a.holding || Menu.mouse_held() == 1, fl.on) { r.invalidate(Win.Main) }
```

Removed with it: the caret block after `sync_views` (`caret_mark`, `caret_away`: `Root.frame`'s
`Blink` does it, held lit by `still`), the later `clear_elsewhere` and `press_field` calls, the
functions `press_field` and `caret_mark` in main.blood, and `clear_elsewhere` and `press_clears`
in copying.blood. view/window.blood reads `a.root.caret.off` where it read `a.caret_off`.
`FrameOut.cursor`, `FrameOut.due`, `Root.toast`, the tooltip and `prim.root`/`prim.over` are not
used: the window loop already wakes itself for the caret (`CARET_BLINK`) as before, and never
sleeps past it, so `due` needs no honouring here; if the implementer finds the caret stops
blinking in a real window (not visible to the tour: FINAL_MOTION=still holds it lit), cap the
loop's wait with `out.wait_ms(...)`, which means returning `out` from `sync_views`.

`focus_kind` stays the app's judge of Quiet (a seam, a crossing, the text a press selected in),
passed as `quiet`, so the ring is today's whatever marks the kit leaves; `cross_view` needs no
`prim.quiet` call for that reason.

### 4.3 The one change of behaviour, accepted

A press on the sidebar's search field while it does not have the keyboard now clears a selection
in the transcript. Today `press_clears` asked `scene.field_route(on)`, which is none for a field
without focus, so only a press on a field already focused cleared; AGENTS.md says "a press … on
the draft or on a field clears it", and a Mac app does that. copying_tests.blood line 17 changes
with it (in the patch):

    else if region_at(scene, a, r) == Region.Sidebar { assert !reads && prim.press_clears(scene, scene.hovered()) == (id == search_id()) }

Proved: check; all 1278 tests; the golden unchanged; the window "same" against the base, twice.

Risks: (1) the caret's blink and the field press are per-frame behaviours the tour holds still;
after F2 run the window once by hand (`blood run` with a scratch HOME, section 1.2's
environment without FINAL_HIDE and FINAL_MOTION): type in the draft, see the caret blink and
stop while typing; double click a word in the search field; drag in it; select text in a reply,
click the draft, the selection goes. (2) D moving probe onto prim.Root may rename what tests
read; the renames in 4.1 are then already theirs for model_tests. Abandon sign: any focus line
differs twice, or a copying_tests or keys_tests failure that is not line 17. Back out: revert the
commit; if only F2b is at fault, keep F2a (apply the renames alone: every hunk of f2.patch but
those in main.blood's `sync_views` and `run`, copying.blood and copying_tests.blood).

## 5. C's behaviour changes B1 to B6

| | change | decision |
|---|---|---|
| B1 | Quiet comes from marks instead of the app's `focus_kind` | keep today's: `focus_kind` feeds `FrameIn.quiet`; no ring can change |
| B2 | the draft is text by its `types` mark | accept; merged `draw_editor` leaves the mark, and the draft behaves as before (tour: no ring on the draft, press clears) |
| B3 | a press on any field clears the selection, focused or not | accept (4.3): what a Mac user expects and what AGENTS.md says |
| B4 | the pointer's shape from `FrameOut.cursor` | keep today's: the app's own code (`reads_at`, `link_at`) knows inline links and paths; `FrameOut.cursor` is ignored |
| B5 | `prim.root`: an outside press closes only the top layer, Escape bound by the root | keep today's: an outside press closes the list whole (`Msg.CloseModels` from the app's catcher), Escape goes through the shortcuts table and `prim.dismiss`; `prim.root` is not drawn (F2c dropped). A Mac popover closes whole on an outside click. If it is ever adopted, the @ and / layer must be `pass: true`, or a click in the transcript while typing "@" is swallowed |
| B6 | a layer that opens takes over a focus still asked for under it | accept, with F0's fix: only when the asked node is drawn and outside the layer |

## 6. Real bugs, apart from the refactoring

Each is its own small commit after F1 (they change the golden: regenerate it by copying
panels_tests.actual over it, and read the diff, which must show only the lines named).

1. Phones sheet opened from the keyboard loses the keyboard (C's merge). F0, step 2. Proved.
2. `for_bot` outlives the project list. An agent's Add Folder… opens the project list
   (`for_bot = true`); `LookBack` at its first level closes it but `for_bot` stays until the next
   message, so a `Msg.Browse` or `Msg.Project` arriving next (⌘O, ⇧⌘O) adds the folder to the
   agent instead of placing the chat. Golden: state "agent folders add", after `LookBack`:
   `[for_bot]` with no panel. Fix: in `Msg.LookBack`, where it closes the list, `a.for_bot = false`.
3. `machines.open` outlives the project list: closed by any unrelated message, the next open of
   the list starts inside the machines level with a stale field. Golden: "where machines" then
   e.g. `ToggleModels`: `[machines]` with models open. Fix: in the ladder,
   `if !a.choosing() && a.machines.open { a.close_machines() }` (whatever `Msg.CloseMachines` does).
4. `Msg.TakeTree` closes the Line list on success but leaves `naming` (and `branching`) set until
   the next message; a frame drawn between shows the layer's close as NewTree with no list.
   Fix: clear both where it closes. Same for `TakeBranch`.
5. `AccountRemove`, `KeyRemove` and `ModelsAll` act with their panel closed (a context-menu or
   inject path): `settings.sure` is set with no settings open, so the next Settings opens on a
   confirmation nobody asked for; `model_all` flips for the next open. Fix: each handler returns
   unless its panel is open.
6. `take_cleared` reopens the worktrees' review over whatever is open. Fixed by F1 (3.6).
7. A programmatic resize draws one frame laid out for the new width with content drawn for the
   old one (frame-faults: "laid out 1180.0 wide, drawn for 1100.0", once, on the first `size`
   after a launch whose saved frame differs). Not F's; the fix is to draw again when the width
   at layout differs from the width `draw` used, as the live-resize path does.
8. Closing the gallery (debug only) asks the draft for the keyboard; about one run in three the
   ask is given up after thirty frames and the keyboard is nowhere, so Tab starts from the
   sidebar. Found and fixed: `ui` gives a covered control no keyboard, and the ask began while
   the gallery covered the draft, so its thirty frames ran out under it. No layer does this: each
   has a home of its own. The tour still stops comparing at `mark end`.
9. `where_at_chip` is set and read but the sidebar has no project row any more; it is always the
   chip. Remove it in a cleanup, not tonight.

## 7. Order, and what each commit must show

1. F0: golden passes; two base runs "same".
2. F1: gate of 1.3; golden unchanged; window "same".
3. F2: gate of 1.3; golden unchanged; window "same"; the hand check of 4.3's risks.
4. Bugs 2 to 5, one commit each, golden diff read.
5. AGENTS.md: in "Focus and keys", `prim.Focus` is held by `App.root` (`prim.Root`, one
   `Root.frame` a frame in `sync_views`); in "Layers", the panels are `App.panels`
   (`route.History<Panel>`, panels.blood: a new panel is a variant, its row in `Panel.keeps` and
   its arm in `App.layers`). layers_tests needs no new row: the root already may name `route`
   and `prim` (check: `blood test layers_tests.blood`).

Stop after any step that fails its gate twice; what is committed before it stands by itself.

## 8. What A, B, C and D still owe the app

- C: the one line of F0 in pkg/prim/focus.blood, with its test. Nothing else is required.
  Optional: `cross_view` could call `prim.quiet`, after which `focus_kind`'s seam and crossing
  cases can go.
- B: nothing. (`History.retain` was considered for levels and is not needed.)
- A: nothing, since F4 is dropped. Before any later F4: a Resource keeps no "fetched at" through
  `ask`, so fetched.blood must keep its own time.
- D: once probe sits on prim.Root, its tests read `a.root.focus`; f2.patch leaves model_tests.blood
  to D, so if D merges first, F2a's renames must be applied to whatever D left there (the
  compiler names each).
