# Motion for Final, in the library

Analysis for the implementer. Read REX.md beside this first: **no Rex timing was measured**, so every
number here is Final's own, chosen from Blood's `motion` tokens and the ranges of the animate,
apple-design and emil-design-eng skills. What is taken from Rex is its habits: structure moves and content
does not, one spring family, anything in flight turns round from where it is, and Reduce Motion is
honoured everywhere.

Worktree read: /Users/letstri/Projects/Own/final.worktrees/toolkit-drag (Blood 0.0.24, `ui` 0.0.24).
Docking is read from /Users/letstri/Projects/Own/final.worktrees/toolkit-dock (HEAD eadcb27 plus its
uncommitted work). Build on toolkit-dock once it lands: section 9.

Contents: 1 what Blood gives, measured · 2 what Blood cannot do · 3 tokens · 4 the library pieces ·
5 every element · 6 what stays still · 7 design rules to reword · 8 guards and the frame budget ·
9 the other agents · 10 steps in order · 11 the owner's choices.

---

## 0. What is built, and where it differs

Steps 0, 3 and 5 are built. Steps 1, 2 and 4 wait for toolkit-dock; step 6 is not wanted yet. Where
building showed the plan wrong, the sections below are corrected; in short:

- **No frame budget in `Root`.** The time from one frame to the next includes the wait for an event, so
  `Root` cannot tell a slow frame from a quiet window. What moves layout (step 1) lands itself when its
  own two reads, a frame apart while it is moving, are too far apart. No `turn_ns`, `Root.slow` or
  `MOTION_BUDGET_NS`.
- **`Root.frame` tells `ui` about Reduce Motion** from `FrameIn.still`, so every app gets it with no call
  of its own. A caret held lit without reducing motion is `FrameIn.lit`.
- **Who opened a surface is known before the root has seen it**: `Root.opened_by_key(id)` is right on its
  first frame, since a press goes down a frame before what it opens. No `keys: bool` in any call. A press
  and its release with no frame between them read as a key: the surface is then there at once.
- **What waited behind a suspense boundary comes at once**, not on a fade: it is what was waited for, and
  the boundary does not draw it. The bars and the failure fade in.
- **A tooltip's warmth is Blood's own `TooltipState` cooldown** (600 ms), not a clock of ours.
- **`FINAL_MOTION=slow` is not there**: it slows `prim.Sprung`, which nothing uses before step 1.
- **A canvas leaves no ghost** in `ui`: a card's dithered shadow and rules go on the first frame of its
  fade out, the card and its words fade. Seen in the frames, it reads as the card letting go of the page.
- Under Reduce Motion a `spring_size` box is in place at once, but `ui` keeps asking for frames for the
  spring's time (a progress bar and a segment that changes width, under a quarter of a second).

## 1. What Blood gives (measured in the prototype)

The prototype is /private/tmp/claude-501/s/585932712172/scratchpad/rex-motion/proto (`blood test
--show-output` there; 9 tests, all pass). Clock: `Input.Tick { now_ns }` every 16 ms, `scene.prefer(.Full)`,
headless window, native engine at -O0. Values are read with `Scene.rect_of` (the **presented** rect) and
`scene.slab.shown.alpha` (what `probe.alpha` reads).

| # | Question | Result (measured) |
|---|---|---|
| A | A removed node with `fade_exit: true, transition: .Curve(motion.SWIFT.exit)` (0.15 s) | A ghost stays and fades in place: alpha 1.0, 0.854, 0.613, 0.403, 0.252, 0.152, 0.090, 0.052 at 0, 16 … 112 ms; under 0.01 at 160 ms. The sibling under it with `animate: true` closes the room at the same time by FLIP: y 28.0, 27.25, 25.45, 23.11, 20.55, 17.98 … 3.08 at 240 ms (ui's default layout spring; about 0.4 s). |
| H | Does the ghost take a press, and where does a sliding sibling take one | The ghost takes none from its first frame (`pick` at its place: none). The sibling is picked at its **target** place from the first frame, not where it is drawn. So input never waits for motion. |
| I | A box entering with `fade_enter: true, enter_dy: 4.0` | Frame 0 is a Rebuild at alpha 0; then Paint frames only. With `.Curve(motion.SWIFT.enter)` (0.2 s): alpha 0.09, 0.27, 0.44, 0.60, 0.72, 0.80, 0.87, 0.91 at 16 … 128 ms; y 104.0 → 103.6, 102.9, 102.2, 101.6, 101.1 … 100.04 at 208 ms. With no `.Curve` the alpha is the same and the rise is slower (100.65 at 208 ms). |
| I | Removed mid-life, then brought back mid-exit | Exit from 0.989: 0.899, 0.726, 0.549. Brought back at once: 0.399, 0.372, 0.461, 0.577: it goes on from the ghost's alpha, never from 0, and the rise is not played again (y stays 100.0). |
| K | Focus given (`cmds.focus`) to a field inside a box that fades in | Not focused on the box's first frame, focused from the second (16 ms) and on, while alpha is 0.09. The skill's warning is half right: one ask is lost, a second lands. Final's `App.give` already asks again for `FOCUS_TRIES` frames, so a list with a field may fade. |
| D | `v.spring_size()` on a fixed height, `.Curve(motion.SWIFT.enter)`, 0 → 100, turned back at 80 ms | One Rebuild, then **Relayout** frames (no `draw`): 0, 9.1, 26.6, 44.5, 59.7; turned at 71.5: 71.2, 60.0, 46.5, 34.3, 24.5, 17.1, 11.7 … 0.98 at 288 ms. Continuous, no jump. What is under it moves with it each frame. |
| E | `scale` on a style with `animate: true`, 1.0 → 0.9 | Paint frames only; the presented rect shrinks about its centre: w 100, 99.73, 99.09, 98.25, 97.34 … 93.40 at 144 ms. Edges land on fractions of a point: not for a box with a pixel outline or bitmap marks. |
| B | `v.shared("hero")` moved from a 40 × 20 chip to a 200 × 120 panel elsewhere | One Rebuild, then Paint frames; the panel's presented rect grows out of the chip's: w 40, 44, 55, 68, 83, 97, 111, 124, 135 (128 ms) … 185 (256 ms), 196.7 (368 ms); the old node leaves no ghost; alpha stays 1.0. Only the rect was measured, not how the content is drawn inside it mid-flight. |
| J | `v.spring(name, target, motion.SWIFT)` 0 → 120, turned back at 64 ms | 0, 10.9, 31.9, 53.4; turned at 71.6: 69.5, 52.4, 35.4, 22.5, 13.8, 8.2, 4.8, 2.7, 1.6; `wants_frame()` false at rest. Every frame is a Rebuild (documented: it poisons the memo it is read in). |
| F | `scene.prefer(.Reduced)` | Geometry snaps on the first frame (the sibling at y 0, the slot at 100), the exit ghost still fades (0.854, 0.613 …). `.Instant` snaps all. |
| G | Cost of a FLIP over 120 rows (246 nodes) | One Rebuild (4.5 ms), then Paint frames of 0.89 to 1.02 ms each, at -O0. With no motion: one Rebuild, then Idle (4 to 8 µs). |

Three consequences the whole plan stands on:

1. **Opacity and position are paint-only.** A fade, an exit ghost, a FLIP and a shared element cost one
   rebuild and then paint frames, and never run `draw`. They are safe anywhere, the transcript's memos included.
2. **Size is a relayout each frame, a view's own spring a rebuild each frame.** Use `spring_size` for a
   slot; use a sprung number only where the window is cheap to rebuild or the motion is the point (docking).
3. **Hit testing is at the target from the first frame, and ghosts take nothing.** So nothing in this plan
   can make a press wait or land on something leaving.

## 2. What Blood cannot do (0.0.24)

- **No exit but a fade in place.** A leaving node cannot slide, shrink or scale out; only its ghost's
  opacity moves. An exit along the entry's path needs the node kept in the tree by the app for the exit's
  time (the slots of `view/grow.blood` do this), which the plan uses only where it already exists.
- **No entry but a fade with a vertical offset** (`fade_enter`, `enter_dy`). No entry from the side and no
  entry scale without a `v.spring` (a rebuild each frame).
- **Only the outermost new box fades in**; one inside a new parent does not (so a dialog's card cannot rise
  inside its fading scrim without a spring).
- **FLIP springs position, not size.** Size springs exist only for fixed widths and heights
  (`spring_size`), by relayout.
- **A `.Curve` style opts a box into FLIP as well as style transitions**; there is no "colours only".
  A box whose place changes for reasons that must not glide (a scroll done by layout, a pan) cannot carry one.
- **Scale and rotation exist** (`Style.scale`, `anchor_x/y`, `rotation`; the final-ui skill says they do
  not, which is out of date) but put edges and text on fractions of a point. In a pixel style they are
  for pictures only.
- **No blur or filter that animates**, no motion blur, no animated clip shape (a clip is a box).
- **No crossfade of the whole window** (a theme change is one frame).
- **No stagger or delay in the engine**: a delay is the app's (a `flow.Beats` step).
- **A canvas** (dither, the spinner, bitmap marks drawn by canvas) repaints only on a rebuild.
- **No haptics and no sound** in `ui`. Final's own Objective-C could call AppKit's; section 11.
- **No velocity from a pointer handed to a spring** by a `ui` call; `motion.Value` has a `v` field, so the
  library can do it itself where it tracks the pointer (not needed in this plan).

## 3. Tokens (`kit/motion.blood`)

All over Blood's `motion.Spring { duration, bounce }` (seconds; bounce 0 is critically damped, an ease-out
with no overshoot). A spring's `duration` is not when it ends: measured, a 0.2 s spring is 60% there at
64 ms, 91% at 128 ms and 96% at 160 ms. Read the table that way.

| Token | Value | Felt as | For |
|---|---|---|---|
| `TICK` | `motion.Token { enter: Spring { 0.12, 0.0 }, exit: Spring { 0.10, 0.0 } }` | about 100 ms | a control's own parts: a switch's knob, a segment's fill, a tooltip, a seam lighting |
| `SWIFT` | `motion.SWIFT` (enter 0.20, exit 0.15, bounce 0) | about 160 ms in, 110 ms out | surfaces: popover, menu, toast, dialog; the drop shade; tabs in a strip; rows making room |
| `ROOM` | `Spring { 0.22, 0.0 }` (as today) | 180 ms | a slot that makes room in the flow (cards over the composer, archive, notice) |
| `PANE` | `motion.GLIDE` (enter 0.28, exit 0.23, bounce 0) | about 230 ms | structure: groups splitting, closing, evening, taking a drop; the sidebar |
| (`motion.MORPH`) | `Spring { 0.30, 0.16 }`, exit `{ 0.27, 0.08 }` | a slight overshoot | the same, only if the owner picks Natural (section 11); not written in the kit until then |
| `GROW_NS` | 140 ms cubic ease-out (as today) | | the working turn's slots |
| `STEP`, `HOLD`, the step counts | as today | | the pixel beats |
| `RISE` | `SPACE_2` (4 pt) | | how far a surface comes from its control |
| `LAND_DY` | 6 pt (as today, moved here from `view/motion.blood`) | | a message or a toast landing |

Rules of the tokens: no bounce by default; exits are the token's shorter spring; no token is longer than
0.3 s; nothing but `kit/motion.blood` writes a `motion.Spring` or `motion.Token` (guarded, section 8).

Style helpers beside them, each taking the style it extends:

```blood
/// A surface that comes and goes: in from `from` under its place (0 for what only fades, a scrim), out where it is; at once with no `from`.
pub fn comes(from: Option<f32>, still: bool, s: ui.Style = ui.Style {}) -> ui.Style
/// `from` for a layer: `RISE` toward its control when the pointer opened it, none when a key did.
pub fn opens(r: prim.Root, root: ui.Id, above: bool) -> Option<f32>
/// A box that glides to its new place among its siblings when they change.
pub fn glides(tok: motion.Token, s: ui.Style) -> ui.Style
/// The first tooltip after a rest.
pub fn tip_comes(warm: bool, s: ui.Style) -> ui.Style
```

With no `.Curve` a fade runs on `ui`'s own 0.2 s spring both ways (measured: in, 0.60 at 64 ms and
0.91 at 128 ms; out, 0.55 at 48 ms, under 0.25 at 96 ms). With `.Curve(s)` both the fade and the FLIP
take `s`. Nest them: `glides(SWIFT, comes(.Some(LAND_DY), t.still, card))`.

`appear`, `land` and `drawer` stay and move from `view/motion.blood` and `view/composer.blood` into
`kit/motion.blood` (they name nothing of the app).

## 4. The library pieces

### 4.1 `prim.Sprung` (new: `pkg/prim/sprung.blood`, with `sprung_tests.blood`)

A number on a spring, closed form, no `ui`: the value at a time is a pure function, which is what makes
the tests exact. `pkg/prim/package.blood` gains `Dep { name: "motion", source: .Blood }` (the kit already
stands on it; `layers_tests`' row for prim forbids only final, flag and flow).

```blood
pub struct Sprung { to: f32, x0: f32, v0: f32, since: i64, end: i64 }   // ns; at rest once now >= end
pub fn Sprung.rest(x: f32) -> Sprung
pub fn Sprung.aim(mut s, to: f32, now: i64, spring: motion.Spring)   // from its pose at now, with its speed
pub fn Sprung.at(s, now: i64, spring: motion.Spring) -> f32          // exactly `to` once settled
pub fn Sprung.moving(s, now: i64) -> bool
pub fn Sprung.land(mut s)                                            // at its target, at once

pub struct SprungRect { .. }                                         // the same, a rect: four springs
pub struct Glide { until: i64 }                                      // mark(now, spring), on(now): siblings may glide for this long
```

`aim` to the target it already has does nothing (so a redraw never restarts a motion). X, Y, W and H are
four springs, never one on a distance.

### 4.2 `prim.Root` knows the motion preference

`Root.frame` takes `FrameIn.still` and tells the scene (`prefer(.Reduced)` or `.Full`; a scene set to
`.Instant`, a test's, is left alone). The engine then snaps every FLIP, `spring_size` and `enter_dy`
while keeping fades (measured, F), so each component below gets its Reduce Motion form with no code of
its own. `Root.opened_by_key(id)` says how a layer was opened, from its first frame until it is gone.

### 4.3 `prim.Dock` animates its layout (`pkg/prim/dock.blood`, on toolkit-dock)

`Dock.layout(t, at) -> (Vec<Tile>, Vec<Seam>)` is the one place group rects come from, and
`Dock.landing(ts) -> Option<Landing>` the one place the drop shade's rect comes from. Both become sprung:

- `Dock` keeps `rects: Vec<(u64, SprungRect)>` by group id, `shade: SprungRect`, `shade_on: bool`,
  `changed: Vec<(u64, i64)>` (when a group's tabs last changed order or number), and `now: i64`,
  `still: bool`, `spring: motion.Token` set by the after-frame hook from `Root`.
- `layout` computes the target tiles as today, then for each group: known → `aim` its rect at the target;
  new → start it as the strip of the rect it was split from on the side it came from (a split right
  starts at the parent's right edge with zero width and full height; down, the bottom edge; a drop the
  same from the zone's side), then `aim`; gone → forgotten (a closed group leaves at once and its
  neighbours glide into its room: no ghost of a pane). It returns the tiles at `at(now)`, seams placed
  between the presented tiles.
- **A drag of a seam or a crossing, a key step on one and a window resize are not motion**: they set the
  rects with `end()` (1:1, nothing after release, as Rex's dividers). Only `DockMsg`s that change
  structure aim: a split, a close, a drop, Even (the double click), a move of a tab that empties a group.
  `Dock.on` knows which; give it a private `glide: bool` it sets per message.
- `still`, or two reads too far apart while moving → `land()` everything.
- The hook returns `again = true` while any rect moves (through `FrameOut.again`), nothing once all rest.
- `Dock.gliding(group) -> bool`: true for `motion.settling(SWIFT.enter)` after that group's tabs changed
  (opened, closed, reordered, dropped in). The kit gives the tabs their FLIP style only then (4.4).

Content is laid out at the presented size on every frame, as a seam drag already does: the same path, so
nothing new to make fast, and `size_faults` stays true (each frame is drawn for the width it is laid out
at). The transcript keeps its end through it by what a resize already uses (`land_end`).

### 4.4 The kit carries the looks

Each component takes its motion from the helpers of section 3 inside the kit, so a view changes only where
it built a surface by hand (`view/lists.blood`'s `popover`, `view/groups.blood` until docking lands).
A component takes one new parameter at most, and only where the app must say something the kit cannot
know: nothing for a surface (the root says who opened it: section 5.3).

### 4.5 `flow.Beats` stays as it is

The stepped beats are the style's own medium and stay for marks and numbers. Springs are for places and
sizes. One rule decides: **a bitmap or a number changes in steps; a box changes place on a spring.**

---

## 5. Every element

Each row: what it does now, Rex's counterpart (kinds in REX.md), and ours. "Ours" always says trigger →
property, from → to, token; then interruption (I), exit (X), Reduce Motion (RM). Cost is per frame while
it moves; at rest every one of them costs nothing (`wants_frame()` false, measured J). Tests are on a
controlled clock: `probe.open`, `p.scene.prefer(.Full)`, `p.advance(ms)`, then `p.scene.rect_of(id)` or
`probe.alpha(p.scene, id)`; expected values come from `motion.sample` with a tolerance of 0.03 (alpha)
or 0.5 pt, never from a picture. Every test also asserts rest: after `p.settle(600)` the value is the
target and `wants_frame()` is false; and its Reduce Motion twin (`prefer(.Reduced)`): geometry at the
target on the first frame.

### 5.1 Docking: groups, seams, shade, ghost, tabs (on toolkit-dock)

| Element | Now | Rex | Ours | Where, `ui` call | Cost | Test |
|---|---|---|---|---|---|---|
| **Group (pane) on a split** | new layout in one frame | old pane shrinks, new grows into the room, text reflows each frame | Split Right/Down, a drop on a zone → each group's rect x, y, w, h from where it is to its target on `PANE.enter`; the new group starts as a zero-wide (or zero-tall) strip on the side it opens. I: `aim` from the presented pose and velocity. RM: at once. | `prim.Dock.layout` over `SprungRect` (4.3); `kit/dock.blood` unchanged (it places what `layout` returns) | a rebuild and a reflow of the groups each frame for about 230 ms, the same work as dragging a seam; ended at once by a slow frame (section 8) | `dock_tests`: after a split of a 800-wide tile at t0, `layout(now = t0 + 64 ms)` gives the new group's w = `motion.sample(PANE.enter, 0, 0, 400, 0.064).x`; widths of the two always sum to 800 less the seam; at t0 + 600 ms exactly the target and `moving` false |
| **Group on a close** | one frame | the pane shrinks away, the neighbour grows | Close Group, a last tab moved out → the closed group is gone at once (its chat's content is not kept alive to shrink); the neighbours' rects go to their targets on `PANE.exit`, uncovering the paper. I, RM as above. | same | same | `dock_tests`: the neighbour's w at 64 ms is the sample; no tile of the closed id is returned from the first frame |
| **Even out (double click a seam or crossing)** | one frame | dividers move to even | rects to target on `PANE.enter` | same | same | as the split's |
| **Seam or crossing dragged; arrow keys on one; a window resize** | 1:1 | 1:1, nothing after release | **still**: `end()` the rects on these. Never a spring behind the pointer. | `Dock.on` sets `glide` only for structural messages | none | `dock_tests`: a drag of d at t gives the seam at +d in `layout(t)`; a key step too |
| **Seam lighting after a rest** | at once after `SEAM_HOVER` | not known | **still**. Its place is already sprung by the dock; a `.Curve` on it would glide twice. | | | |
| **Drop shade** (`drop_shade`) | appears and jumps between zones | a placeholder holds the gap; it is held until the pane arrives | the pointer enters a zone → opacity 0 → 1 (`comes(.Some(0.0), …)`); the aim changes zone or group → its rect x, y, w, h from where it is to the new zone on `SWIFT.enter`; first shown, it starts at its target (no travel from nowhere). X: on a drop or a cancel its ghost fades (`fade_exit`) while the new group grows through it. I: `aim`. RM: jumps, fades kept. | rect: `Dock.shade` (`SprungRect`), read by `Dock.landing`; look: `kit/tabs.blood` `drop_shade` gains `..fades()`, declared with `blocks_input: false` | a rebuild a frame while it travels (the drag already rebuilds on every pointer move) | `dock_tests`: zone left → right of a 400 × 300 group, `landing(t0 + 64 ms).x` is the sample; `kit/dock_tests`: `probe.alpha` of the shade 0.60 ± 0.03 at 64 ms after it first shows; after the drop, its alpha falls and `probe.hit` at its middle is the group's body, never the shade |
| **Drop bar** (between tabs) | appears and jumps | an insertion mark | the same as the shade along the strip: x on `SWIFT.enter`, `comes(.Some(0.0), …)` | `drop_bar` | as above | x at 64 ms is the sample |
| **Dragged tab's ghost** (`tab_ghost`) | appears at the pointer after `DRAG_AFTER` | a chip with icon and title, lifted | appears → opacity 0 → 1 (`comes(.Some(0.0), …)`); follows the pointer 1:1 with its grab offset, **never sprung**; X: on a drop or Escape its ghost fades where it was let go. RM: fades kept. | `kit/tabs.blood` `tab_ghost` gains `..fades()`, `blocks_input: false` | paint frames | `kit/dock_tests`: its rect is the pointer's plus the offset on the same frame as a move of 37 pt; alpha 0.60 at 64 ms |
| **Tabs in a strip** on open, close, reorder, a tab dropped in | one frame | reorder animates; a detached tab leaves a placeholder | a tab comes, goes or changes place → its neighbours' x from where they are to their targets by FLIP on `SWIFT.enter`; the new tab fades in (`fade_enter`); a closed tab is gone at once. Only while `Dock.gliding(group)` (4.3): outside that window tabs carry no `.Curve`, because the strip scrolls by layout (`tab_strip`'s row is `full - x` wide) and a pan must not glide. I: FLIP retargets. RM: at once. | `kit/tabs.blood` `Tab` gains `glide: bool`; `tab` spreads `..glides(SWIFT)` when set; `kit/dock.blood` passes `r.dock.gliding(id)` | paint frames (measured 0.9 to 1.0 ms for 120 boxes) | `kit/dock_tests`: close the first of three tabs: the second's x at 64 ms lies strictly between its old and new x and is within 0.5 pt of the sample; a `Pan` of 40 pt moves every tab 40 pt in the same frame, at any time |
| **Tab picked, tab hover, close button** | at once | highlight travels (inferred) | **still**: picked a hundred times a day and by keys | | | |
| **Dragged tab's own place** (`away`, 0.4) | at once | lift | **still** | | | |

### 5.2 Sidebar and lists

| Element | Now | Rex | Ours | Where, `ui` call | Cost | Test |
|---|---|---|---|---|---|---|
| **Sidebar shown or hidden** (`Msg.ToggleSidebar`, `a.sidebar_open`) | one frame | folds on a curve of its own, panes resize with it | toggle → its width 0 ↔ its width on `PANE` (enter to open, exit to close); its content is laid out at full width and clipped by the box (no row re-ellipsised mid-way); the dock's `at` follows 1:1 (a resize to the dock, so groups do not spring twice). I: `aim`. RM: at once. Ended by a slow frame. | the app keeps `side: prim.Sprung` aimed in `update`; `view/window.blood` reads `side.at(now, …)`; outer box `clip_children: true`, inner `w: .Fixed` full | a rebuild and reflow of the main pane each frame for about 230 ms, as a window resize | `view/sidebar_tests`: after the toggle at t0 the sidebar's `rect_of`.w at 64 ms is the sample and the dock's x equals it; a second toggle at 80 ms goes back from that width with no jump (the value at 96 ms is below the value at 80 ms and above 0) |
| **Chat rows changing place** (a chat ends, starts, is renamed into another group, comes from another machine) | one frame | rows animate insertion | the server's news changed the rows' order or number → rows y from where they are to their targets by FLIP on `SWIFT.enter`, for one settling time (`prim.Glide`, below). **Not** when the person filters, searches, arranges, folds, scrolls or switches chat: those stay one frame. A new row does not fade (a row scrolled into the window must never fade). RM: at once. | `prim.Glide { since }` with `mark(now)` and `on(now, spring) -> bool` (also what `Dock.gliding` is made of); `kit/row.blood` `Row` gains `glide: bool` → `..glides(SWIFT)`; the app marks it where `App.notice` sees the listed ids change with no input in that turn | paint frames | `view/sidebar_tests`: a chat ending moves a row: its y at 64 ms is between old and new; a wheel of 30 pt and a typed search letter each move rows to their final y in the same frame, even inside the window |
| **Chats section fold**, **Archived fold** | one frame (archive's own row closes on `ROOM`) | sessions collapse and expand | a click on the head → the section's box height 0 ↔ rows × row height on `ROOM`, content clipped at its foot (the existing `drawer`); by the keyboard too (it is rare). RM: at once. | `view/sidebar.blood`, `drawer` + `v.spring_size()` on a fixed height | relayout frames (measured: no `draw`) | height at 64 ms within 0.5 pt of `motion.sample(ROOM, …)`; the rows under it are at its foot on every frame |
| **Row hover, row picked, keyboard highlight, typing in a list, switching chats** | at once | | **still** | | | `still_tests` as today |
| **Foot banner** (limit, disk, worktrees) | comes and goes at once in a slot that never moves | notices | comes → `appear` (fade in); goes → fade out (`comes(.Some(0.0), …)`); the slot stays still | `view/tidy.blood` `foot_banner`'s content box | paint | alpha 0.60 at 64 ms; the list over it has the same rect on every frame |
| **Windowed list** (`virtual_list`) | builds what is in view | | **still**: scrolling is the person's hand | | | |

### 5.3 Surfaces over the window

One rule for all of them, because most can be opened both ways: **a surface opened by the pointer comes
with `comes`; one opened by a key comes and goes at once.** A key is pressed to act, and the next key is
already on its way. The kit asks the root (`opens`, over `Root.opened_by_key`). In both cases the surface takes input from its
first frame: focus lands on the second frame at the latest (measured K, and `App.give` asks again), hit
testing is at the final place (H), and a ghost takes nothing (H).

The fade must be on the **outermost new box** of the layer (the Fill × Fill box that places the panel),
since `ui` fades only that one; the panel inside moves and fades with it. Verify first with
`probe.alpha` of the inner panel.

| Element | Now | Rex | Ours | Where, `ui` call | Cost | Test |
|---|---|---|---|---|---|---|
| **Popover, menu, select** (`panel`, `menu`, `select`; the app's `popover` for the model, place, project, meter, arrange, settings and review lists) | at once | palette: a short fade at most (inferred) | pointer opens it → opacity 0 → 1 on `ui`'s fade and y from `RISE` toward its control → 0 (`comes(±RISE)`: + when it stands above its control, − below). X: a fade out in place. I: reopened mid-exit it goes on from the ghost's alpha (measured I). By keys: at once both ways. RM: fade only. | `kit/panel.blood`: `panel` takes the root and whether it stands `above` its control, and puts `comes(opens(…))` on its root box; `view/lists.blood` `popover` the same on its `key` box, and its comment that a list comes at once is replaced | one rebuild, then paint frames | `kit/base_tests`: a menu opened by `click_on`: alpha 0.60 ± 0.03 at 64 ms and the panel between `RISE` off and its resting y, moving toward it on each frame; its first row is hit at its final place on frame 1, a key typed on frame 1 reaches its field; opened by a key: alpha 1.0 and y at rest on frame 1; closed: `probe.hit` where it was gives what is under it on the next frame |
| **Tooltip** (`tooltip`, `tip_layer`) | at once after the rest delay | hover cards after a rest | the first one after a rest → opacity 0 → 1 (`fade_enter` with `.Curve(TICK.enter)`, so it takes about 100 ms); the next within `TIP_WARM` (600 ms) of one closing → at once; X: at once (the pointer has moved on). RM: fade kept. | `prim.Root.tip_warm`, true when the last tip was still cooling down (`TIP_WARM_MS`); `kit/panel.blood` `tip_layer` over `tip_comes` | paint | first tip: alpha at 48 ms from the sample; a neighbour's tip 100 ms after: alpha 1.0 on its first frame |
| **Dialog, confirmation** (`dialog`, `confirm`) | at once | | always (it is rare, and asked for): the scrim and its card 0 → 1 together (`comes(.Some(0.0), …)` on the scrim box); no travel (a modal is centred, and `ui` cannot move a box inside a new parent). X: fade out. Focus on its safe button from the first frames. RM: the same fade. | `kit/dialog.blood` `dialog`: `comes(.Some(0.0), …)` on `scrim` | paint | alpha 0.60 at 64 ms; Enter on frame 1 answers it; after Escape the scrim takes no press on the next frame |
| **Toast** (`toasts`) | at once, lower right | notices in six places | comes → opacity 0 → 1 and y from `LAND_DY` below → 0; one leaving → the others close the room by FLIP on `SWIFT.enter`; X: fade out. Its 5 s life is unchanged and never waits for the fade. RM: fades, no travel. | `kit/toast.blood`: each toast's row `..comes(LAND_DY, t), ..glides(SWIFT)` | paint | a second toast dismissed: the first's y at 64 ms between old and new; alpha of the new one from the sample |
| **Notice bar, alert bar over the composer, queue cards** | slot on `ROOM` | | **as today** | | | `grow`/composer tests as today |
| **Image viewer** | opens and closes at once | | by default **as today**. Optional last step (section 10, step 6): a click on a picture → the picture grows out of its thumbnail (`v.shared`, measured B) while the paper fades in; closing fades out; by Space or Enter at once. | `kit/viewer.blood`, `v.shared` on the thumbnail and on the viewer's image | paint | rect at 128 ms within 2 pt of the measured path (w 135 of 40 → 200 scaled to the case); to be re-derived in the step's own prototype |
| **Native views in the viewer** (PDF, video, Quick Look, web) | at once | | **still**: they are AppKit's, placed after the frame | | | |
| **Suspense** (`kit/suspense.blood`) | nothing, then a fallback, then the content, each at once | delays before a state is said | the fallback → `appear`; a failure → `appear`; the content that takes its place → at once (it is what was waited for, and the caller's). The delay before the fallback stays. RM: the same fades. | `kit/suspense.blood` | paint | alpha of the bars and of the failure 0.60 at 64 ms; the boundary's box has one rect throughout when the fallback holds the room |

### 5.4 Controls

| Element | Now | Rex | Ours | Where | Cost | Test |
|---|---|---|---|---|---|---|
| **Button** (all kinds), **chip**, **tile**, **bitmap mark** | hover a flat fill at once; press drops the label one cell at once | | **still**. The press answers on pointer-down in the style's own way; a scale would put its outline off the grid (measured E). Send ↔ stop, Copy → check, the model chip's roll: the beats as today. | | | `view_tests`, `model_tests` as today |
| **Switch** (`switch`) | the knob jumps | | toggled → the knob's x from one end to the other by FLIP on `TICK.enter` (about 100 ms); the track's fill at once. By Space too: it is a rare, deliberate act and the knob is the feedback. I: FLIP retargets. RM: at once. | `kit/check.blood`: `glides(TICK, …)` on the knob, which the track still justifies to an end | paint | knob x at 32 ms strictly between its ends and within 0.5 pt of the sample; toggled back at 32 ms it turns round from there |
| **Segmented control** (`segments`; reasoning levels, accounts) | the picked fill jumps | selection highlight travels (inferred) | picked → one fill box under the segments moves x (and its fixed width by `spring_size`) to the picked segment on `TICK.enter`; the labels' inks change at once. RM: at once. | `kit/tile.blood`: a stack: the fill box after a lead spacer, `..glides(TICK)`, then the row of labels | paint; relayout frames only when widths differ | fill x at 32 ms from the sample |
| **Checkbox, radio** | the mark at once | | **still** (one cell of ink; nothing to travel) | | | |
| **Progress** (`progress`) | width jumps with each value | progress pies | value changes → the bar's width from where it is to the new share on `SWIFT.enter` (`spring_size`). I: retargets (measured D). RM: at once. | `kit/form.blood`: bar `w: .Fixed`, `transition: .Curve(SWIFT.enter)`, `v.spring_size()` | relayout frames | width at 64 ms from the sample |
| **Field, search field, title field** | caret blinks; text at once | | **still**: text never lags typing | | | |
| **Badge, kbd badges, section label, separator, rule, empty state** | at once (an empty state's sun rises once, the dawn) | | **still** | | | |
| **Row** (`list_row`, `aside_row`, `toggle_row`) | hover and picked at once; asides shown on hover | | **still** but for `glide` (5.2) | | | |

### 5.5 Status marks

| Element | Now | Ours |
|---|---|---|
| **Spinner**, **working band** | a step every 100 ms while something runs | **as today** (Rex's working dots are its counterpart; ours is already quiet and stepped) |
| **Status settles** (ring → dot, check) | 3 steps, 120 ms | as today |
| **Gauge**, **meter's roll**, **limits' gauges** | stepped | as today |
| **Skeleton** | breathes every 240 ms | as today |
| **Unseen dot, Needs you, held clock** | at once | **still**: they are facts, read at a glance; a bounce like Rex's blocked tab would ring for every chat that asks, all day |

### 5.6 The chat

| Element | Now | Ours |
|---|---|---|
| **Title strip** (title, model, agents and schedules buttons) | a renamed title rolls (a beat); the rest at once | as today |
| **Composer** | lifts on `ROOM` for cards; grows with typing at once; the dock and dawn set pieces | as today |
| **Transcript**: message lands, reply blocks, sentences, the working turn's slots, folded runs | `land`, `appear`, `GROW_NS` slots | **as today**. This is the best motion Final has; nothing in Rex bears on it. |
| **Question card** | pages slide in `SLIDE_STEPS` | as today |
| **Focus ring** | at once, only for the keyboard | **still**: Tab is pressed a hundred times a day |
| **Selection, caret, scroll, jump button** | at once | **still** |
| **Window behind another app** | ring off, selection greys at once | **still** (Rex also dims at once) |
| **Theme change** | one frame | **still** (`ui` cannot crossfade a window) |
| **First launch** | the 1.2 s set piece, once | as today |

## 6. What stays still, and why, in one list

- Hover, press, the keyboard's highlight, Tab's ring: the most frequent things there are.
- Typing, sending, streaming text, filtering, searching: text never lags a key.
- Switching chats and tabs, opening a chat: `still_faults` exists to prove these draw one whole frame.
- Anything a key opened: it comes at once.
- A seam under the pointer, a window being resized, a ghost under the pointer: 1:1, a spring would lag the hand.
- Marks that state a fact (unseen, needs you, held): no bounce, no pulse.
- A closed pane's content, a closed tab, a tooltip leaving: gone at once; only what remains moves.
- Scale on anything with an outline, a bitmap or text: off the pixel grid (measured E).

## 7. Design rules to reword

In `.claude/skills/final-ui/SKILL.md`, section Motion, and the places that repeat them. Old words first,
then the new wording to put in their place.

1. Token table: add the rows `TICK`, `SWIFT`, `PANE` with their uses from section 3, and under it:
   "A bitmap or a number changes in steps (the beats); a box changes place or size on a spring."
2. "**Frequency is the budget.** Anything keyboard-driven or repeated is instant: typing, sending,
   streaming, the lists (model, place, project, @, the meter's), filtering, the keyboard's highlight, the
   jump button, switching chats, the sidebar." →
   "**Frequency is the budget.** What a key does, and what is done a hundred times a day, is instant:
   typing, sending, streaming, filtering, the keyboard's highlight, hover, press, the jump button,
   switching chats and tabs, and any list a key opened. What the pointer opens (a list, a menu) comes on
   `ui`'s fade, rising `RISE` from its control, and takes input from its first frame. Structure (a group
   split, closed or dropped into, the sidebar shown or hidden) moves on `PANE`."
3. "**What goes, goes at once**, but for the working turn's rows. No `fade_exit`: a ghost fading over what
   is under it, or over a click target, reads as lag." →
   "**What goes leaves nothing to wait for.** A surface over the window (a list, a dialog, a toast, the drop
   shade, a dragged tab's ghost) fades out in place through `comes` or `fades`; its ghost takes no press
   from its first frame, and what is under it is live at once. In the flow nothing leaves a ghost: a row or
   a card closes in its slot (`ROOM`, `GROW_NS`), and a closed tab or group is gone at once while the rest
   moves into its room."
4. "What is under a block that opens lands in its new place on the first frame (no `animate` slide in the
   transcript…)" → keep, and add: "FLIP (`glides`) is for siblings that make room outside the transcript:
   tabs in a strip, toasts, rows of the chat list when the server reorders them."
5. "Never on a box with a field that takes the keyboard as it opens: one clear on its first frame loses
   the focus it was given." → "A field in a box that fades in takes the keyboard on its second frame:
   ask with `App.give`, which asks again, never with one bare `cmds.focus`."
6. "A `.Curve` transition opts a box into FLIP moves too: give one only to what never moves as a whole
   within its parent (the slots)." → "A `.Curve` opts a box into FLIP too: give one (through `glides`)
   only to a box that should glide whenever its place changes, and never to one whose place the app
   springs, pans or scrolls by layout."
7. "It has no scale or rotation transform: a press is a drop into the shadow, a change of state is stepped
   dither." → "`ui` has a scale and a rotation (`Style.scale`, `rotation`), which put edges on fractions of
   a point: they are for pictures (the viewer) only. A press is a drop into the shadow, a change of state
   is stepped dither."
8. "The style's own surfaces never glide: fills, shadows and notches come and go at once… never on a
   curve" (The style) → "A surface's fill, shadow and notches are one thing: they come, go and move
   together with their box, never apart from it and never one after another."
9. Micro-interactions, "**Earn it** … Never on typing, streaming…, scrolling, keyboard-driven lists,
   switching chats or hover." → unchanged, with "(a beat; for boxes that move see the tokens)" after
   "Earn it". "**Steps, not curves**" → "**Steps, not curves, for marks and numbers**".
10. The Hover row of the table: unchanged.
11. The scale table's Motion row → "`STEP` 40 ms with the step counts; `TICK` 0.12 s, `SWIFT` 0.20 s,
    `ROOM` 0.22 s, `PANE` 0.28 s, all springs without bounce; `ui`'s fade; `HELLO_STEPS` 30 once | press,
    hover and anything a key does instant; a mark or a number 120 to 160 ms in steps; a control's part
    about 100 ms; a surface about 160 ms in; a slot 180 ms; structure about 230 ms".
12. The do-not list: "animate a list, a keystroke, a chat switch or a send past its first frame; let an exit
    take longer than nothing" → "animate a keystroke, a chat switch, a send or anything a key opened past
    its first frame; put a spring behind the pointer; let an exit hold input or outlast its entry".
13. `kit/motion.blood`'s header comment ("What goes, goes at once, and so do lists, typing, sending,
    streaming and the keyboard's moves") → the wording of 2 and 3.
14. The image viewer's "It opens and closes at once, with no motion" (AGENTS.md) changes only if step 6 is
    taken.
15. AGENTS.md, Tabs and groups: add one sentence: "A split, a close, a drop and an even-out move the groups
    to their places on `PANE` (`prim.Dock`), turned round from where they are by the next; a divider under
    the pointer, a key's step and a resize are 1:1; Reduce Motion and a slow frame end it at once."

## 8. Guards and the frame budget

- **A still window draws nothing.** Every moving thing is either the engine's (which stops asking for
  frames by itself) or a `prim.Sprung` whose owner returns `again` only while `moving`. New in
  `kit/base_tests` beside "under Reduce Motion nothing of the set draws from the clock": "with motion on,
  every state of the gallery rests: after `settle(600)`, `wants_frame()` is false".
- **`still_faults` keeps its meaning.** It fails a region that changes in the `STILL_WATCH` after a chat
  first showed with nothing done. Nothing in this plan starts on a chat showing, a tab picked or a log
  arriving: every trigger is an act of the person's or a structural change. If one ever does, the fault
  file should catch it; do not widen its exemptions. The chat-row glide (5.2) is the one that starts from
  the server; it is in the sidebar region and only after news, which the log's `in` field already names,
  so `still_faults`' "nothing of it heard" clause covers it. Check this with a run before it lands.
- **`size_faults`**: groups and the sidebar are drawn for the width they are laid out at on every frame
  of their motion (4.3), so it stays true.
- **`scroll_faults`**: a followed transcript keeps its end while its group's width moves, by the path a
  resize uses. Add to `view/still_tests`: "a group that grows keeps a followed transcript on its end on
  every frame".
- **The budget** is the mover's own: `Dock` and the sidebar, while moving, read the time each frame; two
  reads more than a few refreshes apart mean the frame between was slow, and they `land()`. So a long
  transcript that cannot reflow at 60 Hz gets one frame of motion and then its place, never a string of
  dropped frames. Test in `dock_tests` with the two times.
- **`design_tests`** additions: no `motion.Spring {`, `motion.Token {`, `motion.SWIFT`, `.Curve(`,
  `fade_exit`, `fade_enter`, `animate:`, `enter_dy`, `v.spring(` or `.shared(` outside `kit/motion.blood`,
  `kit/viewer.blood`, `lib/markdown.blood`'s `fresh`, `kit/inline.blood`'s `flow_fading` and
  `view/grow.blood` (list them by name, as `view_files` does); no `glides` in a file that also declares
  a scroll or a pan for the same box (by hand: the test lists who may call `glides`: `kit/tabs.blood`,
  `kit/toast.blood`, `kit/check.blood`, `kit/tile.blood`, `kit/row.blood`, `kit/panel.blood`'s tooltip).
- **`model_tests`** (the gallery held to the interaction model) runs with motion on (`prefer(.Full)`; no
  app runs with `.Instant`, so once is enough), pressing and typing on the frame right after each open: every assertion must hold
  unchanged. That is the proof that nothing waits for motion.
- **Looking at it move**: `FINAL_FRAMES=shots` and the inject lines as today. Add, with step 1, `FINAL_MOTION=slow`
  (with `FINAL_DEBUG=1`): `prim.Sprung` reads time at a fifth of its rate, so a shot sequence shows each
  step; the engine's own fades are not slowed (`Scene.set_motion_scale` does not reach them yet).
  Each step of section 10 ends with a frame log read: one `B` frame, then `P` frames under 1 ms for the
  paint-only motions; for structure, `turn` under 12 ms on a transcript of ordinary length.

## 9. The other agents

- **toolkit-dock** owns `pkg/prim/dock.blood`, `kit/dock.blood`, `view/groups.blood`,
  `view/window.blood`, `view/gallery.blood`, `model_tests.blood`, `kit/base_tests.blood` and the docs, with
  uncommitted work in all of them. Steps 1 and 2 are written against its `Dock`: wait for it to land, then
  change `Dock.layout`, `Dock.landing`, `Dock.on` and the after-frame hook only, and `drop_shade`,
  `drop_bar`, `tab_ghost`, `tab` in `kit/tabs.blood`. `kit/dock.blood` should need two lines
  (`glide: r.dock.gliding(id)` and nothing else). Do not do steps 1 and 2 in toolkit-drag's
  `groups.blood`: it is being deleted. Its example `pkg/examples/panes` gets the motion for free and is
  the place to try it first.
- **toolkit-fix2** (HEAD 82bc188) holds "Every group keeps its least width and height, however it is made
  or sized" (a24c4e3). That rule is about **targets**: a presented rect in flight is under the least size
  on purpose (a new group starts at zero). Keep `Dock.least` and `Dock.fits` on targets, and make sure no
  check reads `layout`'s presented tiles as if they were the layout (the `window` report to the server,
  `final window list`, and `~/.final/layouts` must read targets: add `Dock.targets(t, at)` for them).
  Its other commits do not touch motion.
- Steps 0, 3, 4 and 5 touch neither: `kit/motion.blood`, `pkg/prim/sprung.blood`, `kit/panel.blood`,
  `kit/dialog.blood`, `kit/toast.blood`, `kit/check.blood`, `kit/tile.blood`, `kit/form.blood`,
  `kit/suspense.blood`, `kit/row.blood`, `view/lists.blood`, `view/sidebar.blood`, `view/tidy.blood`. Step 0
  and 3 can start now, in parallel with them. `view/window.blood` (the sidebar's width, step 4) is shared
  with toolkit-dock: after it lands.
- The phones: `swift ios/gen.swift` and `swift android/gen.swift` read `kit/motion.blood`; run both after
  step 0 and make the generators skip or carry the new tokens. No phone view changes.
- `headless/build.sh` copies neither `kit/` nor `prim`: the servers are untouched.
- Analytics: no new action, so no new event.

## 10. The steps, each leaving the app whole

Finish gate after each: `blood test`, `blood check`, `blood lint`, `blood build`, `sh pkg/check.sh`; a
hidden test window (scratch HOME, `FINAL_DEBUG=1 FINAL_HIDE=1`) with `FINAL_FRAMES=1`, its fault files
empty; the same with `FINAL_MOTION=still`.

| Step | Work | What a person notices |
|---|---|---|
| **0. Foundation** | tokens and `comes`/`opens`/`glides` in `kit/motion.blood` (move `appear`, `land`, `drawer`, `LAND_DY` there); `prim.Sprung`, `SprungRect`, `Glide` with tests; `motion` dep in prim; `scene.prefer` from `still`; `FrameIn.turn_ns`, `Root.slow`; the `design_tests` and `base_tests` guards; the skill's rules reworded (section 7); the generators | nothing, and that is the test: every existing test and fault file as before; Reduce Motion as before |
| **1. Groups move** | `Dock.layout` on `SprungRect`s, `glide` per message, `Dock.targets`, the budget's end | Split Right and Split Down open a pane that grows out of the side; closing one lets the others flow into its room; a double click on a seam evens them out in motion; splitting twice quickly never jumps. This is the change felt most. |
| **2. Dragging says where** | `Dock.shade` sprung, `comes(.Some(0.0), …)` on shade, bar and ghost, `Dock.gliding` and `glides(SWIFT)` on tabs | A dragged chat's shade slides from zone to zone instead of blinking; the ghost and shade melt away on the drop while the pane grows through them; tabs slide apart for a tab and close up after one. With step 1, drag-to-split feels like one continuous gesture. |
| **3. Surfaces come and go** | `panel`, `menu`, `select`, the app's `popover`, `dialog`, `toasts`, `tip_layer`, `suspense`, the foot banner | A list clicked open rises out of its chip and fades away; the same list from its key is there at once; a confirmation dims the window softly; toasts land and make room for each other; the first tooltip fades, the next ones are just there. |
| **4. The sidebar** | `side: prim.Sprung`, the section folds on `drawer`, `Row.glide` with `prim.Glide` | ⌘-toggling the sidebar slides it and the chat with it; folding Chats closes the section instead of cutting it; when a chat finishes, its row moves to its new place instead of the list reshuffling. |
| **5. Controls** | switch knob, segments' fill, progress width | Small things: a switch slides, the reasoning level's highlight travels, a progress bar grows. |
| **6. Viewer (optional)** | prototype `v.shared` on a picture first (how the content is drawn mid-flight was not measured); then `kit/viewer.blood` and rule 14 | A clicked picture grows out of its thumbnail. |

Steps 1 and 2 need toolkit-dock landed. Steps 0, then 3 and 5 can go first if it has not; step 4 after it.

## 11. Choices that are the owner's (the default is taken unless told otherwise)

1. **Snappy or Natural.** Rex offers both and an Off. Default: **Snappy** (`PANE`, no bounce), no
   setting, since Final's settings hold no toggles; Off is the system's Reduce Motion. `PANE_NATURAL` is
   written down so the switch is one line if wanted.
2. **Lists opened by a key come at once; by the pointer they fade and rise.** Default: **yes**. The
   alternative (always animate, as the request's letter says) costs every ⌘-key list 160 ms of looking
   unfinished.
3. **Press stays a one-cell drop, not a scale.** Default: **keep**; a scale blurs the pixel outline.
4. **A closed pane vanishes at once and its neighbours flow in**, rather than shrinking with its content
   alive. Default: **yes** (Blood cannot shrink a leaving node, and a dying chat kept alive for a quarter
   second is state for nothing).
5. **Chat rows glide when the server reorders them.** Default: **yes**, only then.
6. **Panes reflow their text on each frame of a move**, ended by one slow frame. Default: **yes** (it is
   what a seam drag already does). The cheaper form, content laid out once at its final width and clipped,
   shows one re-wrap at the start.
7. **No attention bounce, no sounds, no haptics.** Rex has all three. Default: **none**; a chat client
   whose rows bounce when an agent asks would bounce all day. An alignment tick on the trackpad when a
   seam snaps to even is the one worth a second thought; it would be three lines in `menu.m`.
8. **The viewer's grow from its thumbnail** (step 6). Default: **last, and only if its prototype is clean**.
9. **Measuring Rex itself.** Nothing was. If the owner records a minute of it (or allows the makers'
   videos to be fetched), the tokens' durations can be checked against it; the plan's shape would not change.
