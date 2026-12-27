# D. probe: the test harness

Direction D of docs/toolkit/PLAN.md (sections 1.3.8, 2.6, 5.D). Everything in the code blocks
below was compiled and run with Blood 0.0.24 in a scratch workspace (`pkg/edit`, `pkg/prim` copied
from this tree as they are, `pkg/probe` as written here): **27 of 27 tests pass, `blood check` ok,
`blood lint` says nothing of probe.** The implementer copies the files of section 3 and 4 as they
are; nothing here is a sketch.

## 1. Decisions

### 1.1 Can a helper forward both `draw` and `on`? Yes, in one shape only

PLAN.md 2.6 left this open. Settled by compiling:

- **Works**: a helper that declares the same `from` clauses as `Scene.input_with` and is given a
  closure for `draw` and a *named, non-generic function* for `on` (`probe.given`, section 3.3;
  test 13).
- **Refused**: a closure literal as `on` when the scene is a parameter or a field
  (`view_escapes`); an `on` closure that writes a caller's local, so no closure can record what
  was sent (`block_expand … escape ceiling`); a stored `fn` pointer for `draw` or `on` in a struct
  (a `fn` type cannot say `from {}`, and calling it keeps a borrow).

So a harness that *keeps* the app between calls (which finding, clicking, typing and the model
walk all need) cannot be built on closures. It is built on the trait `ui` already has:

### 1.2 Two tiers

1. **`probe.Page<S, Msg>`** for any `S: ui.App<Msg>`: `probe.open(state, w, h)`, then act
   (`click_on`, `fill`, `tab`, `key`, `wheel`, `advance`) and read (`p.app.state`, `p.app.sent`,
   `p.scene`). It records every message the view sent. This is the Testing Library tier and the
   one the model check runs on. An app that gives `ui.app.run` two functions adds a four-line
   `impl ui.App<Msg> for State` in its test file (README sample, section 8).
2. **Scene-level functions** for tests that keep their own scene, shell and state, as every test
   of this repository does today: `probe.drawn`, `probe.step`, `probe.given`, and the readers
   (`frame`, `texts`, `shows`, `shows_from`, `alpha`, `contrast`, `luminance`, `stops`, `hit`,
   `within`, `node`, `all`, `find`, `describe`, `missing`). They take a `ui.Scene<Msg>` and work
   on a Page's `p.scene` too, so there is one set of readers.

**Differs from PLAN.md 2.6**: `drawn(a, w, h, draw, on)`, `given(…)` and `model_faults(draw, on, …)`
taking closures cannot keep an app; the page tier takes a `ui.App`. `model_faults` is a method of
the page (`Page.walk`, `Page.model_faults`, `Page.assert_model`). `Fault` has four fields
(rule, control, expected, got), not a string.

### 1.3 Finding a control

By `ui.engine.Role` and accessible name, read from the frame's a11y tree, exact match:
`p.get(.Button, "Save")`. The name is the node's label, else its described value (the kit's
buttons carry their name in `v.describe`'s value, so both are looked at; `Node.name` is the one
that is not empty). `get` fails the test with what the frame does have:
`no button named "Save"; the frame has "Add"`. `find` returns an Option for tests that expect
absence. No fuzzy match, no regex, no "by text" for controls: `shows` is for words.

### 1.4 Time

The page has its own clock (`now_ns`, starts at 0). `advance(ms)` feeds `ui.Input.Tick` a frame
every 16 ms; `settle(most_ms)` steps until `scene.wants_frame()` is false. Nothing sleeps:
a 500 ms `Cmds.after` fires between `advance(400)` and `advance(200)` (test 4). Motion is off
(`prefer(.Instant)`) unless the test turns it on.

### 1.5 Overlays and layers

Nothing special is needed and nothing is added: an overlay's nodes are in the a11y tree, so
`get` finds them; `hit(scene, x, y)` says what a press there reaches, so "the catcher has it" is
one assert; `Model.within` holds the model to the stops inside a layer's panel (Tab is walked from
its first stop to its last, since Tab past it leaves it; disabled nodes outside it are not
tried); `Model.home` names the layer's home (test 25, with `prim.catcher`).

### 1.6 Text entry

`write(text)` commits one scalar at a time (`ui.Input.Commit`), as keys do, so a field's `send`
is called per character and non-ASCII works. `fill(name, text)` is click, ⌘A, write. Keys are
`key(.Backspace)`, `chord(key, mods)`. IME preedit is `give(.Preedit{…})`, not wrapped.

### 1.7 Scrolling

`wheel(x, y, dy)` moves the pointer there and turns the wheel; read back with
`p.scene.scroll_of(id)`. `prim.Scrolls` read-back (`prim.sync_scrolls`) stays the test's own
call on `p.scene`: probe does not know an app's scroll store.

### 1.8 The model check and its false alarms

`Page.walk(m)` holds eight rules (`Rule`), each a private function, in this order: OneStop,
TabOrder + TabRing, PressRing, GivesBack, LetGoAway, Blur, Disabled. How each false alarm is
avoided:

- **Fields.** A stop is text when `scene.field_route(focused)` is Some: TabRing then expects *no*
  ring, and GivesBack does not press it (a press on a field keeps the keyboard). The first text
  stop is home when `Model.home` is none; with no field at all GivesBack is not held (test 20).
- **Roving composites.** After a press, `.Right` is pressed. A ring is a fault only when
  `turn.moved` is None: arrows that move the keyboard on (a tablist) may ring where it lands
  (test 21). The Tab walk reads the stop list again before each Tab and expects the successor of
  the focused stop, so a control shown only while the keyboard is on its row does not alarm.
- **Disabled.** Read from the declared marks (`ui.DISABLED`), never guessed from looks. A message
  sent by a press there is a fault only when what the pointer landed on is not itself a stop
  (a live control drawn over it). They are counted in `Walked.disabled` (test 22).
- **Drag surfaces.** A stop whose corner lies in the box of a `Model.drags` id may send from a
  press let go away (test 19).
- **Quiet surfaces** (`prim.Kind.Quiet`) are listed in `Model.quiet`: never ringed, not pressed
  for GivesBack (test 23).
- **Controls that act.** The state is cloned before the walk and, whenever a control changed it
  (`S: Eq`), put back and drawn again before the next control (test 24). Hence
  `S: std.Clone + std.Eq` on `walk` only.
- **A press that closes what held home** (home no longer drawn) has nowhere to give back to.
- **A stuck Tab** is said once, not once a stop (test 17).
- **Press point**: the middle, else near an end when `hit` there reaches the stop and the middle
  does not (a row whose middle holds a nested button).

`Model.only` holds a subset of rules, so an app can keep a test a rule (they run in parallel and
the test's name says what broke); empty is all.

Which rules a *view* can break: OneStop, TabOrder, PressRing, GivesBack, LetGoAway (tests 16 to
19). TabRing, Blur and Disabled cannot be broken by a view while `prim` and `ui` are right: `ui`
itself refuses a press on a disabled node (tried: a disabled button and a disabled rect with
`on_drag` both send nothing). They guard the layers below, and were proved live by mutating a
scratch copy of `pkg/prim/focus.blood` (section 5.3).

### 1.9 prim as it is, and prim.Root

docs/toolkit/C.md did not exist when this was written, so the root is PLAN.md 2.5's. probe meets
`prim` in exactly two private functions of model.blood:

```blood
priv fn turn<S, Msg>(mut f: prim.Focus, mut p: Page<S, Msg>, m: Model, key: bool, home: ui.Id) -> prim.Turn {
    let scopes: Vec<prim.Scope> = if home.is_none() { [] } else { [prim.Scope { home }] }
    f.sync(p.scene, key, kind_here(p, m), scopes)
}
priv fn fresh() -> prim.Focus { prim.Focus {} }
```

With the root they become (compiled against a stand-in `prim.Root` of PLAN's signature, 26 of 27
passing):

```blood
priv fn turn<S, Msg>(mut f: prim.Root, mut p: Page<S, Msg>, _m: Model, key: bool, home: ui.Id) -> prim.Turn {
    let layers: Vec<prim.Layer<Msg>> = []
    f.frame(mut p.scene, prim.FrameIn { now: p.now_ns.to_i64(), key, press: .None, held: false, still: true }, layers, home).turn
}
priv fn fresh() -> prim.Root { prim.Root {} }
```

and `kind_here` goes. The one test that failed is 23: a root that finds the kind by itself
(field or control) rings a quiet surface. **So C's root must take the quiet ids** (a field of
`Root` or of `FrameIn`); probe then passes `m.quiet` there and `Model.quiet` stays. What probe
needs of the root: it is made with defaults, `frame` returns the `prim.Turn` (`moved`, `ask`,
`ring`), it works with no layers and with `home` none, and it is called once after each input.
The switch is W2 work, after C lands; W1 ships on `prim.Focus`.

## 2. The API

package.blood (as the scaffold has it; deps `prim` and `ui`):

```blood
Package {
    name: "probe"
    version: "0.1.0"
    deps: [Dep { name: "prim", source: .Path { path: "../prim" } }, Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }]
}
```

### 2.1 The page (page.blood)

```blood
/// The app's state as the page holds it, and every message its `on` was handed, oldest first.
pub struct Seen<S, Msg> { state: S, sent: Vec<Msg> = [] }

/// A headless window on one app (any `ui.App`): `app.state` is its state (change it, then
/// `redraw`), `app.sent` what its controls sent, `scene` the frame as `ui` holds it, for the
/// readers of this package (`probe.shows(p.scene, …)`) and anything not wrapped here.
pub struct Page<S, Msg> {
    app: Seen<S, Msg>,
    scene: ui.Scene<Msg>,
    shell: ui.Window,
    /// The page's clock, in nanoseconds since it opened: only `advance` and `settle` move it.
    now_ns: u64 = 0,
}

/// How many frames warm a view: the second lays out what the first measured.
pub const WARM: u64 = 2

/// One frame of the page's clock: 16 ms.
pub const FRAME_MS: u64 = 16

/// A page `w` by `h` points on `state`, warmed, in the dark theme, with motion off
/// (`p.scene.prefer(.Full)` turns it on).
pub fn open<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(move state: S, w: f32, h: f32) -> Page<S, Msg>

/// One frame, as the window draws one after every event.
pub fn Page.frame<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>)

/// Draws again from scratch, after the test changed `p.app.state` by hand.
pub fn Page.redraw<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>)

/// One input, then the frame the window would draw after it. Every other input here is this.
pub fn Page.give<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, ev: ui.Input)

/// `msg` as if a control had sent it, then a frame.
pub fn Page.send<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, msg: Msg)

/// The pointer moved to a point of the window.
pub fn Page.move_to<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32)

/// A click at a point: the pointer moves there, goes down and comes up.
pub fn Page.click_at<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32)

/// A press at one point let go at another: move, down, move, up. A click released away.
pub fn Page.drag<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32, to_x: f32, to_y: f32)

/// A click on the middle of the box `id` was drawn in; false, and nothing done, when it was not drawn.
pub fn Page.click<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, id: ui.Id) -> bool

/// A key with no modifier, to what has the keyboard and then the window's bindings.
pub fn Page.key<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, key: ui.KeyIn)

/// A key with modifiers: `p.chord(.Char { ch: 'a' }, ui.Mods { cmd: true })`.
pub fn Page.chord<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, key: ui.KeyIn, mods: ui.Mods)

/// Tab: the keyboard to the next stop.
pub fn Page.tab<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>)

/// Shift-Tab: the keyboard to the stop before.
pub fn Page.back_tab<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>)

/// The keyboard put on `id` as an assistive tool or the window would put it (no pointer).
pub fn Page.focus<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, id: ui.Id)

/// Text typed into what has the keyboard, a character at a time, as keys would commit it.
pub fn Page.write<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, text: str)

/// A wheel turned `dy` points at a point (positive scrolls on, toward the end).
pub fn Page.wheel<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32, dy: f32)

/// The window resized.
pub fn Page.resize<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, w: f32, h: f32)

/// `ms` of the page's clock pass, a frame every `FRAME_MS`: timers (`Cmds.after`) come due and
/// motion moves, with no real waiting.
pub fn Page.advance<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, ms: u64)

/// Frames until the scene asks for no more (motion at rest, no timer due), at most `most_ms` of
/// the page's clock; whether it came to rest.
pub fn Page.settle<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, most_ms: u64) -> bool

/// The node of `role` named `name`; fails the test, saying which names that role has, when there is none.
pub fn Page.get<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(p: Page<S, Msg>, role: ui.engine.Role, name: str) -> Node needs

/// A click on the node of `role` named `name`; fails the test when there is none.
pub fn Page.click_on<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, role: ui.engine.Role, name: str) needs { std.test.Asserts }

/// `text` in place of what the field named `name` holds: a click on it, ⌘A, then the text typed.
/// Fails the test when there is no such field.
pub fn Page.fill<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, name: str, text: str) needs { std.test.Asserts }
```

### 2.2 Readers (read.blood)

```blood
/// The frame as the GPU would get it: every quad and every text run. For what is not wrapped
/// here (a run's face, a quad's fill).
pub fn frame<Msg>(scene: ui.Scene<Msg>) -> ui.engine.FrameBuffers

/// Every text run the frame shows, in paint order.
pub fn texts<Msg>(scene: ui.Scene<Msg>) -> Vec<str>

/// Whether a run of the frame is exactly `text`.
pub fn shows<Msg>(scene: ui.Scene<Msg>, text: str) -> bool

/// How many runs of the frame start with `prefix`.
pub fn shows_from<Msg>(scene: ui.Scene<Msg>, prefix: str) -> u64

/// The alpha `id` showed at in the last frame, or -1 when it did not show.
pub fn alpha<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> f32

/// WCAG's contrast ratio of two colours written as 0xRRGGBB: 1 to 21.
pub fn contrast(a: u64, b: u64) -> f32

/// WCAG's relative luminance of a colour written as 0xRRGGBB: 0 to 1.
pub fn luminance(c: u64) -> f32

/// The controls Tab stops at, in its order, with their boxes (`prim.tab_stops`).
pub fn stops<Msg>(scene: ui.Scene<Msg>) -> Vec<(ui.Id, ui.Rect)>

/// The control a press at the point would reach, none when nothing takes it there.
pub fn hit<Msg>(scene: ui.Scene<Msg>, x: f32, y: f32) -> ui.Id

/// Whether box `r` lies within box `o`, half a point forgiven.
pub fn within(r: ui.Rect, o: ui.Rect) -> bool

/// One thing of the frame as a screen reader has it: its role, its accessible name (its label,
/// or what `View.describe` said when it has none), its value, its state bits (`ui.DISABLED`,
/// `ui.CHECKED`, …) and the box it was drawn in.
pub struct Node { id: ui.Id, role: ui.engine.Role, name: str, value: str, flags: u8, rect: ui.Rect }

/// Whether the node is disabled.
pub fn Node.disabled(n: Node) -> bool

/// Whether the node is checked (a switch that is on).
pub fn Node.checked(n: Node) -> bool

/// The node as a failure names it: `button "Save" at 12,40 80x24`.
pub fn Node.text(n: Node) -> str

/// `id` as a screen reader has it, when it is in the frame's accessibility tree.
pub fn node<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> Option<Node>

/// Every node of `role` in the frame, in the order drawn.
pub fn all<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role) -> Vec<Node>

/// The node of `role` named exactly `name`: the first drawn, none when there is none.
pub fn find<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role, name: str) -> Option<Node>

/// `id` as a failure names it: its role, name and box when a screen reader has it, else its box.
pub fn describe<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> str

/// What a failed search says: the role and name wanted and the names that role has here.
pub fn missing<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role, name: str) -> str
```

### 2.3 For a test's own scene (scene.blood)

```blood
// For a test that keeps its own scene, shell and state (as tests written before this package
// do): the three steps every such test re-makes. `draw` may be a closure; `on` is a named
// function that hands its `ui.Cmds` back, as `Scene.input_with` takes it.

/// `frames` more frames of `draw`.
pub fn step<S, Msg: std.Storable>(mut scene: ui.Scene<Msg>, mut shell: ui.Window, s: S, frames: u64, draw: |S, mut ui.View<Msg>| -> () from { draw })

/// A scene `w` by `h` after `frames` frames of `draw` (two warm a view), in the dark theme.
pub fn drawn<S, Msg: std.Storable>(s: S, w: f32, h: f32, frames: u64, draw: |S, mut ui.View<Msg>| -> () from { draw }) -> ui.Scene<Msg> {
    let scene = ui.Scene.new<Msg>(w, h)
    let shell = ui.Window.headless(ui.tokens.Theme.Dark)
    step(mut scene, mut shell, s, frames, draw)
    scene
}

/// One input, then the frame the window would draw after it.
pub fn given<S, Msg: std.Clone + std.Storable>(
    mut scene: ui.Scene<Msg>,
    mut shell: ui.Window,
    mut s: S,
    ev: ui.Input,
    draw: |S, mut ui.View<Msg>| -> () from { draw },
    on: |mut S, move Msg, move ui.Cmds<Msg>| -> ui.Cmds<Msg> from { scene, on },
)
```

### 2.4 The interaction model (model.blood)

```blood
/// A rule of the interaction model.
@derive(Copy, Eq, Show)
pub enum Rule {
    /// A control is one Tab stop: no stop shares its box with the stop before it.
    OneStop,
    /// Tab reaches every stop once, in the order drawn.
    TabOrder,
    /// What Tab reaches is ringed, but text one types in (a field, an editor) and a quiet surface.
    TabRing,
    /// A press rings nothing; nor does a key pressed after it, nor anything behind another app.
    PressRing,
    /// A press on a control acts and gives the keyboard back to where typing was, unringed.
    GivesBack,
    /// A press let go away from a control sends nothing.
    LetGoAway,
    /// Focus on a control that leaves the window is told as its blur, once.
    Blur,
    /// Nothing disabled is a Tab stop or takes a press.
    Disabled,
}

/// A rule's name in a report.
pub fn Rule.slug(r: Rule) -> str

/// One place the view does not behave as the model says: the rule, the control (its role, name
/// and box), what was expected and what happened.
@derive(Eq, Show)
pub struct Fault { rule: Rule, control: str, expected: str, got: str }

/// The fault as one line: `press-ring: button "Save" at 12,40 80x24: expected no ring after a press; got a ring on button "Next" at 100,40 80x24`.
pub fn Fault.text(f: Fault) -> str

/// What the walk needs to know of the view that the frame does not say.
pub struct Model {
    /// Where typing lives, which a press on a control gives the keyboard back to (the draft, a
    /// search field). None: the first field among the stops; with no field, `GivesBack` is not held.
    home: ui.Id = ui.Id.none(),
    /// Stops that keep the keyboard for their own keys and are never ringed (`prim.Kind.Quiet`:
    /// selectable text, a divider).
    quiet: Vec<ui.Id> = [],
    /// Surfaces a press-and-drag belongs to (a pan, a scrubber): a stop whose corner lies in the
    /// box of one may send from a press let go away.
    drags: Vec<ui.Id> = [],
    /// Hold only the stops inside this box (an open layer's panel). None: the whole window.
    within: ui.Id = ui.Id.none(),
    /// Hold only these rules (a test a rule runs beside the others, and says which broke by its
    /// name). Empty: all of them.
    only: Vec<Rule> = [],
}

/// What a walk found: the faults (none when the view holds), and how much it walked, so a test
/// can tell it did not walk nothing: the Tab stops, the controls pressed for `GivesBack`, the
/// disabled controls tried.
pub struct Walked { faults: Vec<Fault> = [], stops: u64 = 0, pressed: u64 = 0, disabled: u64 = 0 }

/// Every fault a line; empty when the view holds.
pub fn Walked.report(w: Walked) -> str

/// Walks the page as the interaction model says a person may, and returns what did not hold.
/// When a control changed the state, it is put back as it was and drawn again before the next is
/// tried, so a control that acts (opens a list, removes a row) does not change what the next one
/// is held to; the page is left on the state it had.
pub fn Page.walk<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) -> Walked

/// The faults of `walk`: empty when the view holds to the model.
pub fn Page.model_faults<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) -> Vec<Fault>

/// Fails the test with every fault of `walk`, a line each.
pub fn Page.assert_model<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) needs { std.test.Asserts }
```

A failure of `assert_model` reads:

```
the interaction model does not hold:
press-ring: button "Alpha" at 0,74 51x24: expected no ring after a press on it; got the ring on button "Beta" at 0,106 44x24
gives-back: button "Alpha" at 0,74 51x24: expected the keyboard asked back to text field "Name" at 0,32 320x34 after a press on it; got the keyboard left on button "Beta" at 0,106 44x24
```

## 3. The implementation (compiled)

### 3.1 pkg/probe/page.blood

```blood
namespace probe

// A view drawn with no window: opened, fed inputs one at a time as a person's hands would give
// them, and stepped a frame after each, so a test reads the screen a person would see.

/// The app's state as the page holds it, and every message its `on` was handed, oldest first.
pub struct Seen<S, Msg> { state: S, sent: Vec<Msg> = [] }

impl<S: ui.App<Msg>, Msg: std.Clone + std.Storable> ui.App<Msg> for Seen<S, Msg> {
    fn draw(a: Seen<S, Msg>, mut v: ui.View<Msg>) { ui.App.draw(a.state, mut v) }
    fn on(mut a: Seen<S, Msg>, msg: Msg, mut cmds: ui.Cmds<Msg>) {
        let m: Msg = msg.clone()
        a.sent.push(move m)
        ui.App.on(mut a.state, msg, mut cmds)
    }
}

/// A headless window on one app (any `ui.App`): `app.state` is its state (change it, then
/// `redraw`), `app.sent` what its controls sent, `scene` the frame as `ui` holds it, for the
/// readers of this package (`probe.shows(p.scene, …)`) and anything not wrapped here.
pub struct Page<S, Msg> {
    app: Seen<S, Msg>,
    scene: ui.Scene<Msg>,
    shell: ui.Window,
    /// The page's clock, in nanoseconds since it opened: only `advance` and `settle` move it.
    now_ns: u64 = 0,
}

/// How many frames warm a view: the second lays out what the first measured.
pub const WARM: u64 = 2

/// One frame of the page's clock: 16 ms.
pub const FRAME_MS: u64 = 16

/// A page `w` by `h` points on `state`, warmed, in the dark theme, with motion off
/// (`p.scene.prefer(.Full)` turns it on).
pub fn open<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(move state: S, w: f32, h: f32) -> Page<S, Msg> {
    let p = Page { app: Seen { state: move state }, scene: ui.Scene.new<Msg>(w, h), shell: ui.Window.headless(ui.tokens.Theme.Dark) }
    p.scene.prefer(.Instant)
    for _ in 0..WARM { p.frame() }
    p
}

/// One frame, as the window draws one after every event.
pub fn Page.frame<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>) {
    let _ = p.scene.step(p.app, mut p.shell, ui.OutlineText {})
}

/// Draws again from scratch, after the test changed `p.app.state` by hand.
pub fn Page.redraw<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>) {
    p.scene.invalidate()
    for _ in 0..WARM { p.frame() }
}

/// One input, then the frame the window would draw after it. Every other input here is this.
pub fn Page.give<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, ev: ui.Input) {
    p.scene.input(mut p.app, ev)
    p.frame()
}

/// `msg` as if a control had sent it, then a frame.
pub fn Page.send<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, msg: Msg) {
    ui.dispatch(mut p.scene, mut p.app, msg)
    p.frame()
}

/// The pointer moved to a point of the window.
pub fn Page.move_to<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32) { p.give(.Move { x, y }) }

/// A click at a point: the pointer moves there, goes down and comes up.
pub fn Page.click_at<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32) { p.drag(x, y, x, y) }

/// A press at one point let go at another: move, down, move, up. A click released away.
pub fn Page.drag<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32, to_x: f32, to_y: f32) {
    p.give(.Move { x, y })
    p.give(.Down { x, y })
    if to_x != x || to_y != y { p.give(.Move { x: to_x, y: to_y }) }
    p.give(.Up { x: to_x, y: to_y })
}

/// A click on the middle of the box `id` was drawn in; false, and nothing done, when it was not drawn.
pub fn Page.click<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, id: ui.Id) -> bool {
    let .Some(r) = p.scene.rect_of(id) else { return false }
    p.click_at(r.x + r.w / 2.0, r.y + r.h / 2.0)
    true
}

/// A key with no modifier, to what has the keyboard and then the window's bindings.
pub fn Page.key<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, key: ui.KeyIn) { p.give(.Key { key }) }

/// A key with modifiers: `p.chord(.Char { ch: 'a' }, ui.Mods { cmd: true })`.
pub fn Page.chord<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, key: ui.KeyIn, mods: ui.Mods) { p.give(.Key { key, mods }) }

/// Tab: the keyboard to the next stop.
pub fn Page.tab<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>) { p.give(.Key { key: .Tab }) }

/// Shift-Tab: the keyboard to the stop before.
pub fn Page.back_tab<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>) { p.give(.Key { key: .Tab, mods: ui.Mods { shift: true } }) }

/// The keyboard put on `id` as an assistive tool or the window would put it (no pointer).
pub fn Page.focus<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, id: ui.Id) { p.give(.Focus { id }) }

/// Text typed into what has the keyboard, a character at a time, as keys would commit it.
pub fn Page.write<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, text: str) {
    for ch in text.chars() { p.give(.Commit { text: std.text.from_scalar(ch.to_i32().to_u32()) }) }
}

/// A wheel turned `dy` points at a point (positive scrolls on, toward the end).
pub fn Page.wheel<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, x: f32, y: f32, dy: f32) {
    p.give(.Move { x, y })
    p.give(.Wheel { x, y, dy })
}

/// The window resized.
pub fn Page.resize<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, w: f32, h: f32) {
    p.give(.Resize { width: w, height: h })
    p.frame()
}

/// `ms` of the page's clock pass, a frame every `FRAME_MS`: timers (`Cmds.after`) come due and
/// motion moves, with no real waiting.
pub fn Page.advance<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, ms: u64) {
    let left = ms
    while left > 0 {
        let step = std.num.min(left, FRAME_MS)
        p.now_ns += step * 1000000
        p.give(.Tick { now_ns: p.now_ns })
        left -= step
    }
}

/// Frames until the scene asks for no more (motion at rest, no timer due), at most `most_ms` of
/// the page's clock; whether it came to rest.
pub fn Page.settle<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, most_ms: u64) -> bool {
    let spent: u64 = 0
    while p.scene.wants_frame() && spent < most_ms {
        p.advance(FRAME_MS)
        spent += FRAME_MS
    }
    !p.scene.wants_frame()
}

/// The node of `role` named `name`; fails the test, saying which names that role has, when there is none.
pub fn Page.get<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(p: Page<S, Msg>, role: ui.engine.Role, name: str) -> Node needs { std.test.Asserts } {
    if find(p.scene, role, name) is .Some(n) { return n }
    std.test.fail_msg(missing(p.scene, role, name))
    Node { id: ui.Id.none(), role, name: "", value: "", flags: 0u8, rect: ui.Rect { x: 0.0, y: 0.0, w: 0.0, h: 0.0 } }
}

/// A click on the node of `role` named `name`; fails the test when there is none.
pub fn Page.click_on<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, role: ui.engine.Role, name: str) needs { std.test.Asserts } {
    let n = p.get(role, name)
    let _ = p.click(n.id)
}

/// `text` in place of what the field named `name` holds: a click on it, ⌘A, then the text typed.
/// Fails the test when there is no such field.
pub fn Page.fill<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, name: str, text: str) needs { std.test.Asserts } {
    let n = p.get(.TextField, name)
    let _ = p.click(n.id)
    p.chord(.Char { ch: 'a' }, ui.Mods { cmd: true })
    p.write(text)
}
```

### 3.2 pkg/probe/read.blood

```blood
namespace probe

// What a frame shows, read back from the scene: its words, its controls by role and name, its
// Tab stops. Each takes any `ui.Scene`, a page's (`p.scene`) or one a test stepped itself.

/// The frame as the GPU would get it: every quad and every text run. For what is not wrapped
/// here (a run's face, a quad's fill).
pub fn frame<Msg>(scene: ui.Scene<Msg>) -> ui.engine.FrameBuffers {
    let fb = ui.engine.FrameBuffers.new()
    fb.ensure_for(scene.slab.v.decl, scene.slab.shown)
    ui.engine.encode_gpu(scene.slab.v.decl, scene.slab.shown, ui.tokens.Theme.Dark, mut fb)
    fb
}

/// Every text run the frame shows, in paint order.
pub fn texts<Msg>(scene: ui.Scene<Msg>) -> Vec<str> {
    let fb = frame(scene)
    let bytes = scene.slab.v.decl.bytes
    [std.text.from_utf8_lossy(bytes[r.byte_off.to_u64()..r.byte_off.to_u64() + r.byte_len.to_u64()]) for r in fb.runs]
}

/// Whether a run of the frame is exactly `text`.
pub fn shows<Msg>(scene: ui.Scene<Msg>, text: str) -> bool { texts(scene).any(|t| t == text) }

/// How many runs of the frame start with `prefix`.
pub fn shows_from<Msg>(scene: ui.Scene<Msg>, prefix: str) -> u64 { texts(scene).filter(|t| t.starts_with(prefix)).len() }

/// The alpha `id` showed at in the last frame, or -1 when it did not show.
pub fn alpha<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> f32 {
    let shown = scene.slab.shown
    for i in 0..shown.id.len() { if shown.id[i] == id { return shown.alpha[i] } }
    -1.0
}

/// WCAG's contrast ratio of two colours written as 0xRRGGBB: 1 to 21.
pub fn contrast(a: u64, b: u64) -> f32 {
    let la = luminance(a)
    let lb = luminance(b)
    (std.f32.max(la, lb) + 0.05) / (std.f32.min(la, lb) + 0.05)
}

/// WCAG's relative luminance of a colour written as 0xRRGGBB: 0 to 1.
pub fn luminance(c: u64) -> f32 {
    let parts: [f32; 3] = [0.0, 0.0, 0.0]
    for k in 0..3u64 {
        let v = ((c >> (16 - 8 * k)) & 0xff).to_f32() / 255.0
        parts[k] = if v <= 0.03928 { v / 12.92 } else { std.f32.pow((v + 0.055) / 1.055, 2.4) }
    }
    0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
}

/// The controls Tab stops at, in its order, with their boxes (`prim.tab_stops`).
pub fn stops<Msg>(scene: ui.Scene<Msg>) -> Vec<(ui.Id, ui.Rect)> { prim.tab_stops(scene, ui.Id.none()) }

/// The control a press at the point would reach, none when nothing takes it there.
pub fn hit<Msg>(scene: ui.Scene<Msg>, x: f32, y: f32) -> ui.Id {
    if scene.pick(ui.authority.Lane.Control, x, y) is .Some(p) { ui.Id { bits: p.target.owner.key } } else { ui.Id.none() }
}

/// Whether box `r` lies within box `o`, half a point forgiven.
pub fn within(r: ui.Rect, o: ui.Rect) -> bool { r.x >= o.x - 0.5 && r.y >= o.y - 0.5 && r.x + r.w <= o.x + o.w + 0.5 && r.y + r.h <= o.y + o.h + 0.5 }

/// One thing of the frame as a screen reader has it: its role, its accessible name (its label,
/// or what `View.describe` said when it has none), its value, its state bits (`ui.DISABLED`,
/// `ui.CHECKED`, …) and the box it was drawn in.
pub struct Node { id: ui.Id, role: ui.engine.Role, name: str, value: str, flags: u8, rect: ui.Rect }

/// Whether the node is disabled.
pub fn Node.disabled(n: Node) -> bool { (n.flags & ui.DISABLED) != 0u8 }

/// Whether the node is checked (a switch that is on).
pub fn Node.checked(n: Node) -> bool { (n.flags & ui.CHECKED) != 0u8 }

/// The node as a failure names it: `button "Save" at 12,40 80x24`.
pub fn Node.text(n: Node) -> str {
    if n.name.is_empty() { return "${n.role.name()} with no name at ${place(n.rect)}" }
    "${n.role.name()} \"${n.name}\" at ${place(n.rect)}"
}

priv fn place(r: ui.Rect) -> str { "${r.x.round().to_i64()},${r.y.round().to_i64()} ${r.w.round().to_i64()}x${r.h.round().to_i64()}" }

priv fn said<Msg>(scene: ui.Scene<Msg>, at: u32, len: u32) -> str {
    let bytes = scene.a11y.curr.name_bytes()
    let from = at.to_u64()
    let to = from + len.to_u64()
    if to > bytes.len() { return "" }
    std.text.from_utf8_lossy(bytes[from..to])
}

/// `id` as a screen reader has it, when it is in the frame's accessibility tree.
pub fn node<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> Option<Node> {
    let .Some(s) = scene.a11y.node(id) else { return .None }
    let label = said(scene, s.label_at, s.label_len)
    let value = said(scene, s.value_at, s.value_len)
    let rect = scene.rect_of(id) ?? ui.Rect { x: 0.0, y: 0.0, w: 0.0, h: 0.0 }
    .Some(Node { id, role: s.role, name: if label.is_empty() { value.clone() } else { label }, value, flags: s.flags, rect })
}

/// Every node of `role` in the frame, in the order drawn.
pub fn all<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role) -> Vec<Node> {
    let out: Vec<Node> = []
    for id in scene.slab.shown.id {
        if node(scene, id) is .Some(n) { if n.role == role && !out.any(|o| o.id == n.id) { out.push(n) } }
    }
    out
}

/// The node of `role` named exactly `name`: the first drawn, none when there is none.
pub fn find<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role, name: str) -> Option<Node> {
    for n in all(scene, role) { if n.name == name { return .Some(n.clone()) } }
    .None
}

/// `id` as a failure names it: its role, name and box when a screen reader has it, else its box.
pub fn describe<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> str {
    if id.is_none() { return "nothing" }
    if node(scene, id) is .Some(n) { return n.text() }
    if scene.rect_of(id) is .Some(r) { return "a control at ${place(r)}" }
    "a control not drawn (id ${id.bits})"
}

/// What a failed search says: the role and name wanted and the names that role has here.
pub fn missing<Msg>(scene: ui.Scene<Msg>, role: ui.engine.Role, name: str) -> str {
    let have = ""
    for n in all(scene, role) {
        if !have.is_empty() { have.push(", ") }
        have.push("\"${n.name}\"")
    }
    if have.is_empty() { return "no ${role.name()} named \"${name}\": the frame has no ${role.name()}" }
    "no ${role.name()} named \"${name}\"; the frame has ${have}"
}
```

### 3.3 pkg/probe/scene.blood

```blood
namespace probe

// For a test that keeps its own scene, shell and state (as tests written before this package
// do): the three steps every such test re-makes. `draw` may be a closure; `on` is a named
// function that hands its `ui.Cmds` back, as `Scene.input_with` takes it.

/// `frames` more frames of `draw`.
pub fn step<S, Msg: std.Storable>(mut scene: ui.Scene<Msg>, mut shell: ui.Window, s: S, frames: u64, draw: |S, mut ui.View<Msg>| -> () from { draw }) {
    for _ in 0..frames { let _ = scene.step_with(s, mut shell, ui.OutlineText {}, draw) }
}

/// A scene `w` by `h` after `frames` frames of `draw` (two warm a view), in the dark theme.
pub fn drawn<S, Msg: std.Storable>(s: S, w: f32, h: f32, frames: u64, draw: |S, mut ui.View<Msg>| -> () from { draw }) -> ui.Scene<Msg> {
    let scene = ui.Scene.new<Msg>(w, h)
    let shell = ui.Window.headless(ui.tokens.Theme.Dark)
    step(mut scene, mut shell, s, frames, draw)
    scene
}

/// One input, then the frame the window would draw after it.
pub fn given<S, Msg: std.Clone + std.Storable>(
    mut scene: ui.Scene<Msg>,
    mut shell: ui.Window,
    mut s: S,
    ev: ui.Input,
    draw: |S, mut ui.View<Msg>| -> () from { draw },
    on: |mut S, move Msg, move ui.Cmds<Msg>| -> ui.Cmds<Msg> from { scene, on },
) {
    scene.input_with(mut s, ev, draw, on)
    step(mut scene, mut shell, s, 1, draw)
}
```

### 3.4 pkg/probe/model.blood

```blood
namespace probe

// The web's interaction model, held over any view at once: every Tab stop of the page is walked
// as a person with a keyboard and a pointer would walk it, and what `prim.Focus` makes of each
// frame is compared with what a browser would do. A fault names the control, what was expected
// and what happened.

/// A rule of the interaction model.
@derive(Copy, Eq, Show)
pub enum Rule {
    /// A control is one Tab stop: no stop shares its box with the stop before it.
    OneStop,
    /// Tab reaches every stop once, in the order drawn.
    TabOrder,
    /// What Tab reaches is ringed, but text one types in (a field, an editor) and a quiet surface.
    TabRing,
    /// A press rings nothing; nor does a key pressed after it, nor anything behind another app.
    PressRing,
    /// A press on a control acts and gives the keyboard back to where typing was, unringed.
    GivesBack,
    /// A press let go away from a control sends nothing.
    LetGoAway,
    /// Focus on a control that leaves the window is told as its blur, once.
    Blur,
    /// Nothing disabled is a Tab stop or takes a press.
    Disabled,
}

/// A rule's name in a report.
pub fn Rule.slug(r: Rule) -> str {
    match r {
        Rule.OneStop => "one-stop",
        Rule.TabOrder => "tab-order",
        Rule.TabRing => "tab-ring",
        Rule.PressRing => "press-ring",
        Rule.GivesBack => "gives-back",
        Rule.LetGoAway => "let-go-away",
        Rule.Blur => "blur",
        Rule.Disabled => "disabled",
    }
}

/// One place the view does not behave as the model says: the rule, the control (its role, name
/// and box), what was expected and what happened.
@derive(Eq, Show)
pub struct Fault { rule: Rule, control: str, expected: str, got: str }

/// The fault as one line: `press-ring: button "Save" at 12,40 80x24: expected no ring after a press; got a ring on button "Next" at 100,40 80x24`.
pub fn Fault.text(f: Fault) -> str { "${f.rule.slug()}: ${f.control}: expected ${f.expected}; got ${f.got}" }

/// What the walk needs to know of the view that the frame does not say.
pub struct Model {
    /// Where typing lives, which a press on a control gives the keyboard back to (the draft, a
    /// search field). None: the first field among the stops; with no field, `GivesBack` is not held.
    home: ui.Id = ui.Id.none(),
    /// Stops that keep the keyboard for their own keys and are never ringed (`prim.Kind.Quiet`:
    /// selectable text, a divider).
    quiet: Vec<ui.Id> = [],
    /// Surfaces a press-and-drag belongs to (a pan, a scrubber): a stop whose corner lies in the
    /// box of one may send from a press let go away.
    drags: Vec<ui.Id> = [],
    /// Hold only the stops inside this box (an open layer's panel). None: the whole window.
    within: ui.Id = ui.Id.none(),
    /// Hold only these rules (a test a rule runs beside the others, and says which broke by its
    /// name). Empty: all of them.
    only: Vec<Rule> = [],
}

/// Whether the walk holds `r`.
priv fn Model.holds(m: Model, r: Rule) -> bool { m.only.is_empty() || m.only.any(|o| o == r) }

/// What a walk found: the faults (none when the view holds), and how much it walked, so a test
/// can tell it did not walk nothing: the Tab stops, the controls pressed for `GivesBack`, the
/// disabled controls tried.
pub struct Walked { faults: Vec<Fault> = [], stops: u64 = 0, pressed: u64 = 0, disabled: u64 = 0 }

/// Every fault a line; empty when the view holds.
pub fn Walked.report(w: Walked) -> str {
    let out = ""
    for f in w.faults {
        out.push(f.text())
        out.push("\n")
    }
    out
}

/// A view with nothing in it, drawn in the page's place to take every control out of the window.
@derive(Copy)
priv struct Blank {}

impl<Msg> ui.App<Msg> for Blank {
    fn draw(_b: Blank, mut v: ui.View<Msg>) { v.col("probe.blank", ui.Box {}) { mut _v => } }
    fn on(mut _b: Blank, _msg: Msg, mut _cmds: ui.Cmds<Msg>) {}
}

/// What the control with the keyboard is to the focus model.
priv fn kind_here<S, Msg>(p: Page<S, Msg>, m: Model) -> prim.Kind {
    let at = p.scene.focused()
    if p.scene.field_route(at) is .Some(_) { return prim.Kind.Text }
    if m.quiet.any(|q| q == at) { prim.Kind.Quiet } else { prim.Kind.Control }
}

/// The focus model's reading of the frame just drawn. The one place the walk meets `prim`:
/// `prim.Root.frame` goes here once it exists.
priv fn turn<S, Msg>(mut f: prim.Focus, mut p: Page<S, Msg>, m: Model, key: bool, home: ui.Id) -> prim.Turn {
    let scopes: Vec<prim.Scope> = if home.is_none() { [] } else { [prim.Scope { home }] }
    f.sync(p.scene, key, kind_here(p, m), scopes)
}

/// The focus model as a window has it when it opens.
priv fn fresh() -> prim.Focus { prim.Focus {} }

/// The stops the walk holds: all, or those inside `m.within`.
priv fn held_stops<S, Msg>(p: Page<S, Msg>, m: Model) -> Vec<(ui.Id, ui.Rect)> {
    let all = stops(p.scene)
    if m.within.is_none() { return all }
    let .Some(b) = p.scene.rect_of(m.within) else { return [] }
    all.filter(|s| within(s.1, b))
}

/// Where to press a stop: its middle, or a point near an end of it when something else has its middle.
priv fn press_point<S, Msg>(p: Page<S, Msg>, id: ui.Id, r: ui.Rect) -> (f32, f32) {
    let y = r.y + r.h / 2.0
    for x in [r.x + r.w / 2.0, r.x + 2.0, r.x + r.w - 2.0] { if hit(p.scene, x, y) == id { return (x, y) } }
    (r.x + r.w / 2.0, y)
}

/// The window's corner farthest from the box, 10 points in: where a press on it is let go away.
priv fn away<S, Msg>(p: Page<S, Msg>, r: ui.Rect) -> (f32, f32) {
    let vp = p.scene.vp()
    let x = if r.x + r.w / 2.0 < vp.w / 2.0 { vp.w - 10.0 } else { 10.0 }
    let y = if r.y + r.h / 2.0 < vp.h / 2.0 { vp.h - 10.0 } else { 10.0 }
    (x, y)
}

/// The state as it was before the walk, drawn again, when a control changed it.
priv fn reset<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, base: S) {
    if p.app.state == base { return }
    p.app.state = base.clone()
    p.redraw()
}

priv fn fault<S, Msg>(mut out: Walked, p: Page<S, Msg>, rule: Rule, id: ui.Id, move expected: str, move got: str) {
    out.faults.push(Fault { rule, control: describe(p.scene, id), expected, got })
}

/// "the ring on <control>", or "no ring".
priv fn ring_text<S, Msg>(p: Page<S, Msg>, ring: ui.Id) -> str { if ring.is_none() { "no ring" } else { "the ring on ${describe(p.scene, ring)}" } }

/// OneStop: no stop shares its box with the stop before it.
priv fn hold_one_stop<S, Msg>(mut out: Walked, p: Page<S, Msg>, all: Vec<(ui.Id, ui.Rect)>) {
    for i in 1..all.len() {
        if all[i].1 == all[i - 1].1 { fault(mut out, p, .OneStop, all[i].0, "a box of its own", "the box of the stop before it, ${describe(p.scene, all[i - 1].0)}") }
    }
}

/// TabOrder and TabRing: from wherever the keyboard is, once round (inside a layer, from its
/// first stop to its last). The stops are read again before each Tab, so a control that shows
/// only while the keyboard is on its row is walked where it comes.
priv fn hold_tab<S: ui.App<Msg>, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, all: Vec<(ui.Id, ui.Rect)>) {
    let none = ui.Id.none()
    let f = fresh()
    let _ = turn(mut f, mut p, m, true, none)
    let seen: Vec<ui.Id> = []
    let stuck = false
    for _ in 0..all.len() * 2 + 2 {
        let now = held_stops(p, m)
        if now.is_empty() { break }
        let at = p.scene.focused()
        let ix = now.find_index(|s| s.0 == at)
        // Inside a layer the walk ends on its last stop: Tab past it leaves the layer.
        if !m.within.is_none() && ix is .Some(i) && i + 1 == now.len() { break }
        let want = match ix { .Some(i) => now[(i + 1) % now.len()].0, .None => now[0].0 }
        if seen.any(|s| s == want) { break }
        if !m.within.is_none() && ix is .None { p.focus(want) } else { p.tab() }
        let t = turn(mut f, mut p, m, true, none)
        let got = p.scene.focused()
        if got == at {
            // Tab moved nothing: every stop after would say the same.
            if m.holds(.TabOrder) { fault(mut out, p, .TabOrder, want, "Tab to reach it after ${describe(p.scene, at)}", "Tab moved nothing (the keyboard still on ${describe(p.scene, got)})") }
            stuck = true
            break
        }
        if got != want {
            if m.holds(.TabOrder) { fault(mut out, p, .TabOrder, want, "Tab to reach it after ${describe(p.scene, at)}", "the keyboard on ${describe(p.scene, got)}") }
            p.focus(want)
            let _ = turn(mut f, mut p, m, true, none)
        } else if m.holds(.TabRing) {
            let ring = if kind_here(p, m) == prim.Kind.Control { got } else { none }
            if t.moved is .None { fault(mut out, p, .TabRing, want, "its focus told as a move", "no move") }
            if t.ring != ring { fault(mut out, p, .TabRing, want, if ring.is_none() { "no ring (it is text or quiet)" } else { "the ring on it" }, ring_text(p, t.ring)) }
        }
        seen.push(want)
    }
    if stuck || !m.holds(.TabOrder) { return }
    for s in all {
        if !seen.any(|x| x == s.0) && p.scene.rect_of(s.0) is .Some(_) { fault(mut out, p, .TabOrder, s.0, "Tab to reach it once", "never reached") }
    }
}

/// PressRing: a press rings nothing, nor a key after it, nor anything behind another app.
priv fn hold_press_ring<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, all: Vec<(ui.Id, ui.Rect)>, base: S) {
    let none = ui.Id.none()
    for (id, r) in all {
        reset(mut p, base)
        let f = fresh()
        // From the keyboard first, so the press is what takes the ring away.
        p.focus(id)
        let _ = turn(mut f, mut p, m, true, none)
        let (x, y) = press_point(p, id, r)
        p.click_at(x, y)
        // A button keeps the keyboard; a row or a chip takes the press and leaves it nowhere:
        // either way nothing is ringed.
        let t = turn(mut f, mut p, m, true, none)
        if !t.ring.is_none() { fault(mut out, p, .PressRing, id, "no ring after a press on it", ring_text(p, t.ring)) }
        // A key that moves the keyboard on (a composite's arrows) may ring where it lands; one
        // that leaves it rings nothing.
        p.key(.Right)
        let t = turn(mut f, mut p, m, true, none)
        if !t.ring.is_none() && t.moved is .None { fault(mut out, p, .PressRing, id, "no ring from a key pressed after a press on it", ring_text(p, t.ring)) }
        // Behind another app, nothing is ringed either.
        p.tab()
        let _ = turn(mut f, mut p, m, true, none)
        let t = turn(mut f, mut p, m, false, none)
        if !t.ring.is_none() { fault(mut out, p, .PressRing, id, "no ring while the window is behind another app", ring_text(p, t.ring)) }
    }
}

/// GivesBack: a press on a control gives the keyboard back to where typing was, unringed.
priv fn hold_gives_back<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, all: Vec<(ui.Id, ui.Rect)>, base: S) {
    // Which stops are text, and where typing lives: the home named, else the first field.
    let text: Vec<bool> = []
    let home = m.home
    for s in all {
        p.focus(s.0)
        let is_text = kind_here(p, m) == prim.Kind.Text
        text.push(is_text)
        if home.is_none() && is_text { home = s.0 }
    }
    if home.is_none() { return }
    for i in 0..all.len() {
        let (id, r) = all[i]
        // Text and a quiet surface keep the keyboard a press gave them.
        if text[i] || id == home || m.quiet.any(|q| q == id) { continue }
        reset(mut p, base)
        let f = fresh()
        p.focus(home)
        let _ = turn(mut f, mut p, m, true, home)
        let (x, y) = press_point(p, id, r)
        p.click_at(x, y)
        let t = turn(mut f, mut p, m, true, home)
        out.pressed += 1
        // A press left the keyboard on a control, or nowhere: it is given back; one that took
        // home out of the window (it closed what held it) has nowhere to give it back to.
        if p.scene.focused() == home || p.scene.rect_of(home) is .None { continue }
        if t.ask != home {
            fault(mut out, p, .GivesBack, id, "the keyboard asked back to ${describe(p.scene, home)} after a press on it", "the keyboard left on ${describe(p.scene, p.scene.focused())}")
            continue
        }
        p.focus(t.ask)
        let back = turn(mut f, mut p, m, true, home)
        if p.scene.focused() != home || !back.ring.is_none() || !back.ask.is_none() {
            fault(mut out, p, .GivesBack, id, "the keyboard back on ${describe(p.scene, home)}, unringed", "the keyboard on ${describe(p.scene, p.scene.focused())}, ${ring_text(p, back.ring)}")
        }
    }
}

/// LetGoAway: the pointer coming to a control, pressing and letting go away from it sends nothing.
priv fn hold_let_go_away<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, all: Vec<(ui.Id, ui.Rect)>, base: S) {
    let drags: Vec<ui.Rect> = []
    for d in m.drags { if p.scene.rect_of(d) is .Some(b) { drags.push(b) } }
    for (id, r) in all {
        if drags.any(|d| d.contains(r.x + 1.0, r.y + 1.0)) { continue }
        reset(mut p, base)
        let (x, y) = press_point(p, id, r)
        let (ax, ay) = away(p, r)
        let before = p.app.sent.len()
        p.drag(x, y, ax, ay)
        let n = p.app.sent.len() - before
        if n > 0 { fault(mut out, p, .LetGoAway, id, "nothing sent by the pointer coming to it, pressing and letting go away from it", "${n} sent") }
    }
}

/// Blur: focus on a control that leaves the window is told as its blur, once.
priv fn hold_blur<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, all: Vec<(ui.Id, ui.Rect)>, base: S) {
    let none = ui.Id.none()
    for (id, _r) in all {
        reset(mut p, base)
        let f = fresh()
        p.focus(id)
        let _ = turn(mut f, mut p, m, true, none)
        if p.scene.focused() != id {
            fault(mut out, p, .Blur, id, "to take the keyboard when it is put there", "the keyboard on ${describe(p.scene, p.scene.focused())}")
            continue
        }
        let name = describe(p.scene, id)
        // Everything leaves: a view with nothing in it is drawn in the page's place.
        p.scene.invalidate()
        for _ in 0..WARM { let _ = p.scene.step(Blank {}, mut p.shell, ui.OutlineText {}) }
        let gone = turn(mut f, mut p, m, true, none)
        if gone.moved != .Some(prim.Moved { from: id, to: none, gone: true, came: prim.Came.Keys }) {
            out.faults.push(Fault { rule: .Blur, control: name.clone(), expected: "its blur told as it left the window with the keyboard", got: if gone.moved is .None { "no move told" } else { "another move told" } })
        }
        if turn(mut f, mut p, m, true, none).moved is .Some(_) { out.faults.push(Fault { rule: .Blur, control: name, expected: "its blur told once", got: "told again" }) }
        p.redraw()
    }
}

/// Disabled: nothing disabled is a Tab stop or takes a press.
priv fn hold_disabled<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut out: Walked, mut p: Page<S, Msg>, m: Model, base: S) {
    let off: Vec<(ui.Id, ui.Rect)> = []
    for mk in p.scene.slab.v.decl.marks {
        if (mk.flags & ui.DISABLED) == 0u8 { continue }
        let u = mk.node.to_u64()
        if u >= p.scene.slab.shown.id.len() || u >= p.scene.slab.shown.presented.len() { continue }
        let r = p.scene.slab.shown.presented[u]
        if !m.within.is_none() && !(p.scene.rect_of(m.within) is .Some(b) && within(r, b)) { continue }
        off.push((p.scene.slab.shown.id[u], r))
    }
    out.disabled = off.len()
    for (id, r) in off {
        reset(mut p, base)
        if stops(p.scene).any(|st| st.0 == id) { fault(mut out, p, .Disabled, id, "no Tab stop on a disabled control", "a Tab stop") }
        let before = p.app.sent.len()
        p.click_at(r.x + r.w / 2.0, r.y + r.h / 2.0)
        if p.scene.focused() == id { fault(mut out, p, .Disabled, id, "a press on it to leave the keyboard where it was", "the keyboard on it") }
        // Something live over it (a page of a card under the one asked) takes the press; it never does.
        let over = p.scene.hovered()
        let n = p.app.sent.len() - before
        if n > 0 && !stops(p.scene).any(|st| st.0 == over) { fault(mut out, p, .Disabled, id, "nothing sent by a press on it", "${n} sent") }
    }
}

/// Walks the page as the interaction model says a person may, and returns what did not hold.
/// When a control changed the state, it is put back as it was and drawn again before the next is
/// tried, so a control that acts (opens a list, removes a row) does not change what the next one
/// is held to; the page is left on the state it had.
pub fn Page.walk<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) -> Walked {
    let out = Walked {}
    let base = p.app.state.clone()
    let all = held_stops(p, m)
    out.stops = all.len()
    if m.holds(.OneStop) { hold_one_stop(mut out, p, all) }
    if m.holds(.TabOrder) || m.holds(.TabRing) { hold_tab(mut out, mut p, m, all) }
    if m.holds(.PressRing) { hold_press_ring(mut out, mut p, m, all, base) }
    if m.holds(.GivesBack) { hold_gives_back(mut out, mut p, m, all, base) }
    if m.holds(.LetGoAway) { hold_let_go_away(mut out, mut p, m, all, base) }
    if m.holds(.Blur) { hold_blur(mut out, mut p, m, all, base) }
    if m.holds(.Disabled) { hold_disabled(mut out, mut p, m, base) }
    reset(mut p, base)
    out
}

/// The faults of `walk`: empty when the view holds to the model.
pub fn Page.model_faults<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) -> Vec<Fault> { p.walk(m).faults }

/// Fails the test with every fault of `walk`, a line each.
pub fn Page.assert_model<S: ui.App<Msg> + std.Clone + std.Eq, Msg: std.Clone + std.Storable>(mut p: Page<S, Msg>, m: Model) needs { std.test.Asserts } {
    let w = p.walk(m)
    if !w.faults.is_empty() { std.test.fail_msg("the interaction model does not hold:\n${w.report()}") }
}
```

## 4. The tests (compiled, all pass)

### 4.1 pkg/probe/probe_tests.blood

```blood
namespace probe

// The harness on one small app: a counter, a field, a switch, a timer and a list that scrolls.

@derive(Eq, Show) priv enum Msg { Add, Name { text: str }, Late, Flip { on: bool } }
priv struct Counter { n: u64 = 0, name: str = "", late: bool = false, on: bool = false }

priv fn named(move text: str) -> Msg { Msg.Name { text } }
priv fn flipped(on: bool) -> Msg { Msg.Flip { on } }

priv fn counter(s: Counter, mut v: ui.View<Msg>) {
    v.col("root", ui.Box { gap: 8.0 }) { mut v =>
        v.text("n", "Count ${s.n}", ui.StyleId.none())
        v.button("add", "Add", Msg.Add)
        v.field("name", "Name", s.name, ui.FieldSpec {}, named)
        v.toggle("on", "Loud", s.on, flipped)
        if s.late { v.text("late", "Late", ui.StyleId.none()) }
        v.scroll("list", ui.Box { h: .Fixed { pt: 60.0 } }) { mut v =>
            for i in 0..40u64 { v.text("row${i}", "Row ${i}", ui.StyleId.none()) }
        }
    }
}

priv fn update(mut s: Counter, move msg: Msg, mut cmds: ui.Cmds<Msg>) {
    match move msg {
        Msg.Add => {
            s.n += 1
            cmds.after(std.time.Duration { ns: 500000000 }, Msg.Late)
        }
        Msg.Name { text } => s.name = text
        Msg.Late => s.late = true
        Msg.Flip { on } => s.on = on
    }
}

/// `update` as `Scene.input_with` takes it.
priv fn counted(mut s: Counter, move msg: Msg, move cmds: ui.Cmds<Msg>) -> ui.Cmds<Msg> {
    update(mut s, move msg, mut cmds)
    move cmds
}

impl ui.App<Msg> for Counter {
    fn draw(s: Counter, mut v: ui.View<Msg>) { counter(s, mut v) }
    fn on(mut s: Counter, msg: Msg, mut cmds: ui.Cmds<Msg>) { update(mut s, msg.clone(), mut cmds) }
}

priv fn page() -> Page<Counter, Msg> { open(Counter {}, 320.0, 400.0) }

test "1. a page opens warm: its words are read back in paint order" {
    let p = page()
    let words = texts(p.scene)
    assert words[0] == "Count 0" && words[1] == "Add"
    assert shows(p.scene, "Row 0") && !shows(p.scene, "Count")
    assert shows_from(p.scene, "Row ") >= 3
}

test "2. a control is found by its role and name, and a miss says what is there" {
    let p = page()
    let add = find(p.scene, .Button, "Add") ?? { assert false; return }
    assert add.text() == "button \"Add\" at 0,24 37x24"
    assert find(p.scene, .Button, "Save") is .None
    assert missing(p.scene, .Button, "Save") == "no button named \"Save\"; the frame has \"Add\""
    assert missing(p.scene, .Dialog, "Save") == "no dialog named \"Save\": the frame has no dialog"
    assert all(p.scene, .TextField).len() == 1 && all(p.scene, .Switch)[0].name == "Loud"
    assert describe(p.scene, add.id) == add.text() && describe(p.scene, ui.Id.none()) == "nothing"
}

test "3. a click on a control sends its message once, and the page keeps what was sent" {
    let p = page()
    p.click_on(.Button, "Add")
    assert p.app.state.n == 1 && p.app.sent == [Msg.Add]
    assert shows(p.scene, "Count 1")
    // A press let go away is no click.
    let add = p.get(.Button, "Add")
    p.drag(add.rect.x + 2.0, add.rect.y + 2.0, 300.0, 390.0)
    assert p.app.state.n == 1
    assert !p.click(ui.key("root").child("nowhere"))
}

test "4. time passes without waiting: a timer comes due only once its time has" {
    let p = page()
    p.click_on(.Button, "Add")
    p.advance(400)
    assert !shows(p.scene, "Late")
    p.advance(200)
    assert shows(p.scene, "Late") && p.app.sent == [Msg.Add, Msg.Late]
    assert p.now_ns == 600000000
    assert p.settle(1000)
}

test "5. text is typed into the field with the keyboard, and fill replaces what it holds" {
    let p = page()
    p.fill("Name", "Ada Ł")
    assert p.app.state.name == "Ada Ł"
    assert p.get(.TextField, "Name").value == "Ada Ł"
    p.fill("Name", "Bo")
    assert p.app.state.name == "Bo"
    p.key(.Backspace)
    assert p.app.state.name == "B"
}

test "6. Tab and Shift-Tab walk the stops in the order drawn, and wrap" {
    let p = page()
    let order = [s.0 for s in stops(p.scene)]
    assert order.len() == 3
    for want in order {
        p.tab()
        assert p.scene.focused() == want
    }
    p.tab()
    assert p.scene.focused() == order[0]
    p.back_tab()
    assert p.scene.focused() == order[2]
    assert describe(p.scene, p.scene.focused()) == "switch \"Loud\" at 0,98 44x24"
}

test "7. a key reaches the control with the keyboard: Space flips the switch" {
    let p = page()
    p.focus(p.get(.Switch, "Loud").id)
    p.key(.Space)
    assert p.app.state.on && p.get(.Switch, "Loud").checked()
}

test "8. a wheel scrolls the view under the pointer" {
    let p = page()
    let list = ui.key("root").child("list")
    let r = p.scene.rect_of(list) ?? { assert false; return }
    assert p.scene.scroll_of(list) == 0.0
    p.wheel(r.x + 5.0, r.y + 5.0, 100.0)
    assert p.scene.scroll_of(list) == 100.0
    assert !shows(p.scene, "Row 0")
}

test "9. state changed by hand shows after redraw, and a message sent by hand is handled" {
    let p = page()
    p.app.state.n = 7
    p.redraw()
    assert shows(p.scene, "Count 7")
    p.send(Msg.Add)
    assert shows(p.scene, "Count 8") && p.app.sent == [Msg.Add]
}

test "10. hit says what a press at a point reaches" {
    let p = page()
    let add = p.get(.Button, "Add")
    assert hit(p.scene, add.rect.x + 2.0, add.rect.y + 2.0) == add.id
    assert hit(p.scene, 310.0, 390.0).is_none()
}

test "11. the frame is at hand for what is not wrapped: runs, quads, alpha" {
    let p = page()
    let fb = frame(p.scene)
    assert fb.runs.len() == texts(p.scene).len() && fb.quads.len() > 0
    assert alpha(p.scene, ui.key("root").child("add")) == 1.0
    assert alpha(p.scene, ui.key("root").child("late")) == -1.0
}

test "12. contrast is WCAG's: 21 for black on white, 1 for a colour on itself" {
    assert contrast(0x000000, 0xffffff) > 20.9 && contrast(0x000000, 0xffffff) < 21.1
    assert contrast(0x336699, 0x336699) == 1.0
    assert luminance(0xffffff) > 0.99
}

test "13. a test that keeps its own scene draws and feeds it with a closure and a named function" {
    let s = Counter {}
    let scene = drawn(s, 320.0, 400.0, WARM, |s, mut v| counter(s, mut v))
    let shell = ui.Window.headless(ui.tokens.Theme.Dark)
    let add = find(scene, .Button, "Add") ?? { assert false; return }
    let (x, y) = (add.rect.x + 2.0, add.rect.y + 2.0)
    for ev in [ui.Input.Move { x, y }, ui.Input.Down { x, y }, ui.Input.Up { x, y }] { given(mut scene, mut shell, mut s, ev, |s, mut v| counter(s, mut v), counted) }
    assert s.n == 1 && shows(scene, "Count 1")
    s.n = 5
    scene.invalidate()
    step(mut scene, mut shell, s, WARM, |s, mut v| counter(s, mut v))
    assert shows(scene, "Count 5")
}

test "14. a window resized lays out again" {
    let p = page()
    p.resize(200.0, 400.0)
    assert p.get(.TextField, "Name").rect.w == 200.0
}
```

### 4.2 pkg/probe/model_tests.blood

```blood
namespace probe

// The interaction model on a small view: it holds as written, and each way a view can break it
// is caught by the rule it breaks. Then the cases a careless check would cry wolf on.

/// A way the sample view is broken.
@derive(Copy, Eq, Show)
priv enum Break {
    Nothing,
    /// A box that takes clicks wrapped tight round a button: two stops in one box.
    TwoInOneBox,
    /// A window binding on Tab: the keyboard cannot walk.
    EatsTab,
    /// A click handler that moves the keyboard to another control.
    FocusesOther,
    /// A control that sends as the pointer goes down and drags, not listed as a drag surface.
    ActsOnDown,
}

@derive(Eq, Show) priv enum Tap { A, B, C, Name { text: str }, Dragged, Clear, Next { i: u64 }, Open, Close }
@derive(Eq) priv struct Sample { broken: Break = Break.Nothing, name: str = "", cleared: bool = false, tabs: bool = false, dead: bool = false, quiet: bool = false, open: bool = false }

priv fn renamed(move text: str) -> Tap { Tap.Name { text } }

priv fn tab_id(i: u64) -> ui.Id { ui.key("root").child("tabs").child("t${i}") }

impl ui.App<Tap> for Sample {
    fn draw(s: Sample, mut v: ui.View<Tap>) {
        v.stack("root", ui.Box { h: .Fill }) { mut v =>
            v.col("page", ui.Box { gap: 8.0 }) { mut v =>
                if s.broken == Break.EatsTab { v.key(.Tab, ui.Mods {}, Tap.C) }
                v.button("clear", "Clear", Tap.Clear)
                if !s.cleared {
                    v.field("name", "Name", s.name, ui.FieldSpec {}, renamed)
                    v.button("a", "Alpha", Tap.A)
                    v.button("b", "Beta", Tap.B)
                    v.button("open", "Open", Tap.Open)
                }
                if s.broken == Break.TwoInOneBox {
                    v.col("wrap", ui.Box { w: .Hug }) { mut v => v.button("in", "Inner", Tap.C) }
                    v.on_click(Tap.C)
                }
                if s.broken == Break.ActsOnDown {
                    v.rect("pad", ui.Box { w: .Fixed { pt: 80.0 }, h: .Fixed { pt: 24.0 } })
                    v.on_click(Tap.C)
                    v.on_drag(|_e| .Some(Tap.Dragged))
                }
                if s.dead {
                    v.button("dead", "Dead", Tap.C)
                    v.describe(ui.DISABLED, "")
                }
                if s.quiet {
                    v.rect("rule", ui.Box { h: .Fixed { pt: 6.0 } })
                    v.on_click(Tap.C)
                }
            }
            if s.tabs {
                // A composite whose arrows move the keyboard, as a web tablist's do.
                v.row("tabs", ui.Box { gap: 4.0 }) { mut v =>
                    for i in 0..3u64 {
                        v.button("t${i}", "Tab ${i}", Tap.C)
                        v.on_key(.Right, ui.Mods {}, Tap.Next { i })
                    }
                }
            }
            if s.open {
                v.key(.Escape, ui.Mods {}, Tap.Close)
                prim.catcher(mut v, Tap.Close)
                v.col("panel", ui.Box { w: .Fixed { pt: 200.0 }, gap: 4.0, style: v.style(ui.Style { overlay: true }) }) { mut v =>
                    v.field("find", "Find", "", ui.FieldSpec {}, renamed)
                    v.button("pick", "Pick", Tap.B)
                }
            }
        }
    }
    fn on(mut s: Sample, msg: Tap, mut cmds: ui.Cmds<Tap>) {
        if msg == Tap.A && s.broken == Break.FocusesOther { cmds.focus(ui.key("root").child("page").child("b")) }
        if msg is Tap.Name { text } { s.name = text.clone() }
        if msg == Tap.Clear { s.cleared = true }
        if msg is Tap.Next { i } { cmds.focus(tab_id((i + 1) % 3)) }
        if msg == Tap.Open { s.open = true }
        if msg == Tap.Close { s.open = false }
    }
}

priv fn walked(move s: Sample, m: Model) -> Walked {
    let p = open(move s, 320.0, 300.0)
    p.walk(m)
}

priv fn rules(w: Walked) -> Vec<Rule> {
    let out: Vec<Rule> = []
    for f in w.faults { if !out.any(|r| r == f.rule) { out.push(f.rule) } }
    out
}

test "15. a view that holds has no fault, and the walk says how much it walked" {
    let w = walked(Sample {}, Model {})
    assert w.report() == ""
    assert w.stops == 5 && w.pressed == 4 && w.disabled == 0
}

test "16. two stops in one box are caught as one-stop" {
    let w = walked(Sample { broken: .TwoInOneBox }, Model {})
    assert rules(w) == [Rule.OneStop]
    assert w.faults[0].text() == "one-stop: button \"Inner\" at 0,170 51x24: expected a box of its own; got the box of the stop before it, button with no name at 0,170 51x24"
}

test "17. a view that takes Tab for itself is caught as tab-order, said once" {
    let w = walked(Sample { broken: .EatsTab }, Model {})
    assert rules(w) == [Rule.TabOrder] && w.faults.len() == 1
    assert w.faults[0].text() == "tab-order: button \"Clear\" at 0,0 51x24: expected Tab to reach it after nothing; got Tab moved nothing (the keyboard still on nothing)"
}

test "18. a click that moves the keyboard to another control is caught as press-ring and gives-back" {
    let w = walked(Sample { broken: .FocusesOther }, Model {})
    assert rules(w) == [Rule.PressRing, Rule.GivesBack]
    assert w.faults[0].text() == "press-ring: button \"Alpha\" at 0,74 51x24: expected no ring after a press on it; got the ring on button \"Beta\" at 0,106 44x24"
    assert w.faults[2].text() == "gives-back: button \"Alpha\" at 0,74 51x24: expected the keyboard asked back to text field \"Name\" at 0,32 320x34 after a press on it; got the keyboard left on button \"Beta\" at 0,106 44x24"
}

test "19. a control that sends before a click completes is caught as let-go-away, unless it is listed as a drag surface" {
    let w = walked(Sample { broken: .ActsOnDown }, Model {})
    assert rules(w) == [Rule.LetGoAway]
    assert w.faults[0].got == "3 sent"
    let pad = ui.key("root").child("page").child("pad")
    assert walked(Sample { broken: .ActsOnDown }, Model { drags: [pad] }).report() == ""
}

test "20. no false alarm on a field: Tab reaches it unringed, and a press on it keeps the keyboard there" {
    let p = open(Sample {}, 320.0, 300.0)
    assert p.walk(Model {}).report() == ""
    // The same with the field named as home, as an app names its draft.
    assert p.walk(Model { home: p.get(.TextField, "Name").id }).report() == ""
}

test "21. no false alarm on a composite with roving arrows: a key that moves the keyboard may ring where it lands" {
    let p = open(Sample { tabs: true }, 320.0, 300.0)
    let w = p.walk(Model {})
    assert w.report() == "" && w.stops == 8
    // The arrows do move it, ringed, after a press: what a careless rule would have called a fault.
    let _ = p.click(tab_id(0))
    p.key(.Right)
    assert p.scene.focused() == tab_id(1)
}

test "22. no false alarm on a disabled control: it is no stop, takes no press, and is counted" {
    let p = open(Sample { dead: true }, 320.0, 300.0)
    let dead = p.get(.Button, "Dead")
    assert dead.disabled() && !stops(p.scene).any(|s| s.0 == dead.id)
    let w = p.walk(Model {})
    assert w.report() == "" && w.disabled == 1 && w.stops == 5
}

test "23. a quiet surface is held unringed" {
    let rule = ui.key("root").child("page").child("rule")
    let w = walked(Sample { quiet: true }, Model { quiet: [rule] })
    assert w.report() == "" && w.stops == 6 && w.pressed == 4
}

test "24. a control that acts does not change what the next is held to: the state is put back" {
    let p = open(Sample {}, 320.0, 300.0)
    let w = p.walk(Model {})
    // Clear takes every other control away when pressed; each was still held.
    assert w.report() == "" && w.stops == 5 && w.pressed == 4
    assert !p.app.state.cleared && shows(p.scene, "Alpha")
}

test "25. a layer over the window: its controls are found, a press off it closes it, and it is held within its panel" {
    let p = open(Sample {}, 320.0, 300.0)
    assert find(p.scene, .Button, "Pick") is .None
    p.click_on(.Button, "Open")
    let pick = p.get(.Button, "Pick")
    let panel = ui.key("root").child("panel")
    // What lies under the layer takes no press: the catcher has it.
    let alpha = p.get(.Button, "Alpha")
    assert hit(p.scene, alpha.rect.x + 2.0, alpha.rect.y + 2.0) != alpha.id
    assert hit(p.scene, pick.rect.x + 2.0, pick.rect.y + 2.0) == pick.id
    let w = p.walk(Model { within: panel, home: p.get(.TextField, "Find").id })
    assert w.report() == "" && w.stops == 2 && w.pressed == 1
    assert p.app.state.open
    p.click_at(310.0, 290.0)
    assert !p.app.state.open && find(p.scene, .Button, "Pick") is .None
    p.click_on(.Button, "Open")
    p.key(.Escape)
    assert !p.app.state.open
}

test "27. a walk of some rules holds only those, so a test a rule can run beside the others" {
    let w = walked(Sample { broken: .FocusesOther }, Model { only: [.TabOrder, .TabRing, .LetGoAway] })
    assert w.report() == "" && w.stops == 5 && w.pressed == 0
    assert rules(walked(Sample { broken: .FocusesOther }, Model { only: [.GivesBack] })) == [Rule.GivesBack]
}

test "26. assert_model passes on a view that holds" {
    let p = open(Sample {}, 320.0, 300.0)
    p.assert_model(Model {})
    assert p.model_faults(Model {}).is_empty()
}
```

## 5. Tests and expected results

### 5.1 The package's own (`blood test pkg/probe`: 27 picked, 27 passed)

1. a page opens warm: its words are read back in paint order. Expected: `texts` starts "Count 0", "Add"; `shows` is exact ("Row 0" yes, "Count" no); `shows_from("Row ")` is at least 3.
2. a control is found by its role and name, and a miss says what is there. Expected: `find(.Button,"Add")` is Some with text `button "Add" at 0,24 37x24`; `missing(.Button,"Save")` is `no button named "Save"; the frame has "Add"`; `describe` of none is `nothing`.
3. a click on a control sends its message once, and the page keeps what was sent. Expected: `click_on(.Button,"Add")` makes n 1, `sent == [Msg.Add]`, "Count 1" shows; a drag from Add to a far point leaves n 1; `click` of an id not drawn is false.
4. time passes without waiting: a timer comes due only once its time has. Expected: "Late" (a `Cmds.after` of 500 ms) does not show after `advance(400)` and does after `advance(200)`; `now_ns == 600000000`; `settle(1000)` true. No real sleep.
5. text is typed into the field with the keyboard, and fill replaces what it holds. Expected: `fill("Name","Ada Ł")` leaves that name in the state and in the node's value; a second `fill` replaces it ("Bo"); Backspace leaves "B".
6. Tab and Shift-Tab walk the stops in the order drawn, and wrap. Expected: 3 stops; Tab reaches each in order and wraps to the first; Shift-Tab from the first lands on `switch "Loud" at 0,98 44x24`.
7. a key reaches the control with the keyboard: Space flips the switch. Expected: Space on the focused switch flips it; the node reads `checked()`.
8. a wheel scrolls the view under the pointer. Expected: A wheel of 100 at the list moves `scroll_of` from 0 to 100 and "Row 0" is gone.
9. state changed by hand shows after redraw, and a message sent by hand is handled. Expected: n set to 7 by hand shows "Count 7" after `redraw`; `send(Msg.Add)` shows "Count 8" and `sent == [Msg.Add]`.
10. hit says what a press at a point reaches. Expected: `hit` just inside Add is its id; at 310,390 (empty room) it is none.
11. the frame is at hand for what is not wrapped: runs, quads, alpha. Expected: `frame` has as many runs as `texts` and some quads; `alpha` of Add is 1.0, of an id not drawn -1.0.
12. contrast is WCAG's: 21 for black on white, 1 for a colour on itself. Expected: `contrast(0x000000, 0xffffff)` is 21 within 0.1; a colour on itself 1.0; `luminance(0xffffff)` above 0.99.
13. a test that keeps its own scene draws and feeds it with a closure and a named function. Expected: `drawn` with a closure and `given` with a named `on` click Add (n 1); `step` after `invalidate` shows a hand-changed state.
14. a window resized lays out again. Expected: `resize(200, 400)` lays the field out 200 wide.
15. a view that holds has no fault, and the walk says how much it walked. Expected: report empty; stops 5, pressed 4, disabled 0.
16. two stops in one box are caught as one-stop. Expected: exactly `[OneStop]`, text `one-stop: button "Inner" at 0,170 51x24: expected a box of its own; got the box of the stop before it, button with no name at 0,170 51x24`.
17. a view that takes Tab for itself is caught as tab-order, said once. Expected: exactly one fault, `tab-order: button "Clear" at 0,0 51x24: expected Tab to reach it after nothing; got Tab moved nothing (the keyboard still on nothing)`.
18. a click that moves the keyboard to another control is caught as press-ring and gives-back. Expected: rules `[PressRing, GivesBack]`; first `press-ring: button "Alpha" … got the ring on button "Beta" at 0,106 44x24`; third `gives-back: button "Alpha" … got the keyboard left on button "Beta" …`.
19. a control that sends before a click completes is caught as let-go-away, unless it is listed as a drag surface. Expected: rules `[LetGoAway]`, `got == "3 sent"`; with the pad in `drags` the report is empty.
20. no false alarm on a field: Tab reaches it unringed, and a press on it keeps the keyboard there. Expected: report empty with the field found as home and with it named as home.
21. no false alarm on a composite with roving arrows: a key that moves the keyboard may ring where it lands. Expected: report empty, stops 8; after a click on tab 0, Right moves the keyboard to tab 1.
22. no false alarm on a disabled control: it is no stop, takes no press, and is counted. Expected: the node is `disabled()` and no stop; report empty, disabled 1, stops 5.
23. a quiet surface is held unringed. Expected: report empty, stops 6, pressed 4 (the quiet surface is not pressed for GivesBack).
24. a control that acts does not change what the next is held to: the state is put back. Expected: report empty, stops 5, pressed 4; afterwards `cleared` is false and Alpha shows.
25. a layer over the window: its controls are found, a press off it closes it, and it is held within its panel. Expected: Pick is not found until Open is clicked; `hit` over Alpha is not Alpha, over Pick is Pick; `walk(Model{within: panel, home: Find})` report empty, stops 2, pressed 1, layer still open; a click off it and Escape each close it.
26. assert_model passes on a view that holds. Expected: `assert_model` returns; `model_faults` is empty.
27. a walk of some rules holds only those, so a test a rule can run beside the others. Expected: with `only: [TabOrder, TabRing, LetGoAway]` the FocusesOther view reports nothing and presses 0; with `only: [GivesBack]` exactly `[GivesBack]`.

Box coordinates in the expected texts are those of `ui` 0.0.24's `OutlineText` metrics; if a
later `ui` moves them, the texts in tests 2, 16, 17 and 18 are updated from the failure's own
output, the rules asserted beside them stay.

### 5.2 One real test of this repository rewritten: model_tests.blood

Run in a scratch copy of this worktree with `pkg/probe` replaced by section 3.
Before: 187 lines, 6 tests, 17.8 s. After: **63 lines, the same 6 tests by the same names, all
pass, 13.4 s** (slowest 8.9 s; one test holding all rules at once ran past the 30 s case limit,
which is why `Model.only` exists and the six stay six).

```blood
namespace final

// The web's interaction model held over every interactive component of the kit at once: the
// gallery (view/gallery.blood, every control of which sends `Msg.Home`), drawn headless and
// walked by `probe` as a person with a keyboard and a pointer would (`probe.Page.walk`, a test a
// rule so they run side by side). Each of its Tab stops is reached by Tab, in the order it is
// drawn, once; is ringed when the keyboard brought focus there and not after a press, nor after a
// key pressed then (`prim.Focus`); takes no click from a release away from it; and is told of its
// blur when it leaves the window with focus on it. Nothing disabled is a stop or takes a press.
// A new component is in the gallery, so it is held to all of this with no new test.

@derive(Copy, Eq) priv struct Shown {}

impl ui.App<Msg> for Shown {
    fn draw(_s: Shown, mut v: ui.View<Msg>) { gallery(mut v, Theme.dark()) }
    fn on(mut _s: Shown, _msg: Msg, mut _cmds: ui.Cmds<Msg>) {}
}

/// The fewest Tab stops the gallery has: its buttons, chips, fields, rows, tabs, asks and bars.
priv const MODEL_STOPS_LEAST: u64 = 60

/// The gallery, tall enough to lay every component out at once, walked for `only` these rules:
/// what did not hold, with more than a few stops walked (so the walk is not walking nothing).
priv fn walked(only: Vec<probe.Rule>) -> probe.Walked {
    let p = probe.open(Shown {}, 900.0, 4000.0)
    // The image viewer's surface pans and grabs as the pointer drags (`ViewerAct`), from its bar's
    // buttons too, and a sound's row seeks as the pointer presses and drags along its scrubber: a
    // drag there is the surface's, not a click.
    let column = ui.key("gallery").child("page").child("center").child("column")
    let drags: Vec<ui.Id> = [column.child("viewers").child("viewer").index(0).child("view"), column.child("viewers").child("viewer").index(1).child("view"), column.child("sound"), column.child("playing")]
    for d in drags { assert p.scene.rect_of(d) is .Some(_) }
    let w = p.walk(probe.Model { drags, only: only.clone() })
    assert w.stops >= MODEL_STOPS_LEAST
    w
}

test "every control of the kit is reached by Tab, once, in the order it is drawn, and ringed for it but for a field" {
    assert walked([.OneStop, .TabOrder, .TabRing]).report() == ""
}

test "a press rings nothing, and no key pressed after it brings a ring" {
    assert walked([.PressRing]).report() == ""
}

test "a press on any control acts and gives the keyboard back to where typing was, unringed" {
    let w = walked([.GivesBack])
    assert w.report() == "" && w.pressed >= MODEL_STOPS_LEAST / 2
}

test "a press released away from a control sends nothing, but a drag on a surface that pans" {
    assert walked([.LetGoAway]).report() == ""
}

test "focus on any control that leaves the window is told as its blur, once" {
    assert walked([.Blur]).report() == ""
}

test "nothing disabled is a Tab stop or takes a press" {
    let w = walked([.Disabled])
    // The gallery's disabled buttons, a chip that is a label and a row that cannot be taken.
    assert w.report() == "" && w.disabled >= 4
}
```

28. Each of the six passes on the gallery as it is.
29. Forgetting `column.child("sound")` in `drags` fails "a press released away…" with
    `let-go-away: button "Position" at 114,2004 365x12: expected nothing sent by the pointer coming to it, pressing and letting go away from it; got 3 sent`
    (run and seen).
30. `kit/kit_tests.blood`'s `kit_drawn` replaced by `probe.drawn` + `probe.frame` (section 9.2):
    its 23 tests pass unchanged.

### 5.3 The rules a view cannot break, proved by breaking prim (scratch copy, restored)

31. `Focus.sync` rings text: test 15 fails with a tab-ring fault on the field.
32. `Moved.gone` always false: blur faults on every stop.
33. A ring kept after a press: press-ring faults.
34. Never asking the keyboard back: gives-back faults.

The implementer need not repeat 31 to 34; they are the evidence that TabRing, Blur, PressRing
and GivesBack are live.

## 6. Traps of the compiler (Blood 0.0.24)

1. `@derive(Clone)` is refused: non-linear types are Clone already. `@derive(Copy)` is wanted by
   lint on a struct of only copying values (`Blank`).
2. A `fn(...)` type cannot capture and cannot write `from {}`; calling a stored one inside a
   trait method says "keeps a borrow in param 1". Do not store draw or update functions.
3. A closure passed as `on` to `Scene.input_with` is refused when the scene is a parameter or a
   field (`view_escapes`), and a closure that writes a caller's local is refused by the callee's
   `from` ceiling. Only a named non-generic fn, or a parameter declared with the same `from`, goes
   through.
4. In `impl ui.App`'s `on` (declared `from {}`), `a.sent.push(msg.clone())` is refused ("keeps a
   borrow in param 0", reported at the *last* expression of the body). Bind first:
   `let m: Msg = msg.clone(); a.sent.push(move m)`, with `Msg: std.Clone + std.Storable`.
5. `ui.dispatch` takes the message by read: `move msg` at the call is a `convention_mismatch`.
6. A read parameter cannot be moved into a struct literal (`Model { only }`): `only.clone()`.
   A struct field of `Vec<T>` does not take an array literal bound to a `let` without a type:
   write `let drags: Vec<ui.Id> = […]`.
7. `for n in vec { return .Some(n) }` is a view that escapes: `n.clone()`.
8. `ch.to_u32()` on an element of `chars()` is refused: `ch.to_i32().to_u32()`.
   `std.Clone.clone(x)` does not exist: `x.clone()`. `Vec<str>` has no `join`. `Cmds.after`
   takes `std.time.Duration { ns }`. `ui.View` has no `button_ix`: key by `"t${i}"`.
9. `dbg(x)` as a test's last statement must be `let _ = dbg(x)`.
10. `fail_msg` needs `std.test.Asserts`; a function that calls it says
    `needs { std.test.Asserts }`, which a `test` provides. It ends the test at once, so
    `assert_model` collects every fault into one message first.
11. `ui.engine.InputDriver` and `dispatch_prepare/commit` are private to `ui`: the input loop
    cannot be re-made outside it. Everything goes through `Scene.input` / `Scene.step`.
12. A native test case is stopped at 30 s: one walk of all rules over the 60-stop gallery does
    not fit; `Model.only` splits it.
13. `blood test <file> -k` prints its report twice with `--show-output`; read the first half.

## 7. Deliberately left out

- **Host events** (`ui.WindowHost`, `route_event_with`, click counts for double and triple
  clicks, AppKit key routing): view_tests' `host`, `keyed`, `click_on` stay the app's.
- **The app's own root wiring** (its ring drawing, its layers table): probe checks the model on
  the view through `prim`, not that an app called `prim` in its loop.
- **Themes**: pages open dark. A light page is `probe.drawn` with the test's own shell.
- **Name matching** other than exact; queries by test id (a `ui.Id` is that already:
  `p.click(id)`).
- **Snapshot or pixel comparison, screenshots.**
- **IME preedit, pan and voice wrappers**: `p.give(ev)` takes any `ui.Input`.
- **Separate public functions per rule**: `Model.only` does it.
- **Async data and jobs** (`flow`): probe may not name `flow` (PLAN's layer row). A test changes
  `p.app.state` and calls `redraw`.
- **A Rule for hover-only controls** (`shown_on_hover` needing a focus condition): it is a
  source rule of design_tests, not a behaviour a frame shows.

## 8. README text (pkg/probe/README.md)

The sample below is `demo/counter_tests.blood` of the scratch workspace; it compiles and its two
tests pass against a package whose deps are `probe` and `ui`.

````markdown
# probe

Tests for Blood `ui` views, written the way a person uses them: draw a view with no window,
find a control by its role and name, click, type, press Tab, let time pass, and hold the whole
view to the web's interaction model with one line.

    Dep { name: "probe" }

## A test

```blood
namespace myapp

@derive(Eq, Show) pub enum Msg { Add, Name { text: str } }
@derive(Eq) pub struct Counter { n: u64 = 0, name: str = "" }

fn named(move text: str) -> Msg { Msg.Name { text } }

fn draw(s: Counter, mut v: ui.View<Msg>) {
    v.col("root", ui.Box { gap: 8.0 }) { mut v =>
        v.text("count", "Count ${s.n}", ui.StyleId.none())
        v.button("add", "Add", Msg.Add)
        v.field("name", "Name", s.name, ui.FieldSpec {}, named)
    }
}

fn on(mut s: Counter, move msg: Msg, mut _cmds: ui.Cmds<Msg>) {
    match move msg {
        Msg.Add => s.n += 1
        Msg.Name { text } => s.name = text
    }
}

// The two functions the app gives `ui.app.run`, as the trait `probe` (and `ui`'s web and iOS
// surfaces) take them.
impl ui.App<Msg> for Counter {
    fn draw(s: Counter, mut v: ui.View<Msg>) { draw(s, mut v) }
    fn on(mut s: Counter, msg: Msg, mut cmds: ui.Cmds<Msg>) { on(mut s, msg.clone(), mut cmds) }
}

test "Add counts, and the field takes what is typed" {
    let p = probe.open(Counter {}, 320.0, 200.0)
    p.click_on(.Button, "Add")
    assert probe.shows(p.scene, "Count 1")
    assert p.app.sent == [Msg.Add]
    p.fill("Name", "Ada")
    assert p.app.state.name == "Ada"
}

test "the view behaves as a web page would" {
    let p = probe.open(Counter {}, 320.0, 200.0)
    p.assert_model(probe.Model {})
}
```

`probe.open` takes any `ui.App`. If your app hands `ui.app.run` two functions, the four-line
`impl` above is all a test needs.

## What a page does

| Do | With |
| --- | --- |
| click, by name or id or point | `p.click_on(.Button, "Save")`, `p.click(id)`, `p.click_at(x, y)` |
| press and let go elsewhere | `p.drag(x, y, to_x, to_y)` |
| type | `p.fill("Name", "Ada")`, `p.write("text")`, `p.key(.Enter)`, `p.chord(.Char { ch: 's' }, ui.Mods { cmd: true })` |
| move the keyboard | `p.tab()`, `p.back_tab()`, `p.focus(id)` |
| scroll, resize | `p.wheel(x, y, dy)`, `p.resize(w, h)` |
| let time pass, with no sleeping | `p.advance(500)`, `p.settle(2000)` |
| change state by hand | `p.app.state.n = 3; p.redraw()`, `p.send(msg)` |

| Read | With |
| --- | --- |
| the state, and every message sent | `p.app.state`, `p.app.sent` |
| a control | `p.get(.Button, "Save")` (fails saying which names there are), `probe.find(p.scene, …)` |
| words | `probe.shows(p.scene, "Saved")`, `probe.texts(p.scene)` |
| what a press would reach | `probe.hit(p.scene, x, y)` |
| the Tab stops | `probe.stops(p.scene)` |
| ink | `probe.alpha(p.scene, id)`, `probe.contrast(0x000000, 0xffffff)`, `probe.frame(p.scene)` for runs and quads |

Everything else is `p.scene`, a plain `ui.Scene`.

## The interaction model

`p.assert_model(probe.Model {})` walks the view as a person with a keyboard and a pointer and
fails with a line for each thing a web page would not do:

    press-ring: button "Alpha" at 0,74 51x24: expected no ring after a press on it; got the ring on button "Beta" at 0,106 44x24

The rules: a control is one Tab stop; Tab reaches each once, in order; what Tab reaches is
ringed, except text; a press rings nothing, nor a key after it; a press on a control gives the
keyboard back to where typing was; a press let go away sends nothing; focus that leaves the
window is told as a blur; nothing disabled is a stop or takes a press.

Tell it what the frame cannot: `home` (where typing lives; else the first field), `drags`
(surfaces a drag belongs to), `quiet` (stops never ringed), `within` (an open layer's panel),
`only` (some rules, for a test a rule). `p.walk(m)` returns the faults and how much was walked.
The walk needs your state to be `Eq`: it puts the state back after a control that acts.

## Tests that keep their own scene

`probe.drawn(state, w, h, probe.WARM, |s, mut v| draw(s, mut v))` returns a scene;
`probe.given(mut scene, mut shell, mut state, ev, draw, on)` gives it one input (`on` a named
function). The readers above take that scene too.
````

## 9. Replacing the existing helpers (W2, W3)

Every assertion that exists today is kept; the right column says where it lives after.

### 9.1 model_tests.blood (W2): whole file as in 5.2

| Today | After | Assertions kept |
| --- | --- | --- |
| `Shown`, `shown_page`, `shown_heard` | `Shown {}` + `impl ui.App<Msg>` | same view, messages still ignored |
| `walked()` (64 nodes, 900 x 4000, Instant, 2 frames) | `probe.open(Shown {}, 900.0, 4000.0)` | same size, Instant, 2 frames |
| `kind_here`, `given`, `press_at` | inside `Page.walk` | Text by `field_route`; Move, Down, Move, Up |
| `stops_of`: `>= MODEL_STOPS_LEAST`, no two equal boxes in a row | `w.stops >= MODEL_STOPS_LEAST` in `walked`; `Rule.OneStop` | both |
| Tab test: each Tab lands on the next stop, `moved` Some, ring by kind | `[.OneStop, .TabOrder, .TabRing]` | all three |
| press test: no ring after press, after `.Right`, with `key = false` | `[.PressRing]` | all three (the `.Right` case now allows a ring only where the keyboard moved) |
| gives-back test: ask == home, focus lands, no ring, no second ask, `pressed >= LEAST / 2` | `[.GivesBack]`, `w.pressed >= MODEL_STOPS_LEAST / 2` | all |
| let-go test: nothing sent, pans exempt, the pans exist | `[.LetGoAway]`, `drags`, `rect_of(d) is .Some` | all; the away point is the far corner (890,3990 for every stop here, as today) |
| blur test: `Moved{from,to:none,gone:true,came:Keys}`, told once | `[.Blur]` | both |
| disabled test: not a stop, press leaves focus, sends nothing unless a stop is over it, `off.len() >= 4` | `[.Disabled]`, `w.disabled >= 4` | all |

### 9.2 kit/kit_tests.blood (W2)

`kit_drawn` becomes (compiled; its 23 tests pass):

```blood
priv fn kit_drawn(c: Worst) -> (ui.Scene<Probe>, ui.engine.FrameBuffers) {
    let scene = probe.drawn(c, c.w + 40.0, 1400.0, probe.WARM, |c, mut v| worst(c, mut v))
    let fb = probe.frame(scene)
    (scene, fb)
}
```

The three tests that make their own `ui.Scene.new` + `step_outline_with` (lines 350, 388, 426)
call `prim.sync_scrolls` between frames; they become `probe.drawn(s, w, h, 1, draw)` then
`probe.step(mut scene, mut sh, s, probe.WARM, draw)` only if they also keep the shell, so the
simplest faithful change is: keep `let sh = ui.Window.headless(…)`, replace each
`for _ in 0..2u64 { let _ = scene.step_outline_with(…) }` with `probe.step(mut scene, mut sh, s, 2, draw)`.
Their asserts are untouched. (`step_outline_with(a, sh, ui.OutlineText {}, draw)` and
`step_with(a, sh, ui.OutlineText {}, draw)` are the same call.)

### 9.3 view/view_tests.blood helpers (W3; signatures kept so no call site changes)

| Helper today | Body after | Note |
| --- | --- | --- |
| `drawn(a, w) -> (scene, fb)` (860 high, 2 frames) | `let scene = probe.drawn(a, w, 860.0, 2, \|a, mut v\| draw(a, mut v)); (scene, probe.frame(scene))` | if the app's draw needs its own shell state, keep the body and use only `probe.frame` |
| `drawn_in(a, w, h)` (3 frames) | the same with `h` and `3` | |
| `settle(scene, sh, a)` (2 frames) | `probe.step(mut scene, mut sh, a, 2, draw)` | |
| `frame(w, a, sh, at)` (Tick, then step) | `probe.given(…, .Tick { now_ns: at }, draw, on)` | `on` is the app's named update wrapper |
| `tap(scene, sh, a, x, y)` (Down, Up, settle) | two `probe.given` (`.Down`, `.Up`) then `probe.step(…, 2, …)` | no Move first, as today |
| `alpha_of(scene, id)` | `probe.alpha(scene, id)` | -1 when not shown, as today |
| `shows_text(scene, s)` | `probe.shows(scene, s)` | |
| `shows_text_from(scene, s, from)` | `probe.shows_from(scene, s, from)` | |
| `texts_from(scene, …)` | `probe.texts(scene)` filtered as today | |
| `contrast_of`, `luminance_of` | `probe.contrast`, `probe.luminance` | same formula (WCAG), colours as 0xRRGGBB; keep the app wrapper if it takes a theme colour type |
| `within(r, o)` | `probe.within(r, o)` | |
| `on` (update wrapper), `settle_sel`, `moved`, `path_of` | stay | they know `App` |
| `host`, `keyed`, `click_on` | stay | host events and the app's `focus_rests` (section 7) |

Rule for W3: replace a helper's *body*, keep its name and signature, run `blood test`; delete
the wrapper only where every call site reads as well with the `probe.` name. 9.3 was not
compiled (only 9.1 and 9.2 were); if a body is refused by trap 3, the helper keeps its body and
uses probe only for the readers.

copying_tests.blood and pkg/prim's tests keep their own scenes; they may use `probe.stops`,
`probe.hit` and `probe.given`, and nothing requires it. prim's tests must not: prim does not
depend on probe.

## 10. Tasks for the implementer, in order

W1 (only `pkg/probe/**`):

1. Keep the scaffold's `pkg/probe/package.blood` (deps `prim` path `../prim`, `ui` with
   `allow_ffi` and the `blood_ui_live_relayout_cb` callback). Delete the scaffold's
   `probe.blood` and its test: `texts` is in read.blood.
2. Write `page.blood`, `read.blood`, `scene.blood`, `model.blood` exactly as section 3.
3. Write `probe_tests.blood` and `model_tests.blood` exactly as section 4.
4. `blood test pkg/probe`: 27 passed. If only box coordinates in tests 2, 16, 17, 18 differ,
   take them from the failure output; anything else is a real difference, stop and report.
5. Write `pkg/probe/README.md` from section 8.
6. Add probe's row to `layers_tests.blood` only if direction E has not (forbids `final`, `flag`,
   `flow`); make sure `pkg/check.sh` picks the package up (it globs `pkg/*`).
7. Gate: `blood check`, `blood lint` (no line naming probe), `blood test pkg/probe`,
   `sh pkg/check.sh`.

W2 (after W1 is merged; `model_tests.blood`, `kit/kit_tests.blood`):

8. Add `Dep { name: "probe" }` to the root `package.blood` (tests only use it; the headless
   build never copies test files).
9. Replace `model_tests.blood` with section 5.2. `blood test model_tests.blood`: 6 passed.
   Then remove `column.child("sound")` from `drags`, see test 29's failure, put it back.
10. Change `kit_drawn` and the three loops as 9.2. `blood test kit/kit_tests.blood`: 23 passed.
11. When C's `prim.Root` is merged: change `turn` and `fresh` as 1.9, pass `m.quiet` to the root
    as C names it, delete `kind_here` if the root finds text itself, rerun 4 and 9.

W3:

12. view_tests helpers as 9.3, one helper a commit-sized step, `blood test` after each.
13. Update AGENTS.md's "Focus and keys" sentence on `model_tests.blood` to say it walks the
    gallery through `probe`, and the Layers section to list `probe`.
