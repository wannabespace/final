# The toolkit: plan

Written by the lead architect on 2026-12-27, on branch `toolkit` (cut from `main` at `abd4a0c`),
Blood 0.0.24. Analysis and plan only: no code was changed. Every signature below was compiled, or
follows a prototype or an existing function that was; the prototypes are in the appendix, since the
scratch folder they ran in does not last.

Working name of the open-source project: **bloodkit** (see 3.1: it is taken, the owner must choose).

**What came of it** (added after REVIEW.md; the rest is the plan as it was written). The packages,
the kit's base set, the example app and the scripts are built and tested. Final stands on less of
them than section 4 and part F say: `prim.Root.frame` owns its focus, scrolls, selection and caret;
`route.History` holds its one open panel, never deeper than one; `rx.Stamp` makes the revisions of
its memoised turns and nothing else of `rx` is in it; `flow`, `edit` and the older parts of `prim` and
the kit it used before. It uses nothing of `snap`, `Resource.due`, `FrameOut.due` or `cursor`, the
root's tooltips and toasts, `prim.root` or `prim.over` (why: `catcher` in view/lists.blood), nor of
the kit's base set outside the gallery. AGENTS.md, Layers, keeps this list. Packages kept their
short names (`rx`, not `bloodkit.rx`), and the kit is still `kit/`, which `pkg/split.sh` copies.
Blood's own list was tried for the kit's `virtual_list` and not taken: kit/list.blood says why.
The name and the `OWNER` in the addresses are the owner's to fill in.

## 1. What was found

### 1.1 What Blood 0.0.24 already gives (and so we do not build)

| Need | Blood has | Verdict |
|---|---|---|
| Views, layout, text, input, focus, a11y, motion, overlay nodes | `ui` (`View`, `Scene`, `Cmds`, `Style.overlay`, `fade_enter`, `v.spring`), `motion` | Use as is. |
| Memoised subtrees | `v.col_rev(key, rev, box)` / `row_rev` | The memo exists; what is missing is a safe way to make `rev` (rx). |
| Virtual list | `v.list` + `ui.VList` | Exists, but `ui`'s README: using `v.list` "rebuilds the whole frame on every resize". The transcript needs live resize, so `prim.Sizes`/`prim.shown` stay. |
| Ready-made controls | `ui.kit` (accordion, button, checkbox, dialog, drawer, menu, popover, select, slider, tabs, toast, tooltip, …) with `MenuState`, `PopoverState`, `TooltipState`, `ToastQueue` | A fixed look, themed only `.Dark`/`.Light`. The app uses none of it (0 uses of `ui.kit.`). Our kit stays the copy-in look; the lead of C reads `ui.kit`'s state machines (`MenuState.move_next`, `typeahead`) before adding list behaviour to `prim`. |
| Browser-like behaviour (blur on unmount, focus-visible per node, a control that takes clicks without focus, text selection across nodes) | not in `ui` | This is what `prim` exists for, and stays there (2.5). |
| Typed, escaped HTML | `html` (`html"..."` templates, `Buffer`, `Tag`, `Attrs`, `Css`, `Url`, combinators `each`/`when`/`join`) | A function that returns `html.Html` already is a server-side component. We add no HTML builder. |
| HTTP server, routing of requests, SSE, WebSockets | `http` | Use as is for serving. Its router matches requests to handlers; it is not an app's navigation state. |
| Markdown to HTML | `md` | Use as is. |
| A `ui` app in a browser | `ui.web` (WebAssembly, canvas renderer, a11y projection, DOM editor bridge) | This is the interactive web path. We do not build hydration. |
| Background work to the UI thread | `ui.inbox` | `flow.Jobs` covers child processes; leave. |
| Retry and repeat policies | `schedule` | A driver of policies with jitter; not "is this value stale". `flow.Resource` gains one method instead. |
| Bounded caches | `cache` (LRU, TinyLFU) | Use it if a cache is ever needed; we build none. |
| Fuzzy matching, diffs, git, file watching, config, kv | `fuzzy`, `diff`, `git`, `watch`, `config`, `kv` | Not duplicated. (`lib/diff.blood` draws a diff fence; it computes none.) |
| Headless UI tests | `ui.Scene`, `ui.Window.headless`, `ui.FakeShell`, `ui.OutlineText`, `Scene.input_with` | The raw parts. What is missing is the harness over them (`probe`). |
| Property tests | `verify` | Use in package tests where it pays (route patterns, rx). |

### 1.2 What this repository already has

- `pkg/flow` (no deps): `Resource`/`Phase`/`suspense_phase`, `Jobs`, `Kept`, `Beats`. Already a wanted piece (async data, persistence, stepped motion).
- `pkg/edit` (over `ui.doc`): the editor's model. Already a wanted piece.
- `pkg/prim` (over `ui`, `edit`): focus, layers and dismissal, selection, scrolling, windowed sizes, tiles, strips, pans, zoom, ellipsis, packing, dither, field presses, the editor's view. This is the ui-sdk counterpart, and the "feels like HTML" behaviour is part of it, not a library beside it.
- `kit/` (namespace `final`, copy-in): the shadcn counterpart, with `pkg/check.sh` already proving it builds in another namespace.
- `lib/`: plain libraries (Markdown blocks, terminal text, paths, QR, …). Not toolkit; stays.
- The app: root files, `view/`, `server/`, `term/`. 3.1 MB of source, 1055 tests.

### 1.3 Where the app is fragile (evidence)

1. **Overlays are booleans with a hand-kept exclusion ladder.** `App` holds `picking`, `placing`, `choosing`, `arranging`, `timing`, `foldering`, `kidding`, `weighing`, `naming`, `branching`, `for_bot`, `where_at_chip`, `at_gear`, `model_tiled`, `model_all`, `peek`, plus `tidy.open`, `settings.open`, `agents.open`, `phones.open`, `machines.open` (about 230 reads outside tests, 170 in tests, 89 of the `.open` ones). `update` (update.blood 288 to 364) opens with twenty lines of the form "unless `msg` is one of these twelve variants, `a.x = false`", one per overlay, and `App.layers` (view/lists.blood 20 to 41) rebuilds the stack from the same booleans. A new message or overlay must be added to every list by hand.
2. **`final.run` (main.blood 759 to 1651) is one function of cyclomatic complexity 342**, and `final.update` is 363 (`blood map --hotspots`). `run` polls about twenty one-shot mailboxes on `App` each turn (`copy`, `open`, `url`, `open_path`, `kill`, `terminal`, `switch`, `browsing`, `attaching`, `pruning`, `fence`, `diagram`, `picture_do`, `audio_ask`, `listing`, `yours_due`, `making_tree`, `projects_changed`, …: twelve fields are documented "for the window loop").
3. **The browser-like behaviour is connected by hand in six places.** The primitives are right, but the app must call each one, in order, after every frame: `prim.sync_scroll` (main.blood 50, 109), `prim.sync_scrolls` (113), `a.sel.find` (127), `a.focus.sync(scene, a.active, kind, a.scopes())` (195), `a.field_press.sync` (675), the caret's blink (1293), `clear_elsewhere`/`press_clears` (copying.blood 37 to 53, called at main.blood 1307), `prim.pin_end` (75, 328); and in `draw`, `prim.dismiss(a.layers())` for Escape (keys.blood 168) and `prim.catcher` (view/lists.blood 51). Another app would have to rediscover that list; a missed call is a missed blur.
4. **Memo keys are hand-written hashes.** `stamp` in view/transcript.blood (81 on) mixes by hand everything a turn's draw reads (`copied`, `thumbs.len()`, `pictures_stamp()`, `pans.stamp()`, `dark`, `paths_gen`, `focus_bits`, `pressed_bits`, the selection, the choices…) into the `rev` of `col_rev`. A read that is not mixed in is a stale transcript; hand-kept counters (`paths_gen`, `pictures_gen`) exist only to feed it.
5. **Ask-again timers are repeated state machines**: `listed_at`/`listed_tried` (facts), `models_asked`, `hosts_asked`, `files_at`, `ahead_at`/`ahead_next`, the storage and versions intervals, each a pair of `i64` and a constant, each with its own "due" test.
6. **`App` is one struct of about 330 fields** (app.blood 5 to 578), half of them the items above.
7. **Churn**: in the last six weeks `main.blood` changed in 77 of 129 commits, `app.blood` 76, `update.blood` 57, `view/view_tests.blood` 55, `debug.blood` 52, `view/sidebar.blood` 47, `view/composer.blood` 46; several commits are titled as fixes of first frames, focus and lists ("A chat is never presented with its transcript clear", "Nothing jumps", "Focus the way a browser has it").
8. **Tests re-make the same harness**: `view/view_tests.blood` (203 KB) has `drawn`, `drawn_in`, `settle`, `tap`, `click_on`, `host`, `keyed`, `shows_text`, `texts_from`, `alpha_of`, `contrast_of`; `model_tests.blood` has `walked`, `given`, `press_at`, `stops_of`; `kit/kit_tests.blood` has `kit_drawn`. All are generic over the app's state and message.

### 1.4 What the language allows (proved)

- **A stored closure cannot capture** ("A stored closure (`fn(T) -> R`) can't capture", `blood guide language`), there is no `dyn`, and no implicit sharing. So Solid's shape (a signal keeps a list of subscriber closures and runs them on write) cannot be written. What can: **pull-based reactivity by revision**. A `Reactor` holds one revision per signal; a memo or effect is handed its closure at the call (`memo.get(mut rx) { mut rx => … }`), records which signals the closure read, and runs again only when one of their revisions moved. Reads are tracked automatically; nothing is subscribed. Compiled and tested (appendix A): 3 tests pass.
- **A closure captures its whole root place, not a field path.** The compiler's own words, for `s.full.get(mut s.rx) { mut rx => s.first.get(mut rx) }`:
  "[access] rejected call_aliases: call mutably borrows `s` while another argument also uses it … hoist one argument into a `let` before the call".
  So sources, derived values and the reactor must be **separate places at the call**: `derive(a.src, mut a.derived, mut a.rx)` compiles (sibling fields may be lent apart), and inside it the memo's closure reads `src`. A memo read inside another memo is recorded by id (`rx.read(full_id)`), since the first memo's place is being written.
- **`draw` gets its state read-only**, so memos and effects run on the update side (after `update`, or in the window loop); `draw` reads signals with `peek` and builds a `col_rev` revision with `rx.stamp([ids])`. Automatic tracking inside `draw` is not possible: `col_rev` needs its `rev` before its body runs. The same fact bounds the primitives: one that must remember something between frames needs a call outside `draw` (2.5).
- **Typed routes** work: an app enum with fields is the route, a trait with a static function (`fn parse(path: str) -> Option<Self>`) gives parsing, `History<R>` gives back and forward, and a guard is a closure passed at the call. One trap: with two bounds on `R`, `R.parse(…)` is refused ("has multiple bounds … qualify the call with the trait name"); `Route.parse<R>(path)` compiles. Compiled and tested (appendix B): 2 tests pass.
- **A `ui` view renders to static HTML**: a headless `ui.Scene` stepped with `ui.OutlineText`, encoded with `ui.engine.encode_gpu` into `FrameBuffers`, gives every quad (rect, fill, radii) and every text run (rect, size, colour, bytes); written through `html.Buffer` it is a page of positioned boxes and escaped text. Compiled and tested (appendix C): 1 test passes, the output starts `<!DOCTYPE html><title>Counter</title><div style="position:relative;overflow:hidden;width:320.00px;height:160.00px;">`.
- **Packaging**: a package's name may be dotted (`bloodkit.rx`) while its namespace stays short (`rx`): proved. One Git repository with several packages works with `Dep { source: .Git { url, rev, path } }`; **one dependency on an umbrella package brings every package in, and their names are usable by the consumer** (appendix D). A second `workspace.blood` inside `pkg/` **breaks the root workspace** (proved), so the standalone workspace file is written at split time, as `pkg/check.sh` does today.

**Unproven** (each is the first task of the direction named): `prim.Root` as one call that owns the six syncs (C; its parts are compiled, their union is not); a struct holding linear child-process vectors, to split `run` (F); the umbrella bringing in a package that needs `allow_ffi` (`ui`) through a consumer's `Grant` (E); forwarding `draw` and `on` through a helper, for `probe` (D); canvas strokes, icons, images and clips in the HTML snapshot (B).

## 2. The layers

Lowest first. A package names nothing above it; `layers_tests.blood` gets a row for each.

| # | Folder | Package name | Namespace | May depend on | Purpose | Web counterpart |
|---|---|---|---|---|---|---|
| 1 | `pkg/rx` | `bloodkit.rx` | `rx` | `std` | signals, memos, effects, stamps | Solid's core |
| 2 | `pkg/route` | `bloodkit.route` | `route` | `std` | path patterns, typed routes, history, guards | TanStack Router |
| 3 | `pkg/flow` | `bloodkit.flow` | `flow` | `std` | resources and suspense, jobs, kept files, beats | Solid's resources, TanStack Query's freshness |
| 4 | `pkg/edit` | `bloodkit.edit` | `edit` | `ui.doc` | the editor's model | a headless editor |
| 5 | `pkg/prim` | `bloodkit.prim` | `prim` | `ui`, `edit` | behaviour with no look, **browser-like by default**: focus and focus-visible, returning focus, layers and dismissal, text selection, carets, field presses, roving arrows, pointer shapes, scrolling | ui-sdk / headless primitives, and what a browser does for them |
| 6 | `pkg/probe` | `bloodkit.probe` | `probe` | `ui`, `prim` | the headless test harness; holds any view to `prim`'s interaction model | Testing Library |
| 7 | `pkg/snap` | `bloodkit.snap` | `snap` | `ui`, `html`, `route` | a view as a static HTML page; a site written from routes | SSR / SSG |
| 8 | `kit/` (later `pkg/kit`) | none: copied in | the app's | `ui`, `motion`, `flow`, `prim`, `edit` | the look; its components get their behaviour from `prim` | shadcn/ui |
| 9 | `pkg/all` | `bloodkit` | `bloodkit` | 1 to 7 | the umbrella: one dependency | a meta package |

There is no "HTML feel" package, by the owner's decision: that behaviour is `prim`'s, on by default.

Not layers, and why: **forms and validation** (the app has three one-line fields and a native key sheet; `ui.FieldSpec` covers them), **tables** (`lib/table.blood` and the kit's `table_sheet` suffice; the 65-line sort in `table_view.blood` stays app code), **commands and shortcuts** (`shortcuts(a)` in keys.blood is already one table feeding menus, hints, context menus and the / list; it is bound to `App` and `Region`, and a generic copy would be an abstraction with one user), **theming** (the kit's `theme.blood`), **an effects type** (a `Vec` of an app enum suffices; F2), **a cache** (Blood's `cache`).

### 2.1 rx (new)

Reuses nothing but `std`. Closest in Blood: `col_rev`'s `rev` (the consumer of a revision, not a source of one). Appendix A is the compiled prototype; the API:

```blood
namespace rx
pub struct Reactor { … }
pub struct Signal<T: Discard> { id: u64, value: T }
pub fn Reactor.signal<T>(mut r: Reactor, move value: T) -> Signal<T>
pub fn Signal.get<T: std.Clone>(s: Signal<T>, mut r: Reactor) -> T      // tracked read
pub fn Signal.peek<T>(s: Signal<T>) -> view T from { s }                // untracked, for draw
pub fn Signal.rev<T>(s: Signal<T>, r: Reactor) -> u64
pub fn Signal.set<T: std.Eq>(mut s: Signal<T>, mut r: Reactor, move value: T) -> bool  // equal: no change
pub fn Signal.update<T>(mut s: Signal<T>, mut r: Reactor, f: (mut T) -> ())
pub struct Memo<T: Discard> { id: u64, … }
pub fn Reactor.memo<T>(mut r: Reactor) -> Memo<T>
pub fn Memo.get<T: std.Clone + std.Eq>(mut m: Memo<T>, mut r: Reactor, f: (mut Reactor) -> T) -> T
pub struct Effect { … }
pub fn Effect.run(mut e: Effect, mut r: Reactor, f: (mut Reactor) -> ()) -> bool
pub fn Reactor.read(mut r: Reactor, id: u64)        // a read by id (a memo inside a memo)
pub fn Reactor.stamp(r: Reactor, ids: [u64]) -> u64 // a rev for col_rev
```

For the lead to settle: a `Memo.peek` for `draw` with a way to tell it is stale (so a test can fail on a memo read before it was derived); a `Stamp` builder for values that are not signals (`.u64(x).str(s).f32(w)`), which replaces the app's `mix`; whether `Signal` derives `Copy` when `T` does (lint `unmarked_copy` fired on the prototype). `batch` is not needed (nothing runs on write).

### 2.2 route (new)

Reuses `std`. Closest in Blood: `http`'s request routing (handlers by method and path, server side). Appendix B; the API:

```blood
namespace route
pub enum Part { Lit { text: str }, Param { name: str }, Rest { name: str } }
pub struct Pattern { parts: Vec<Part> }
pub fn Pattern.parse(text: str) -> Pattern                 // "/chats/:id/turn/:n", "/files/*path"
pub fn Pattern.matches(p: Pattern, path: str) -> Option<Params>
pub fn Pattern.fill(p: Pattern, params: Params) -> str
pub struct Params { list: Vec<(str, str)> }
pub fn Params.get(p: Params, name: str) -> Option<str>
pub fn Params.u64(p: Params, name: str) -> Option<u64>
pub trait Route { fn path(r: Self) -> str; fn parse(path: str) -> Option<Self> }
pub struct History<R: Discard> { stack: Vec<R>, at: u64 }
pub fn History.new<R>(move first: R) -> History<R>
pub fn History.now<R>(h: History<R>) -> view R from { h }
pub fn History.push<R: std.Eq>(mut h: History<R>, move to: R) -> bool
pub fn History.go<R: std.Eq>(mut h: History<R>, move to: R, guard: (R, move R) -> Option<R>) -> bool
pub fn History.replace<R>(mut h: History<R>, move to: R)
pub fn History.back<R>(mut h: History<R>) -> bool
pub fn History.forward<R>(mut h: History<R>) -> bool
pub fn History.can_back<R>(h: History<R>) -> bool
pub fn History.open<R: Route + std.Eq>(mut h: History<R>, path: str) -> bool
```

For the lead: query strings (with `std.url`), percent-decoding of parameters, a bound on the stack's length, and `History.reset` (back to the first route, which the app's panels need). Nested routes are the app's enum nesting; no route tree type.

### 2.3 flow (exists; one addition)

Stays as it is. One addition, replacing fragility 5, on the type that already keeps `asked` and `came`:

```blood
/// Whether to ask again: never asked, or its answer is older than `every`, or its last ask
/// failed or brought nothing more than `retry` ago; never while one is pending.
pub fn Resource.due<T>(r: flow.Resource<T>, now: i64, every: i64, retry: i64) -> bool
```

(follows `Resource.phase`'s compiled shape; the lead compiles it first).

### 2.4 edit (exists)

Unchanged.

### 2.5 prim: behaviour with no look, browser-like by default

`prim` already holds the behaviours (`Focus`/`Scope`/`Turn`, `Layer`/`dismiss`/`catcher`/`place`, `Selection`, `Scrolled`/`Scrolls`, `FieldPress`, `rove`/`roving`, the editor's view, `Sizes`, `Tiles`, `Pans`, strips, zoom, ellipsis, packing, dither). What it lacks is **one owner**, so that an app gets all of it without knowing the list in 1.3.3. The work of this layer tonight is that owner, not more primitives.

**One root.** A single value in the app's state, one call after each frame, one call in `draw`:

```blood
namespace prim
/// Everything the primitives remember between frames: focus and how it came, the scopes open,
/// the selection, every scroll view, the one-line fields' presses, the caret's blink, the pointer's shape.
pub struct Root { focus: Focus, sel: Selection, scrolls: Scrolls, field_press: FieldPress, caret: Blink, cursor: Cursor }
/// What the window knows that a scene does not.
pub struct FrameIn { now: i64, key: bool, press: Option<(u64, bool)>, held: bool, still: bool }
/// What one frame found, for the app to act on: the focus turn (a blur, a focus to ask for, the ring),
/// whether to draw again, the pointer's shape when it changed, whether a press cleared the selection.
pub struct FrameOut { turn: Turn, again: bool, cursor: Option<Cursor>, cleared: bool }
/// After each frame: reads the scene once and does, in the one right order, what the app calls by hand
/// today: sync_scrolls, Selection.find, Focus.sync, FieldPress.sync, the caret, press-clears-selection.
pub fn Root.frame<Msg>(mut r: Root, mut scene: ui.Scene<Msg>, f: FrameIn, layers: Vec<Layer<Msg>>, home: ui.Id) -> FrameOut
/// In draw, once, at the window's root: Escape closes the innermost layer (dismiss), a press outside
/// an open layer closes it (catcher), ⌘A and ⌘C act on the selection.
pub fn root<Msg: std.Clone>(mut v: ui.View<Msg>, r: Root, layers: Vec<Layer<Msg>>)
```

These follow compiled parts: `Focus.sync<Msg>(mut f, scene, key, kind, scopes) -> Turn`, `sync_scrolls<Msg>(mut scene, mut s, now, own) -> bool`, `Selection.find<Msg>(mut s, scene) -> bool`, `FieldPress.sync<Msg>(mut p, mut scene, press, held) -> bool`, `dismiss<Msg>(layers) -> Option<Msg>`, `catcher`, `scopes_of`. Compiling their union is the lead's first task. Inside it:

- **Focus kind is the root's to find**, not the app's to pass: a focused node with a field route is `Kind.Text` (as `kind_here` in model_tests.blood already does); a node a primitive marked as readable text is `Kind.Quiet`. So `Focus.sync`'s `kind` argument goes.
- **Pressing clears a selection** (`press_clears`, `clear_elsewhere` in copying.blood) moves in: the root knows the selection and the press.
- **The caret's blink** (`caret_mark`, `caret_since`, `caret_off`, `caret_away`) becomes `prim.Blink`, stepped by the root.
- **The pointer's shape** (I-beam over text and fields, the hand over a link, the arrow elsewhere: `reads`, `over_link`, `text_cursor` on `App`) becomes the root's answer from marks the primitives leave (`prim.reads(mut v)`, `prim.link(mut v)`), so a component that shows text gets the I-beam without the app asking `reads_at`.
- **Scroll views register themselves**: `sync_scrolls` already reads every scroll node of the scene, so a list or a panel needs no call of its own; pinning a followed view to its end (`pin_end`) is a flag on `Scrolled` the root honours.
- **Primitives use it by default.** Each takes `Root` (read) and does the browser's thing unasked: a field shows its caret and takes word and line presses, a list's rows rove, a layer returns focus to its opener, text is selectable. The kit's components call these primitives, so a kit user writes none of it.

**What the app must still connect, and why** (said in the package's README too):

1. **The call after each frame** (`root.frame`). `ui` hands `draw` its state read-only and gives no hook after layout, no blur event and no focus-visible per node; the scene is at hand only in the window loop. Until `ui` has them, one call a frame is the least there is.
2. **One message for the turn.** A primitive cannot send a message outside `draw`, so the app has one variant (`Msg.Focused { turn }` today) and its `update` passes it to `prim.Root.took(mut r, turn, mut cmds)`, which asks `ui` for the focus. One line.
3. **The list of layers.** Which overlays are open is the app's state (after F1, a walk of `panels`); the root owns what a layer does, not which exist.
4. **The window's facts**: whether the window has the keys, the click count and Shift of a press, Reduce Motion. They come from AppKit, not from the scene (`FrameIn`).
5. **Where "home" is** (the control the keyboard returns to: the draft). An id.

Smaller candidates, only where app code shrinks: placement across as well as down (`popover`'s `At` and `arrange_place`; `prim.place` only flips vertically); height-easing slots (`Grown`, `keep_grown` in view/grow.blood); a list's highlight (`menu_ix`, `mention_ix`, `model_ix`: check `ui.kit.MenuState` first). Not taken: the ⌘ hints (tied to `shortcuts`), the reveal of reply blocks, anything with an ink.

### 2.6 probe (new)

Reuses `ui.Scene`, `ui.Window.headless`, `ui.OutlineText`, `Scene.input_with`, `ui.engine.encode_gpu`. Closest in Blood: those raw parts and `ui.TestText`. It is the harness the three test files re-make (1.3.8), generic over the app's state and message, and it holds any view to `prim`'s model, so the browser-like behaviour is tested the same way in every app:

```blood
namespace probe
/// A scene of this size after `frames` steps of `draw` (two warm a view).
pub fn drawn<S, Msg: std.Storable>(s: S, w: f32, h: f32, frames: u64, draw: (S, mut ui.View<Msg>) -> () from { draw }) -> ui.Scene<Msg>
/// Every text run the frame shows, in paint order.
pub fn texts<Msg>(scene: ui.Scene<Msg>) -> Vec<str>
pub fn shows<Msg>(scene: ui.Scene<Msg>, text: str) -> bool
/// The contrast ratio of two sRGB colours (WCAG).
pub fn contrast(a: u64, b: u64) -> f32
/// Tab stops in order, with their boxes (over prim.tab_stops).
pub fn stops<Msg>(scene: ui.Scene<Msg>) -> Vec<(ui.Id, ui.Rect)>
/// The interaction model, held for any view: each Tab stop reached once and in order and ringed
/// unless a field; a press rings nothing, nor a key after it; a press on a control gives the keyboard
/// home; a press let go away sends nothing; a disabled control is no stop. Empty when it holds.
pub fn model_faults<S, Msg: …>(mut s: S, draw: …, on: …) -> Vec<str>
```

(`drawn` follows `drawn_in` of view/view_tests.blood, `stops` follows `stops_of` of model_tests.blood.) The lead's first task is one input helper (`click`, `key`, `tab`) with `draw` and `on` passed at each call, as `Scene.input_with` takes them; if a helper cannot forward both, the harness is functions that take the scene and return the events for the caller to feed.

### 2.7 snap (new)

Reuses `ui`'s headless scene and encoder, `html.Buffer` and its escapers, `route`. Closest in Blood: `ui.web` (interactive, WebAssembly) and `html` (pages written by hand). What neither gives: **the same `draw` function as a static page**. This is the honest form of SSR and SSG here:

- **SSG**: `snap.page(scene, title) -> html.Html` (appendix C), and `snap.site` writing one file per route of an app's `Route` type.
- **SSR**: the same `page` called inside an `http` handler. No new server code: an example, not a package feature.
- **No hydration.** The page is positioned boxes and text, selectable and readable, not interactive. Interactive is `ui.web`. The README says so.

```blood
namespace snap
pub fn page<Msg>(scene: ui.Scene<Msg>, title: str) -> html.Html
/// Each route's page under `dir` as `<path>/index.html`; returns the files written.
pub fn site<R: route.Route>(routes: Vec<R>, dir: str, render: R -> html.Html) -> Vec<str> needs { std.sys.Fs } fails { std.sys.IoError }
```

Limits for its README: it reads `ui.engine`'s frame buffers and `scene.slab`, which `ui` exposes today and does not promise; rounded corners, fills and text are drawn; canvas strokes, icons, images, clips and borders are the lead's to add or to list as missing; fonts are the page's. Final itself does not need it: its use is the toolkit's own component gallery as a static page (E), so the piece is used and gated.

### 2.8 kit (exists)

Stays copy-in. Its components take `prim.Root` where they hold behaviour, so a field, a list row, a tab, a popover behave as on the web with nothing wired by the view. Its lead takes into it only looks that views define and another app would want: the panel shell (`popover` in view/lists.blood: the raised, notched panel with its shadow and `faded_scroll` body), the foot banner (`foot_banner`), and what an inventory of `view/` finds built from raw styles. `view/gallery.blood` stays the app's (Blood's checker refuses a generic one) and gains each new component, so `model_tests` holds it.

### 2.9 The umbrella

`pkg/all`: `Package { name: "bloodkit", deps: [Dep { name: "bloodkit.rx" }, …] }` and one file with `VERSION`. Proved for packages with no native code. If the `ui`-based ones cannot come through it without the consumer writing grants, the umbrella holds `rx`, `route`, `flow`, `edit`, and the README shows the second line for `prim`.

## 3. The name, the shape, the open-source project

### 3.1 The name

**bloodkit is taken in the same space**: `github.com/ilyasakin/bloodkit` is a Blood project ("Sandboxed virtual Bash + in-memory VFS in pure Blood", MIT, pushed 2026-12-26, proposed for the awesome-blood list). Using it would name two Blood projects alike. Checked read-only on GitHub and by one web search; nothing was registered.

Also taken by Blood projects: marrow, vein, ichor, serum, artery, heme, capillary, sinew, vessel, platelet, bloodwork, bloodstream, bloodui. Not found in use by a Blood project (GitHub search only, on 2026-12-27; not a trademark search):

1. **hemokit**: closest to the owner's example; one unrelated Haskell library of that name (an EEG reader).
2. **lifeblood**: free among Blood-language projects; used by unrelated apps.

No third was found worth offering. **The owner chooses.** Until then the code says `bloodkit`, and the name is cheap to change because it appears only in: each `pkg/*/package.blood` (`name:` and sibling `Dep` names), the root `package.blood`, `headless/package.blood` and `headless/build.sh` (dependency names), `pkg/check.sh`, the READMEs, CHANGELOG, CONTRIBUTING and CI file under `pkg/`, `kit/README.md`, and AGENTS.md. **No `.blood` source names it**: namespaces stay `rx`, `route`, `flow`, `edit`, `prim`, `probe`, `snap`. E delivers `pkg/rename.sh <new>` that rewrites exactly those files, and the gate passes after it.

### 3.2 The shape

- **`pkg/` is the repository to be.** Everything open-source lives under it: the packages, `README.md`, `LICENSE`, `CHANGELOG.md`, `CONTRIBUTING.md`, `THIRD_PARTY_NOTICES.md`, `ci/gate.yml` (becomes `.github/workflows/gate.yml`), `check.sh`, `rename.sh`, `examples/`, and at the end the kit. Splitting it out is: move `pkg/` to a new repository's root, write `workspace.blood` (the one line `check.sh` prints), move `ci/gate.yml`. A `workspace.blood` cannot be kept inside `pkg/` meanwhile (proved).
- **`flow`, `edit`, `prim` keep their namespaces**; only their package names become `bloodkit.flow` and so on. The app's source does not change; its manifests do.
- **The kit** stays `kit/` at the root through the app's migration, then moves to `pkg/kit/` as one mechanical change (proved: a folder under `pkg/` without a manifest is compiled as part of the root package, namespace `final`). Paths to update with it: `layers_tests.blood`, `design_tests.blood`, `pkg/check.sh`, `ios/gen.swift`, `android/gen.swift`, `kit/README.md`, AGENTS.md, the final-ui skill. In the standalone repository the kit's files are in namespace `app` (the `sed` `check.sh` already does); Final keeps its copy as `final`, which is what copy-in means.
- **How another project uses it**: `Dep { name: "bloodkit", source: .Git { url: "https://github.com/<owner>/<name>.git", tag: "v0.1.0", path: "all" } }`, or one package by its `path`; the kit by copying `kit/` and running the README's `sed`.

### 3.3 The presentation (direction E's deliverable)

Root README: what it is in a few lines ("small tested pieces for native apps in Blood: a reactive core, a router, async data, behaviour primitives that feel like the web by default, a test harness, static pages, and a component kit you copy"), one complete example compiled by the gate, the table of packages, known limits. A short README per package; `prim`'s says what is on by default and the five things an app still connects (2.5). `examples/` (a workspace member: a small app using rx, route, flow, prim's root and the kit together, with its tests; and the gallery written as a static page by `snap`), LICENSE, CHANGELOG, CONTRIBUTING, the CI workflow, third-party notices. **Every `blood` code block in every README is extracted and checked by `pkg/check.sh`**, as `kit/README.md`'s is now. Nothing under `pkg/` or `kit/` may name Final or its private details: the gate greps for it (today 8 lines in `kit/button.blood`, `kit/pixel.blood`, `kit/theme.blood`, `kit/kit_tests.blood` do). The README claims only what exists and is tested.

For the owner to settle: **the licence.** This repository has none ("Final has no license chosen yet", README.md). Blood and its packages are MIT, the fonts OFL 1.1. E writes `pkg/LICENSE` as MIT with the holder's line as the Git author's name, and the report flags it; nothing is published either way. **The fonts and marks**: the kit's README tells a new app to copy `assets/fonts`; Geist is OFL and may ship with its notice, but `FinalMarks.ttf` holds the makers' logos (Claude, OpenAI, Antigravity, Grok), which an open-source kit must not ship. E confirms the kit builds and its example runs without it.

## 4. How Final moves onto the layers

Each step ends with the full gate green (`blood check`, `blood test`, `blood lint`, `blood build`, `sh pkg/check.sh`) and the app behaving the same. All of it is one direction (F), because every step edits `app.blood`, `update.blood` or `main.blood`.

**F0. Names.** After E's rename lands, confirm the gate.

**F1. Panels on `route.History`** (fragility 1).
1. First, a characterization test, written against today's code and kept: for a sample of every `Msg` variant and each overlay open, which overlays are open after `update`. This table is the behaviour to keep.
2. Add `enum Panel` (app code, a new `panels.blood`): `Models { all }`, `Places`, `Naming { branch }`, `Where { for_bot, at_chip }`, `Machines`, `Arrange`, `Tidy`, `Settings { sure }`, `Schedules`, `Folders`, `Kids`, `Agents { at_gear }`, `Phones { at_gear }`, `Weights`, `Peek { n }`, and `fn Panel.keeps(p: Panel, msg: Msg) -> bool`: the ladder as one table, a row a panel.
3. `App.panels: route.History<Panel>` replaces the booleans; a level (naming under places, machines under where, where under folders) is a `push`, Escape and the Back rows are `back`, a message a panel does not keep is `reset`. `App.layers` becomes a walk of the stack; views read small predicates (`a.picking()`), so most call sites change by a pair of parentheses.
4. Delete the fields and the ladder. The viewer and the @ and / list stay as they are (not exclusive with panels).
Files: `app.blood`, `update.blood`, `view/lists.blood`, and what reads the flags (`view/composer.blood`, `view/sidebar.blood`, `view/bots.blood`, `view/settings.blood`, `view/tidy.blood`, `view/versions.blood`, `view/phones.blood`, `keys.blood`, `context.blood`, `debug.blood`, `models.blood`, `places.blood`, `machines.blood`, `bots.blood`, `settings.blood`, `usage_events.blood`, their tests).

**F2. `prim.Root` owns the browser-like behaviour** (fragility 3). `App.root: prim.Root` replaces `focus`, `sel`, `scrolls`, `field_press`, `caret_mark`/`caret_since`/`caret_off`, `reads`/`over_link`/`text_cursor`/`link_cursor`/`link_due`; `sync_views` (main.blood 89 on) makes one `a.root.frame(…)` call in place of the six; `copying.blood`'s `press_clears` and `clear_elsewhere` go; `keys.blood`'s Escape and view/lists.blood's `catcher` become `prim.root(mut v, a.root, a.layers())`. What stays the app's: the transcript's own scroll (it is paged, windowed and landed by app rules: `land_end`, `keep_floor`, `left_at`), `App.blurred` (what a blur means for a title being renamed), `App.give` (kept as the one way `update` asks for focus; `design_tests` guards it), `link_at` (which path a link opens). Guard: `model_tests.blood`, `copying_tests.blood`, `keys_tests.blood`, and the focus file of an inject run (`$HOME/.final/focus`) compared line for line before and after.

**F3. Effects as one queue; `run` in parts** (fragility 2).
1. `enum Do` (app code): `Copy { text }`, `OpenImage { path }`, `OpenUrl { url }`, `OpenPath { path }`, `Kill { pid }`, `Terminal { machine }`, `Switch { dir }`, `Browse`, `Attach`, `Prune { tree }`, `Fence { … }`, `Diagram { … }`, `Picture { … }`, `Audio { … }`, …; `App.todo: Vec<Do>`. `update` pushes; `run` drains with one exhaustive `match` in `fn do_effect`. One mailbox moves at a time. No package: a `Vec` of an enum is the whole abstraction.
2. Split `run` by phase into functions (`pump_link`, `pump_ties`, `pump_jobs`, `pump_versions`, `pump_phones`, `sync_views`, `report_window`), its locals in one `Loop` struct. First prove a struct may hold `Vec.new_linear<std.sys.IoChild>()`; if not, the children stay locals passed by `mut` and only the bodies move.
Target: no function in the app above cyclomatic complexity 150 except `update`'s `match`, which stays one exhaustive `match`: it is the compiler-checked dispatch table, and splitting it into families would trade that check for `_ =>` arms. Arms longer than a few lines become `App` methods.

**F4. `Resource.due`** (fragility 5): `listed_at`/`listed_tried`, `models_asked`, `hosts_asked`, the storage and versions intervals become `flow.Resource`s asked through `due`. `server/` is not touched (the Linux servers copy only `pkg/edit`).

**F5. `rx` for the transcript's memo** (fragility 4). `App.rx: rx.Reactor`; the values `stamp` mixes that have their own counters or flags (`paths_gen`, `pictures_gen`, `dark`, `copied`, `thumbs`) become signals, `stamp` becomes `a.rx.stamp([...])` plus the stamp builder for the rest, and the counters go. Then one derived value as a memo where a bench shows it pays (candidates: `App.slots()`, `shortcuts(a)`, `App.layers()`), derived once after `update` from separate places, read in `draw` by `peek`. `view/view_perf_tests.blood` and the frame-fault tests are the guard. **First to cut.**

**F6. The kit's additions** from C (the panel shell, placement, the grow slots), each only where the view shrinks.

**Tests on `probe`** (direction D, second part): `model_tests.blood`, `kit/kit_tests.blood`, then the helpers of `view/view_tests.blood` that have a twin in `probe`.

**Stays as it is, and why**: `server/`, `term/`, `headless/`, `lib/`, the line protocol, the database, `ios/`, `android/` (other clients and stored chats depend on them; nothing here needs them changed); `Msg` (the analytics table, the context table and their tests are keyed by it); `App` as one struct (splitting it is a rewrite of every view's signature; F1 to F5 remove about eighty fields without it); the model-facing side (untouched by principle).

## 5. Directions

File ownership is exclusive within a wave. A lead designer, then an implementer, for each.

### W0. Scaffolding (one implementer, minutes, before W1)

Creates `pkg/rx`, `pkg/route`, `pkg/probe`, `pkg/snap` each with `package.blood` (short names for now) and one file with one passing test; adds their rows to `layer_rules()` in `layers_tests.blood` (`rx` and `route`: forbid `final`, `ui`, `prim`, `flow`, `edit`, `flag`; `probe`: forbid `final`, `flag`, `flow`; `snap`: forbid `final`, `flag`, `flow`, `prim`, `edit`); adds them to the root `package.blood` deps and `pkg/check.sh`'s demo manifest; runs the gate. After W0 no W1 direction touches a shared file.

### A. Reactivity and data (`rx`, `flow`)

- Goal: the reactive core and the freshness test, proven alone.
- Owns: `pkg/rx/**`, `pkg/flow/**`. Must not touch anything else.
- Offers: 2.1 and 2.3, with the final signatures in each package's README.
- Depends on: W0.
- Tests: a memo runs once per change and not on an equal write; chains through `read`; an effect whose dependencies change between runs (a branch read only sometimes); `stamp` moves exactly with its signals; a property test (`verify`) that a memo always equals its function recomputed; the refused shape of 1.4 as a comment with the compiler's message; `Resource.due` over never asked, pending, fresh, stale, failed and retried.
- Done: gate green; `sh pkg/check.sh` runs the new tests standing alone; lint clean for the packages.

### B. Routes and pages (`route`, `snap`)

- Goal: typed routing, and a view as a static page.
- Owns: `pkg/route/**`, `pkg/snap/**`. Must not touch anything else.
- Offers: 2.2 and 2.7.
- Depends on: W0.
- Tests: patterns (literal, parameter, rest, trailing slash, empty, a parameter that is not a number); `path` then `parse` gives the route back for every variant of a sample enum; history (push drops forward, back and forward at the ends, an equal route is no move, a guard that redirects and one that refuses, reset); `snap.page` on a small view: the doctype, every text escaped, a quad per filled box, an overlay over what it covers; `snap.site` into a `TempDir`.
- Done: gate green; the limits of `snap` in its README, each with a test showing what is drawn.

### C. Primitives and kit (`prim`, `edit`, `kit`): the web's behaviour, by default

- Goal: `prim.Root` (2.5), so that a primitive's user gets focus-visible, returned focus, selection, carets, field presses, dismissal, roving, pointer shapes and scrolling without wiring; the kit's components inherit it; the smaller additions where they remove app code.
- Owns: `pkg/prim/**`, `pkg/edit/**`, `kit/**` (but `kit/kit_tests.blood` passes to D in W2), and `view/gallery.blood` in W1.
- Must not touch: other `view/` files, the root's files. The existing functions (`Focus.sync`, `sync_scrolls`, …) keep their signatures in W1, so the app builds unchanged until F2; they become private only after F2, by F asking through the coordinator.
- Offers: `prim.Root`, `FrameIn`, `FrameOut`, `Root.frame`, `Root.took`, `root`, `Blink`, `Cursor`, the text and link marks, and the list of what the app still connects; the kit's new components with their signatures, in `pkg/prim/README.md` and `kit/README.md`.
- Depends on: W0. First task: compile `Root.frame` over the existing parts and run `pkg/prim/focus_tests.blood`'s cases through it.
- Tests: every case of `focus_tests`, `layer_tests`, `select_tests`, `field_press_tests`, `scroll_tests` again through the root (one call, the same results); a three-control view with no wiring but the root passes the interaction model; the caret's blink; the pointer's shape over text, a link and a control; the gallery row for each new kit component, so `model_tests.blood` holds it.
- Done: gate green; a view in `pkg/prim`'s tests that uses only `prim.root` and `Root.frame` behaves as the model says; each addition names the app code it replaces.

### D. The test harness (`probe`)

- Goal: one harness for headless UI tests and the interaction model as a reusable check.
- Owns: `pkg/probe/**` in W1; in W2 `model_tests.blood` and `kit/kit_tests.blood`; in W3 the helper functions of `view/view_tests.blood`.
- Must not touch: non-test app files.
- Offers: 2.6.
- Depends on: W0; `prim` as it is on `main` in W1, C's root in W2.
- Tests: the harness on a three-control sample view: texts, stops, a click, a key, the model's faults on a view that breaks each rule in turn.
- Done: W1 gate green; W2: `model_tests.blood` walks the gallery through `probe.model_faults` with the same assertions and fewer lines.

### E. The open-source project

- Goal: `pkg/` is a repository someone else can use and trust, under one name.
- Owns: `pkg/README.md`, `pkg/*/README.md` (final wording), `pkg/LICENSE`, `pkg/CHANGELOG.md`, `pkg/CONTRIBUTING.md`, `pkg/THIRD_PARTY_NOTICES.md`, `pkg/ci/gate.yml`, `pkg/check.sh`, `pkg/rename.sh`, `pkg/all/**`, `pkg/examples/**`, every `package.blood` for the rename (E0), `headless/package.blood`, `headless/build.sh`, `.github/workflows/gate.yml`, AGENTS.md's Layers and Blood workflow sections, and in W3 the kit's move.
- Must not touch: `.blood` sources outside `pkg/all` and `pkg/examples`, except the paths named for the kit's move.
- Steps: **E0** (start of W2, before F starts): package names become `bloodkit.*`, every manifest and script follows, gate green, committed. **E1**: the umbrella, with the `ui` grant question answered by a consumer built in `check.sh`. **E2**: `check.sh` extracts and checks every README's `blood` blocks, builds the examples, runs their tests, and greps `pkg/` and `kit/` for Final's name. **E3**: the documents. **E4** (W3): `kit/` to `pkg/kit/`.
- Depends on: A, B, C, D finished (it documents what exists).
- Tests: `check.sh` itself; the example app's tests; the gallery page written by `snap`, checked for each component's name.
- Done: `sh pkg/check.sh` passes from a copy of `pkg/` alone; `sh pkg/rename.sh hemokit && sh pkg/check.sh` passes in a scratch copy; no claim in a README without a test.

### F. Final on the toolkit

- Goal: section 4, F1 to F6.
- Owns: the root's `.blood` files, `view/**` (`gallery.blood` only from W2), `menu.m`, `show.m`; their tests except those D owns.
- Must not touch: `pkg/**`, `kit/**` (asks through the coordinator if a package needs a change), `server/**`, `term/**`, `lib/**`, `ios/**`, `android/**`.
- Depends on: A, B, C; E0.
- Tests: the characterization tests of F1 and F3 written first; the existing 1055; `blood map --hotspots` for the complexity target; a run of the window under a scratch `HOME` with `FINAL_DEBUG=1 FINAL_HIDE=1`, driving each panel by inject lines and reading `$HOME/.final/focus` and `frame-faults`, before F1 and after each step.
- Done: each step's gate green and committed apart; the booleans, the six syncs and the mailboxes gone; `run` under the target; no behaviour change found by the inject run.

## 6. Waves

| Wave | Runs | Notes |
|---|---|---|
| W0 | scaffolding | one implementer |
| W1 | A, B, C, D in parallel | disjoint folders; **each in its own Git worktree and branch** off `toolkit` (a half-edited package breaks the others' `blood test` in a shared tree), merged in the order A, B, C, D, gate after each merge |
| W2 | E0, then F (F1 to F6 in order) in parallel with E1 to E3 and D's second part | E and D touch no file of F's |
| W3 | E4 (the kit's move), D's `view_tests` helpers, final gate | sequential, after F |
| then | the coordinator's validation, fixes, and user-behaviour QA | as the owner asked |

The gate takes about 3 min 45 s (section 8); F's six steps are six gates at least.

## 7. Risks, and what to cut first

1. **F is the long pole and the one that can break the app.** Cut order inside F: F5 (rx in the app) first, then F6, then F3's `run` split (keep the queue), then F4. **F1 and F2 are the steps not to cut**: they remove the most hand-kept state and are what the owner named. If a characterization table or the focus file cannot be made to match, stop and keep the old code for that step rather than ship a behaviour change.
2. **`prim.Root` may not compile as one call** (ownership of the scene across the six syncs, or the layers' message type). Fallback: `Root` holds the state and `frame` is two calls (before and after focus); still one owner, still documented as "two lines".
3. **A package nothing uses.** If F5 is cut, `rx` is used only by the example app; the README says so rather than claim more. `snap` is used by the gallery page only, by design.
4. **`snap` reads `ui` internals** that a Blood release may change; its tests fail loudly on an upgrade, which is the right place. Cut `snap.site` before `snap.page`; cut all of `snap` before anything in F.
5. **The name** is taken; a late rename is one script, proved by E's own test.
6. **The kit's move** (E4) touches the phone generators' paths. Cut it first of E's steps: the split then copies `kit/` instead of moving a folder.
7. **Parallel agents in one tree**: use worktrees as in section 6.
8. **`probe`'s shape** depends on forwarding two closures; if it cannot, it is a smaller set of functions, still worth it.
9. **Licence and logos** are the owner's; nothing ships until they are settled.
10. Prototyping wrote one entry into Blood's package cache (`~/.cache/blood/pkgs`, the scratch repository's packages); it is inert.

## 8. The baseline

Worktree clean at `abd4a0c`, Blood 0.0.24, Apple silicon, run in sequence on 2026-12-27:

| Command | Result | Time |
|---|---|---|
| `blood check` | `ok: check` | 14 s |
| `blood test` | `ok … picked=1055 executed=1055 passed=1055 failed=0 skipped=0 refused=0` | 123 s |
| `blood lint` | exit 0; 32 advice lines, 0 warnings (15 `bool_param_flag`, 9 `swappable_str_params`, 3 `unmarked_copy`, 2 `shadowed_param`, 1 each `large_copy_struct`, `remove_front_in_loop`, `while_push_grow`) | 2 s |
| `blood build` | `ok: built final.main -> final` | 57 s |
| `sh pkg/check.sh` | packages alone: check ok, 78 tests passed, 1 lint advice (`prim.Layer` `unmarked_copy`); the kit's demo: check ok, 50 tests passed | 26 s |

Nothing fails before we start. Complexity today: `final.update` 363, `final.run` 342, `final.usage_of` 221, `final.Server.handle` 141.

## Appendix A. rx, as compiled (3 tests pass)

```blood
namespace rx

/// The revisions of every signal made from it, and the reads being tracked.
pub struct Reactor { revs: Vec<u64> = [], tracks: Vec<Vec<(u64, u64)>> = [], batch: u64 = 0 }

/// A value with a revision: a write that changes it moves the revision.
pub struct Signal<T: Discard> { id: u64, value: T }

pub fn Reactor.signal<T>(mut r: Reactor, move value: T) -> Signal<T> {
    r.revs.push(1)
    Signal { id: r.revs.len() - 1, value }
}

/// Records a read of signal or memo `id` for the memo or effect running.
pub fn Reactor.read(mut r: Reactor, id: u64) {
    let n = r.tracks.len()
    if n > 0 { r.tracks[n - 1].push((id, r.revs[id])) }
}

/// Reads the value, recording the read for the memo or effect running.
pub fn Signal.get<T: std.Clone>(s: Signal<T>, mut r: Reactor) -> T {
    r.read(s.id)
    s.value.clone()
}

/// Reads without recording.
pub fn Signal.peek<T>(s: Signal<T>) -> view T from { s } { s.value }

pub fn Signal.rev<T>(s: Signal<T>, r: Reactor) -> u64 { r.revs[s.id] }

/// Writes; an equal value is no change.
pub fn Signal.set<T: std.Eq>(mut s: Signal<T>, mut r: Reactor, move value: T) -> bool {
    if s.value == value { return false }
    s.value = move value
    r.revs[s.id] += 1
    true
}

/// Changes in place; always a change.
pub fn Signal.update<T>(mut s: Signal<T>, mut r: Reactor, f: (mut T) -> ()) {
    f(mut s.value)
    r.revs[s.id] += 1
}

priv fn Reactor.stale(r: Reactor, deps: Vec<(u64, u64)>) -> bool {
    for d in deps { if r.revs[d.0] != d.1 { return true } }
    false
}

/// A derived value: computed on its first read and again only after a signal it read changed.
pub struct Memo<T: Discard> { id: u64, value: Option<T> = .None, deps: Vec<(u64, u64)> = [], runs: u64 = 0 }

pub fn Reactor.memo<T>(mut r: Reactor) -> Memo<T> {
    r.revs.push(0)
    Memo { id: r.revs.len() - 1 }
}

pub fn Memo.get<T: std.Clone + std.Eq>(mut m: Memo<T>, mut r: Reactor, f: (mut Reactor) -> T) -> T {
    if m.value is .None || r.stale(m.deps) {
        r.tracks.push([])
        let v = f(mut r)
        m.deps = r.tracks.pop() ?? []
        m.runs += 1
        let same = if m.value is .Some(old) { old == v } else { false }
        if !same { r.revs[m.id] += 1 }
        m.value = .Some(move v)
    }
    r.read(m.id)
    m.value.clone() ?? f(mut r)
}

/// A side effect: runs once, then again only after a signal it read changed.
pub struct Effect { deps: Vec<(u64, u64)> = [], ran: bool = false }

pub fn Effect.run(mut e: Effect, mut r: Reactor, f: (mut Reactor) -> ()) -> bool {
    if e.ran && !r.stale(e.deps) { return false }
    r.tracks.push([])
    f(mut r)
    e.deps = r.tracks.pop() ?? []
    e.ran = true
    true
}

/// A revision for a view's memo (ui's col_rev): moves when any of these moved.
pub fn Reactor.stamp(r: Reactor, ids: [u64]) -> u64 {
    let h: u64 = 1469598103934665603
    for id in ids { h = (h ^ r.revs[id]).wrapping_mul(1099511628211) }
    h
}
```

Its test's shape, which is the shape the app must use (separate places):

```blood
struct Src { first: Signal<str>, last: Signal<str>, shout: Signal<bool> }
struct Derived { full: Memo<str>, shown: Memo<str> }

fn derive(src: Src, mut d: Derived, mut rx: Reactor) -> str {
    let full = d.full.get(mut rx) { mut rx => "${src.first.get(mut rx)} ${src.last.get(mut rx)}" }
    let full_id = d.full.id
    d.shown.get(mut rx) { mut rx =>
        rx.read(full_id)
        if src.shout.get(mut rx) { full.upper() } else { full.clone() }
    }
}
// called as: derive(s.src, mut s.d, mut s.rx)
```

## Appendix B. route, as compiled (2 tests pass)

```blood
namespace route

/// One part of a path pattern: fixed text, a named parameter, or the rest of the path.
@derive(Eq, Show)
pub enum Part { Lit { text: str }, Param { name: str }, Rest { name: str } }

/// A path pattern such as "/chats/:id/turn/:n" or "/files/*path".
@derive(Eq, Show)
pub struct Pattern { parts: Vec<Part> }

pub fn Pattern.parse(text: str) -> Pattern {
    let parts: Vec<Part> = []
    for seg in text.split("/") {
        if seg.is_empty() { continue }
        if seg.starts_with(":") { parts.push(Part.Param { name: seg[1..seg.len()].clone() }) }
        else if seg.starts_with("*") { parts.push(Part.Rest { name: seg[1..seg.len()].clone() }) }
        else { parts.push(Part.Lit { text: seg.clone() }) }
    }
    Pattern { parts }
}

/// The parameters a path gave a pattern, in the pattern's order.
@derive(Eq, Show)
pub struct Params { list: Vec<(str, str)> = [] }

pub fn Params.get(p: Params, name: str) -> Option<str> {
    for kv in p.list { if kv.0 == name { return .Some(kv.1.clone()) } }
    .None
}

pub fn Params.u64(p: Params, name: str) -> Option<u64> {
    let text = p.get(name)?
    try { .Some(std.num.parse_u64(text)?) } catch { _ => .None }
}

pub fn Pattern.matches(p: Pattern, path: str) -> Option<Params> {
    let segs: Vec<str> = path.split("/").filter(|s| !s.is_empty())
    let out = Params {}
    let i: u64 = 0
    for part in p.parts {
        match part {
            Part.Lit { text } => {
                if i >= segs.len() || segs[i] != text { return .None }
                i += 1
            },
            Part.Param { name } => {
                if i >= segs.len() { return .None }
                out.list.push((name.clone(), segs[i].clone()))
                i += 1
            },
            Part.Rest { name } => {
                let rest = ""
                while i < segs.len() {
                    if !rest.is_empty() { rest.push("/") }
                    rest.push(segs[i])
                    i += 1
                }
                out.list.push((name.clone(), rest))
            },
        }
    }
    if i == segs.len() { .Some(out) } else { .None }
}

pub fn Pattern.fill(p: Pattern, params: Params) -> str {
    let out = ""
    for part in p.parts {
        out.push("/")
        match part {
            Part.Lit { text } => out.push(text),
            Part.Param { name } => out.push(params.get(name) ?? ""),
            Part.Rest { name } => out.push(params.get(name) ?? ""),
        }
    }
    if out.is_empty() { "/" } else { out }
}

/// What an app's route type gives: its path and the route a path names.
pub trait Route {
    fn path(r: Self) -> str
    fn parse(path: str) -> Option<Self>
}

/// Where the app is and where it was: a stack of routes with a place in it.
pub struct History<R: Discard> { stack: Vec<R>, at: u64 = 0 }

pub fn History.new<R>(move first: R) -> History<R> { History { stack: [first] } }

pub fn History.now<R>(h: History<R>) -> view R from { h } { h.stack[h.at] }

/// Goes to `to`, dropping what Forward would have gone to. `guard` sees where it is and where it
/// would go, and gives the route to go to instead, or none to stay.
pub fn History.go<R: std.Eq>(mut h: History<R>, move to: R, guard: (R, move R) -> Option<R>) -> bool {
    let to = guard(h.stack[h.at], move to) ?? return false
    h.push(move to)
}

pub fn History.replace<R>(mut h: History<R>, move to: R) { h.stack[h.at] = move to }

pub fn History.back<R>(mut h: History<R>) -> bool {
    if h.at == 0 { return false }
    h.at -= 1
    true
}

pub fn History.forward<R>(mut h: History<R>) -> bool {
    if h.at + 1 >= h.stack.len() { return false }
    h.at += 1
    true
}

pub fn History.can_back<R>(h: History<R>) -> bool { h.at > 0 }

/// Goes to the route a path names, if it names one.
pub fn History.open<R: Route + std.Eq>(mut h: History<R>, path: str) -> bool {
    let to: R = Route.parse<R>(path) ?? return false
    h.push(move to)
}

/// Goes to `to` with no guard.
pub fn History.push<R: std.Eq>(mut h: History<R>, move to: R) -> bool {
    if h.stack[h.at] == to { return false }
    h.stack.truncate(h.at + 1)
    h.stack.push(move to)
    h.at += 1
    true
}
```

Lint on it: `silent_catch` in `Params.u64` (name the failures) and `shadowed_param` in `History.go`; the implementer fixes both.

## Appendix C. snap.page, as compiled (1 test passes)

Manifest: `deps: [Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }, Dep { name: "html", source: .Blood }]`.

```blood
namespace snap

priv fn px(mut b: html.Buffer, name: str, n: f32) {
    b.raw_trusted(name)
    b.f64(n.to_f64(), .Some(2u8))
    b.raw_trusted("px;")
}

priv fn chan(x: f32) -> u64 {
    // Linear to sRGB, 0..255.
    let c = if x <= 0.0031308 { x * 12.92 } else { 1.055 * std.f32.pow(x, 1.0 / 2.4) - 0.055 }
    std.num.clamp((c * 255.0 + 0.5).to_i64(), 0, 255).to_u64()
}

/// One frame of a headless scene as a static HTML page: every quad a positioned box in its fill,
/// every text run its words where they were laid, and a control's role and name for a reader.
pub fn page<Msg>(scene: ui.Scene<Msg>, title: str) -> html.Html {
    let fb = ui.engine.FrameBuffers.new()
    fb.ensure_for(scene.slab.v.decl, scene.slab.shown)
    ui.engine.encode_gpu(scene.slab.v.decl, scene.slab.shown, ui.tokens.Theme.Dark, mut fb)
    let vp = scene.vp()
    let b = html.Buffer.new()
    b.doctype()
    b.element("title", [], title)
    b.raw_trusted("<div style=\"position:relative;overflow:hidden;")
    px(mut b, "width:", vp.w)
    px(mut b, "height:", vp.h)
    b.raw_trusted("\">")
    for q in fb.quads {
        let at = std.simd.f32x4.to_array(q.rect)
        let fill = std.simd.f16x4.to_array(q.fill)
        let radii = std.simd.f16x4.to_array(q.radii)
        let a = fill[3].to_f32()
        if a <= 0.0 || at[2] <= 0.0 || at[3] <= 0.0 { continue }
        b.raw_trusted("<div style=\"position:absolute;")
        px(mut b, "left:", at[0])
        px(mut b, "top:", at[1])
        px(mut b, "width:", at[2])
        px(mut b, "height:", at[3])
        px(mut b, "border-radius:", radii[0].to_f32())
        b.raw_trusted("background:rgba(")
        b.u64(chan(fill[0].to_f32() / a))
        b.raw_trusted(",")
        b.u64(chan(fill[1].to_f32() / a))
        b.raw_trusted(",")
        b.u64(chan(fill[2].to_f32() / a))
        b.raw_trusted(",")
        b.f64(a.to_f64(), .Some(3u8))
        b.raw_trusted(")\"></div>")
    }
    let bytes = scene.slab.v.decl.bytes
    for r in fb.runs {
        let words = std.text.from_utf8_lossy(bytes[r.byte_off.to_u64()..r.byte_off.to_u64() + r.byte_len.to_u64()])
        let at = std.simd.f32x4.to_array(r.rect)
        b.raw_trusted("<span style=\"position:absolute;white-space:pre;")
        px(mut b, "left:", at[0])
        px(mut b, "top:", at[1])
        px(mut b, "font-size:", r.size_milli.to_f32() / 16.0)
        b.raw_trusted("color:rgba(")
        b.u64(r.rgba[0].to_u64())
        b.raw_trusted(",")
        b.u64(r.rgba[1].to_u64())
        b.raw_trusted(",")
        b.u64(r.rgba[2].to_u64())
        b.raw_trusted(",")
        b.f64(r.rgba[3].to_f64() / 255.0, .Some(3u8))
        b.raw_trusted(")\">")
        b.text(words)
        b.raw_trusted("</span>")
    }
    b.raw_trusted("</div>")
    b.finish()
}
```

The scene it was given: `ui.Scene.new<Msg>(320.0, 160.0)`, `ui.Window.headless(ui.tokens.Theme.Dark)`, two `scene.step_outline_with(s, mut sh, ui.OutlineText {}, draw)`.

## Appendix D. The umbrella, as proved

A repository with `rx/` (`name: "bk.rx"`), `route/` (`name: "bk.route"`) and `all/` (`Package { name: "bk", deps: [Dep { name: "bk.rx" }, Dep { name: "bk.route" }] }`), and a consumer with the single line
`Dep { name: "bk", source: .Git { url: "file://…", rev: "<sha>", path: "all" } }`:
`blood pkg lock` says "3 verified dependencies", and the consumer's test names `bk.rx.Reactor` and `bk.route.Pattern` and passes. (A local `file://` repository needs `BLOOD_PKG_ALLOW_LOCAL=1` for its siblings; an `https` one does not.) With `Dep { source: .Path }` between the siblings the fetch is refused: "external package dependencies must use locked names, not paths". A package named `bk.rx` whose files say `namespace rx` checks and tests, with the consumer writing `rx.one()`.
