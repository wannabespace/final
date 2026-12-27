# Direction C: primitives and kit

The design of `prim` (with `edit`) and of the copy-in component kit, for the implementer of
wave 1 and for direction F, which moves the app onto it. Everything marked *compiled* here was
built and tested in a scratch workspace on Blood 0.0.24: `pkg/{flow,edit,prim}` of this tree at
`abd4a0c` beside a demo app that holds a copy of `kit/` in namespace `myapp`, exactly as
`pkg/check.sh` lays it out. Final numbers there: `blood check` ok, `blood test` **152 passed, 0
failed** (the 78 package tests and 50 kit tests of the baseline, 17 new root tests, 7 new kit
tests). The scratch directory does not last; every file needed is reproduced whole below.

## 0. Decisions, and where they differ from PLAN.md

1. **One call. No fallback.** `Root.frame<Msg>(mut r, mut scene, f, layers, home) -> FrameOut`
   compiles as PLAN 2.5 sketched it and runs every case of `focus_tests` with the same results
   (section 4, tests 1 to 8). The two-call fallback is not needed.
2. **The pointer's shape is `ui.PointerCursor`**, not a new `prim.Cursor`: `ui` already has the
   five shapes and the window takes that type.
3. **Marks are a private kind of `ui.engine.Mark`** (`extra = 225`), not zero-size child nodes
   and not accessibility flags: no layout, no input, nothing said to a screen reader. One mark
   carries bits (reads, link, types, quiet, resize, ranged, anchor, tip) and a stamp.
4. **Quiet is found three ways**: the mark (`prim.quiet`), the node a press over selectable text
   gave the keyboard to (`Root.press`, which replaces the app's `pressed_bits`), and ids named in
   `FrameIn.quiet` (for direction D's probe, which walks views it did not write).
5. **The root owns more than the plan listed**, because the kit's base set needs it and each needs
   something remembered between frames, which `draw` cannot do: the boxes of anchors
   (`Root.rect`, for panels placed against a control), the ring's box cut to its clip
   (`Root.ring_at`), the tooltip's timing (`ui.kit.TooltipState`) and words, the toasts
   (`ui.kit.ToastQueue`), a row asked into sight (`Root.reveal`), and `FrameOut.due` (when the
   root next changes by the clock alone, for a loop that sleeps).
6. **`prim.Layer` gains `pass: bool = false`** (a layer that lets presses outside it through:
   a list that goes with typing). Defaulted, so every existing literal builds unchanged.
7. **Two lines change inside `Focus.sync`** (signature unchanged): a bug found by the dialog's
   test, where a layer that opens in the frame an asked focus lands, or while one is still being
   asked under it, never got the keyboard (section 1.4).
8. **A modal layer binds its own Escape.** `ui` gates window keys behind a full-window modal
   backdrop, and a gated binding declared earlier shadows a live one declared later, so
   `prim.root` declares neither catcher nor Escape for a modal top layer; the kit's `dialog` takes
   its close message and binds Escape inside its scrim. (AGENTS.md already says the viewer binds
   its own; this is why.)
9. **The kit's base set is wider than the plan's** "only what Final needs": fourteen components,
   ranked (section 2). Each state machine that `ui.kit` has is used as it is (`MenuState`,
   `MenuEntry`, `CheckState`, `TooltipState`, `ToastQueue`); none of `ui.kit`'s renderers is used,
   since they know only `ui.tokens.Theme`'s two looks.
10. **`prim` now names `ui.kit`** (same package as `ui`; `layers_tests`'s row for `pkg/prim` forbids
    only `final`, `flag`, `flow`, so it holds).

## 1. prim.Root

### 1.1 What it is

One value in the app's state, one call after each frame, one call in `draw`.

- `prim.Root {}` holds what the primitives remember between frames.
- `Root.frame` runs after each frame with the scene, and does, in one fixed order: scroll views
  read back (and a row asked into sight); the selection's point found; focus read by difference
  (blur, ring, focus to give back, a layer's home); a press that selected nothing clears the
  selection; one-line fields' presses (words, lines, drags); the caret's blink; anchors' boxes
  and the ring's; the tooltip and the toasts; the pointer's shape.
- `prim.root(mut v, r, layers)` in `draw`, first in the window's root stack: the catcher and
  Escape for the top layer.

The order matters and is the reason for one owner: the selection's point must be found before a
press may clear it; the focus kind must be read from the same frame's marks as the focus; the
caret's mark must be read after focus moved; the ring's box after the ring.

### 1.2 The file, compiled: pkg/prim/root.blood

New file. It is the API with its doc comments.

```blood
namespace prim

// The one owner of what a browser does for a page and `ui` leaves to the app: focus and its ring,
// focus given back, text selection and what a press clears, every scroll view, presses in one-line
// fields, the caret's blink and the pointer's shape. One value in the app's state (`Root`), one
// call after each frame (`Root.frame`), one call in `draw` (`root`).

/// The payload kind of the marks the primitives leave on nodes (`ui.engine.Mark.extra`): far past
/// `ui`'s own kinds, which its accessibility tree reads and this one it does not.
pub const MARK_PRIM: u8 = 225u8

/// What a mark says of its node (`mark`'s `bits`): text one reads (the I-beam over it), a link (the
/// hand), text one types in that `ui` does not know as a field (an editor drawn by the app: never
/// ringed, its caret blinks), a surface that keeps the keyboard and is never ringed (a divider), a
/// divider's resize shapes, and an editor that holds a selection (its caret is away).
pub const READS: u32 = 1u32
pub const LINK: u32 = 2u32
pub const TYPES: u32 = 4u32
pub const QUIET: u32 = 8u32
pub const RESIZE_EW: u32 = 16u32
pub const RESIZE_NS: u32 = 32u32
pub const RANGED: u32 = 64u32
/// What a panel is placed against (its box is kept each frame: `Root.rect`), and a control that has
/// a tooltip (shown after the pointer rests on it, or the keyboard's ring comes to it).
pub const ANCHOR: u32 = 128u32
pub const TIP: u32 = 256u32

/// Leaves a mark on the target node (the container open, the one just closed, or the leaf just
/// declared, as `View.describe` picks it): `bits` what it is, `stamp` a number that changes when
/// what it holds does (an editor's text and caret). It draws nothing, takes no room and no input.
pub fn mark<Msg>(mut v: ui.View<Msg>, bits: u32, stamp: u32) {
    // `ui` keeps the target node to itself, so it is asked to mark it (a traversal index no view
    // uses), and that mark is made the primitives' own.
    let n = v.decl.marks.len()
    v.describe_traversal(MARK_SEEK)
    if v.decl.marks.len() == n { return }
    let k = v.decl.marks.len()
    while k > 0 {
        k -= 1
        if v.decl.marks[k].extra == ui.engine.MARK_TRAVERSAL && v.decl.marks[k].aux0 == MARK_SEEK.to_u32() {
            v.decl.marks[k].extra = MARK_PRIM
            v.decl.marks[k].aux0 = bits
            v.decl.marks[k].aux1 = stamp
            return
        }
    }
}

/// The traversal index `mark` asks `ui` to leave, to find the mark it then takes over.
priv const MARK_SEEK: i32 = 1347569997

/// The target node is text one reads: the pointer is the I-beam over it.
pub fn reads<Msg>(mut v: ui.View<Msg>) { mark(mut v, READS, 0u32) }

/// The target node is a link: the pointer is the hand over it.
pub fn link<Msg>(mut v: ui.View<Msg>) { mark(mut v, LINK, 0u32) }

/// The target node is a surface that keeps the keyboard for its own keys and is never ringed (a
/// divider its arrows move); `across` or not, the pointer is the resize shape that way over it.
pub fn quiet<Msg>(mut v: ui.View<Msg>, resize: Option<bool>) { mark(mut v, QUIET | (if resize is .Some(across) { if across { RESIZE_EW } else { RESIZE_NS } } else { 0u32 }), 0u32) }

/// The target node is an editor the app draws itself (`draw_editor`): text one types in, so never
/// ringed, the I-beam over it, its caret blinking from each change of `e`.
pub fn types<Msg>(mut v: ui.View<Msg>, e: edit.Editor) {
    let (a, b) = e.span()
    let h = (((e.text.len() ^ (e.sel.caret << 20)) ^ (e.sel.anchor << 40)) ^ (e.composing.len() << 10)).wrapping_mul(std.hash.FNV_PRIME)
    mark(mut v, TYPES | READS | (if a < b { RANGED } else { 0u32 }), ((h >> 32) ^ h).to_u32())
}

/// The target node is what a panel opens from: its box is kept each frame for `Root.rect`.
pub fn anchor<Msg>(mut v: ui.View<Msg>) { mark(mut v, ANCHOR, 0u32) }

/// The target node has a tooltip saying `text`: the root shows it (`Root.tip`) once the pointer has
/// rested on the node, or the keyboard's ring has come to it. A screen reader hears nothing of it.
pub fn tips<Msg>(mut v: ui.View<Msg>, text: str) {
    let n = v.decl.marks.len()
    mark(mut v, TIP | ANCHOR, 0u32)
    if v.decl.marks.len() == n { return }
    let at = v.decl.bytes.len().to_u32()
    v.decl.bytes.push_bytes(text)
    for k in 0..v.decl.marks.len() {
        if v.decl.marks[k].extra == MARK_PRIM && v.decl.marks[k].aux0 == TIP | ANCHOR && v.decl.marks[k].value_len == 0u32 && v.decl.marks[k].aux2 == 0u32 {
            v.decl.marks[k].value_at = at
            v.decl.marks[k].value_len = text.len().to_u32()
            v.decl.marks[k].aux2 = 1u32
        }
    }
}

/// The words of the tooltip left on node `id` (`tips`), as the last frame declared it.
pub fn tip_text<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> str {
    let d = scene.slab.v.decl
    let .Some(node) = d.find(id) else { return "" }
    for mk in d.marks {
        if mk.node == node && mk.extra == MARK_PRIM && mk.aux0 & TIP != 0u32 {
            let bytes: [u8] = d.bytes.view_of()
            let (lo, hi) = (mk.value_at.to_u64(), mk.value_at.to_u64() + mk.value_len.to_u64())
            if hi <= bytes.len() { return std.text.from_utf8_lossy(bytes[lo..hi]) }
        }
    }
    ""
}

/// The primitives' mark on node `id` as the last frame declared it: its bits and its stamp.
pub fn marked<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> (u32, u32) {
    if id.is_none() { return (0u32, 0u32) }
    let d = scene.slab.v.decl
    let .Some(node) = d.find(id) else { return (0u32, 0u32) }
    let (lo, hi): (u64, u64) = (0, d.marks.len())
    while lo < hi {
        let mid = lo + (hi - lo) / 2
        if d.marks[mid].node < node { lo = mid + 1 } else { hi = mid }
    }
    let bits = 0u32
    let stamp = 0u32
    while lo < d.marks.len() && d.marks[lo].node == node {
        if d.marks[lo].extra == MARK_PRIM {
            bits = bits | d.marks[lo].aux0
            stamp = stamp ^ d.marks[lo].aux1
        }
        lo += 1
    }
    (bits, stamp)
}

/// How long a caret shows, and then hides, while its field waits.
pub const CARET_BLINK: i64 = 530000000

/// The caret's blink: what it is on and where (`mark`), since when (`since`), and whether it is
/// away now (`off`: between blinks, or while there is a selection).
@derive(Copy, Eq, Show)
pub struct Blink { mark: u64 = 0, since: i64 = 0, off: bool = false }

/// Whether a caret lit at `since` is between blinks at `now`.
pub fn blink_away(now: i64, since: i64) -> bool { now > since && (now - since) / CARET_BLINK % 2 == 1 }

/// Nanoseconds from `now` to the caret's next change, for a loop that sleeps: none while it holds.
pub fn Blink.due(b: Blink, now: i64) -> i64 { if now <= b.since { CARET_BLINK } else { CARET_BLINK - (now - b.since) % CARET_BLINK } }

/// Everything the primitives remember between frames.
pub struct Root {
    /// Where the keyboard is and how it came there, and the scopes open.
    focus: Focus = Focus {},
    /// The text selected by the pointer.
    sel: Selection = Selection {},
    /// Every scroll view but those the app keeps itself, as the last frame showed each.
    scrolls: Scrolls = Scrolls {},
    /// Presses in one-line fields.
    field_press: FieldPress = FieldPress {},
    /// The caret's blink.
    caret: Blink = Blink {},
    /// The pointer's shape, as last answered.
    cursor: ui.PointerCursor = ui.PointerCursor.Default,
    /// The control the ring goes round (none when none shows), and what the focused control is.
    ring: ui.Id = ui.Id.none(),
    kind: Kind = Kind.Control,
    /// The node a press over selectable text gave the keyboard to: quiet while it keeps it.
    pressed: ui.Id = ui.Id.none(),
    /// A row to bring into sight in its scroll view (`Root.reveal`), until it shows whole.
    show: Option<(ui.Id, ui.Id, f32)> = .None,
    /// Whether the window has the keys and whether motion is reduced, as the last frame was told.
    key: bool = true,
    still: bool = false,
    /// The box of every node marked an anchor, as the last frame laid it out, and the ring's.
    rects: Vec<(u64, ui.Rect)> = [],
    ring_at: Option<ui.Rect> = .None,
    /// The tooltip's timing, the control it is for, and the wall time of the frame before.
    tip: ui.kit.TooltipState = ui.kit.TooltipState.Hidden,
    tip_for: ui.Id = ui.Id.none(),
    tip_text: str = "",
    /// The toasts up now (`Root.toast` adds one), timed by the frames.
    toasts: ui.kit.ToastQueue = ui.kit.ToastQueue.new(),
    last: i64 = 0,
}

/// What the window knows that a scene does not: wall nanoseconds, whether the window has the keys,
/// a left press that came since the frame before (its click count and whether Shift was held),
/// whether the button is down, whether the caret holds lit (Reduce Motion), and the scroll views
/// the app keeps itself (`sync_scroll`), which the root leaves alone.
pub struct FrameIn {
    now: i64,
    key: bool = true,
    press: Option<(u64, bool)> = .None,
    held: bool = false,
    still: bool = false,
    own: Vec<ui.Id> = [],
    /// Surfaces that keep the keyboard and are never ringed, named by id: for a view that cannot
    /// leave the mark itself (`quiet`), as a test harness walking someone else's view.
    quiet: Vec<ui.Id> = [],
}

/// What one frame found, for the app to act on.
@derive(Copy, Eq)
pub struct FrameOut {
    /// The focus turn: a blur (`moved`), a focus to ask `ui` for (`ask`), the control to ring.
    turn: Turn = Turn {},
    /// Something the next frame draws changed: draw again.
    again: bool = false,
    /// The pointer's shape, when it changed: hand it to the window (`set_cursor`).
    cursor: Option<ui.PointerCursor> = .None,
    /// A press cleared the selection.
    cleared: bool = false,
    /// The window just went behind another: let hover go.
    left: bool = false,
    /// Nanoseconds until the root next changes by the clock alone (a caret's blink, a tooltip's
    /// delay): a loop that sleeps wakes by then. 0 for never.
    due: i64 = 0,
}

/// The turn to hand `update` (as the app's one message for it), when it says something: a move
/// of focus or a focus to ask for.
pub fn FrameOut.told(o: FrameOut) -> Option<Turn> { if o.turn.moved is .Some(_) || !o.turn.ask.is_none() { .Some(o.turn) } else { .None } }

/// Whether node `id` is one of `ui`'s fields, as the last frame declared them, focused or not.
pub fn is_field<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> bool {
    for f in scene.slab.v.fields { if f.id == id { return true } }
    false
}

/// What the control with the keyboard is: text when `ui` knows it as a field or a primitive marked
/// it typed in; quiet when marked so, named in `quiet`, or while it is the text a press selected in;
/// else a control.
pub fn kind_of<Msg>(scene: ui.Scene<Msg>, r: Root, f: ui.Id, quiet: Vec<ui.Id>) -> Kind {
    if f.is_none() { return Kind.Control }
    if is_field(scene, f) { return Kind.Text }
    let (bits, _) = marked(scene, f)
    if bits & TYPES != 0u32 { return Kind.Text }
    if bits & QUIET != 0u32 || f == r.pressed { return Kind.Quiet }
    for q in quiet { if q == f { return Kind.Quiet } }
    Kind.Control
}

/// The pointer's shape over node `on`: the I-beam over a field and text one reads, the hand over
/// a link, a divider's resize shape, else the arrow.
pub fn cursor_of<Msg>(scene: ui.Scene<Msg>, on: ui.Id) -> ui.PointerCursor {
    if on.is_none() { return ui.PointerCursor.Default }
    let (bits, _) = marked(scene, on)
    if bits & RESIZE_EW != 0u32 { return ui.PointerCursor.ResizeEW }
    if bits & RESIZE_NS != 0u32 { return ui.PointerCursor.ResizeNS }
    if bits & LINK != 0u32 { return ui.PointerCursor.Pointer }
    if bits & READS != 0u32 || is_field(scene, on) { return ui.PointerCursor.Text }
    ui.PointerCursor.Default
}

/// Whether a press on node `on`, which started no selection of its own, clears the one there is:
/// on nothing that takes it, in a field or in text one types in. One on a button or a row keeps
/// it, for its Copy.
pub fn press_clears<Msg>(scene: ui.Scene<Msg>, on: ui.Id) -> bool {
    on.is_none() || is_field(scene, on) || marked(scene, on).0 & TYPES != 0u32
}

/// A press over selectable text (`select_input`'s), for `update`: the selection follows it, and
/// the node pressed keeps the keyboard, unringed, until focus leaves it.
pub fn Root.press(mut r: Root, p: Press) {
    if p.push == Push.Down { r.pressed = p.owner }
    r.sel.press(p)
}

/// Asks for the keyboard on `id` (`Focus.to`): the one way `update` moves it.
pub fn Root.give(mut r: Root, id: ui.Id) { r.focus.to(id) }

/// Asks scroll view `list` to bring `row` into sight, the least it takes, over the next frames.
pub fn Root.reveal(mut r: Root, list: ui.Id, row: ui.Id) { r.show = .Some((list, row, std.f32.MAX)) }

/// After each frame, with the scene its events are in: reads it once and does, in the one right
/// order, what a browser does for a page. The scroll views are read back (fades, followed ends,
/// a row asked into sight); the selection's point is found; focus is read by difference (the blur,
/// the ring, the focus to give back or to a layer's home); a press that selected nothing clears
/// the selection; a press in a one-line field selects by words and lines; the caret blinks; the
/// pointer takes its shape. `layers` is what is open over the window, outermost first, `home`
/// where the keyboard goes when nothing holds it.
pub fn Root.frame<Msg>(mut r: Root, mut scene: ui.Scene<Msg>, f: FrameIn, layers: Vec<Layer<Msg>>, home: ui.Id) -> FrameOut {
    let out = FrameOut {}
    // 1. Scroll views.
    if sync_scrolls(mut scene, mut r.scrolls, f.now, f.own) { out.again = true }
    if r.show is .Some((list, row, seen)) {
        r.show = .None
        if scene.rect_of(list) is .Some(view) && scene.rect_of(row) is .Some(at) && scene.scroll_range_for(list.bits) is .Some(range) {
            if at.y == seen {
                // Laid out as it was before the scroll: the frame drawn next shows where it went.
                r.show = .Some((list, row, seen))
                out.again = true
            } else {
                let m = std.f32.min(REVEAL_MARGIN, std.f32.max(0.0, (view.h - at.h) / 2.0))
                let dy = if at.y < view.y + m { at.y - view.y - m } else if at.y + at.h > view.y + view.h - m { at.y + at.h - view.y - view.h + m } else { 0.0 }
                let y = scene.eph.scroll_of(list)
                if std.f32.abs(dy) >= 0.5 { let _ = scene.eph.scroll_by(list, dy, range.most, scene.now_ns) }
                // At an end it goes no further: then it is done.
                if scene.eph.scroll_of(list) != y {
                    for i in 0..r.scrolls.ids.len() { if r.scrolls.ids[i] == list.bits { r.scrolls.at[i].pinned = true } }
                    r.show = .Some((list, row, at.y))
                    out.again = true
                }
            }
        }
    }
    // 2. The selection's point, among the lines this frame drew.
    if r.sel.find(scene) { out.again = true }
    // 3. Focus.
    let focused = scene.focused()
    if focused != r.pressed { r.pressed = ui.Id.none() }
    let kind = kind_of(scene, r, focused, f.quiet)
    out.left = r.focus.key && !f.key
    let was = (r.focus.key, r.ring)
    out.turn = r.focus.sync(scene, f.key, kind, scopes_of(Scope { home }, layers))
    r.ring = out.turn.ring
    r.kind = kind
    if out.turn.moved is .Some(_) || was != (r.focus.key, r.ring) || f.still != r.still { out.again = true }
    r.key = f.key
    r.still = f.still
    // 4. A press that started no selection of its own clears the one there is.
    if f.press is .Some(_) && !r.sel.empty() && !r.sel.fresh && !r.sel.dragging && press_clears(scene, scene.hovered()) {
        r.sel.clear()
        out.cleared = true
        out.again = true
    }
    // 5. One-line fields: words, lines and drags.
    if r.field_press.sync(mut scene, f.press, f.held) { out.again = true }
    // 6. The caret: lit from each move, away between blinks and while there is a selection.
    let (bits, stamp) = marked(scene, focused)
    let mark = ((focused.bits ^ stamp.to_u64()).wrapping_mul(std.hash.FNV_PRIME) ^ (if scene.eph.caret is .Some(c) { c.at.to_u64() + 1 } else { 0 })).wrapping_mul(std.hash.FNV_PRIME)
    let ranged = bits & RANGED != 0u32 || (scene.eph.selection is .Some(x) && x.field == focused && x.anchor != x.head)
    if mark != r.caret.mark {
        r.caret.mark = mark
        r.caret.since = f.now
    }
    let off = kind == Kind.Text && f.key && (ranged || (!f.still && blink_away(f.now, r.caret.since)))
    if off != r.caret.off {
        r.caret.off = off
        out.again = true
    }
    if kind == Kind.Text && f.key && !ranged && !f.still { out.due = r.caret.due(f.now) }
    // 7. Anchors' boxes and the ring's, for what `draw` places by them.
    let d = scene.slab.v.decl
    let had = std.mem.take(mut r.rects)
    for mk in d.marks {
        if mk.extra != MARK_PRIM || mk.aux0 & ANCHOR == 0u32 { continue }
        let id = d.id[mk.node.to_u64()]
        if scene.rect_of(id) is .Some(at) { r.rects.push((id.bits, at)) }
    }
    if had != r.rects { out.again = true }
    let ring_at = shown_box(scene, r.ring)
    if ring_at != r.ring_at {
        r.ring_at = ring_at
        out.again = true
    }
    // 8. The tooltip: after the pointer rests on a control that has one, or the ring comes to it.
    let cfg = ui.kit.TooltipConfig {}
    let over = scene.hovered()
    let on = if !f.key { ui.Id.none() } else if marked(scene, over).0 & TIP != 0u32 { over } else if marked(scene, r.ring).0 & TIP != 0u32 { r.ring } else { ui.Id.none() }
    let before = (r.tip, r.tip_for)
    if on != r.tip_for {
        if !r.tip_for.is_none() { r.tip.on_leave(cfg) }
        if !on.is_none() {
            r.tip.on_enter(cfg)
            r.tip_text = tip_text(scene, on)
        }
        r.tip_for = on
    }
    if f.press is .Some(_) { r.tip.on_pointer_down() }
    let dt = if r.last == 0 || f.now <= r.last { 0u32 } else { std.num.min((f.now - r.last) / 1000000, 1000).to_u32() }
    let _ = r.tip.tick(dt, cfg)
    if !r.toasts.is_empty() {
        if r.toasts.tick(dt) > 0 { out.again = true }
        if !r.toasts.is_empty() { out.due = if out.due == 0 { TOAST_TICK } else { std.num.min(out.due, TOAST_TICK) } }
    }
    r.last = f.now
    if before != (r.tip, r.tip_for) { out.again = true }
    if r.tip is .HoverDelay { elapsed_ms } {
        let left = (cfg.open_delay_ms - std.num.min(elapsed_ms, cfg.open_delay_ms)).to_i64() * 1000000 + 1000000
        out.due = if out.due == 0 { left } else { std.num.min(out.due, left) }
    }
    // 9. The pointer's shape.
    let shape = if f.key { cursor_of(scene, scene.hovered()) } else { ui.PointerCursor.Default }
    if shape != r.cursor {
        r.cursor = shape
        out.cursor = .Some(shape)
    }
    out
}

/// How far in from a scroll view's edges a row asked into sight is brought.
pub const REVEAL_MARGIN: f32 = 24.0

/// In `update`, with the turn `Root.frame` found: asks `ui` for the focus it wants, and gives
/// back what focus left, for the app to end what a blur ends there.
pub fn Root.took<Msg>(r: Root, turn: Turn, mut cmds: ui.Cmds<Msg>) -> Option<Moved> {
    let _ = r
    if !turn.ask.is_none() { cmds.focus(turn.ask) }
    turn.moved
}

/// The box of anchor `id` (a node marked `anchor` or `tips`) as the last frame laid it out.
pub fn Root.rect(r: Root, id: ui.Id) -> Option<ui.Rect> {
    for p in r.rects { if p.0 == id.bits { return .Some(p.1) } }
    .None
}

/// The tooltip to show now: its words and the box of the control it is for. None while none shows.
pub fn Root.tip_shown(r: Root) -> Option<(str, ui.Rect)> {
    if r.tip_for.is_none() || !r.tip.is_visible() || r.tip_text.is_empty() { return .None }
    let at = r.rect(r.tip_for)?
    .Some((r.tip_text.clone(), at))
}

/// How long a toast stays, and how often the root looks at its toasts while any is up.
pub const TOAST_MS: u32 = 5000u32
pub const TOAST_TICK: i64 = 250000000

/// Shows a toast for `TOAST_MS`, which the person can dismiss; its id, for `Root.untoast`.
pub fn Root.toast(mut r: Root, tone: ui.kit.ToastTone, title: str, detail: str) -> u64 { r.toasts.push(tone, title.clone(), detail.clone(), TOAST_MS, true) }

/// Takes toast `id` down.
pub fn Root.untoast(mut r: Root, id: u64) { let _ = r.toasts.dismiss(id) }

/// The side of its anchor a panel opens on, and how it lines up along that side.
@derive(Copy, Eq, Show)
pub enum Side { Below, Above, After, Before }
@derive(Copy, Eq, Show)
pub enum Along { Start, Center, End }

/// Where a panel `w` by `h` goes against `anchor` inside `vp`: on `side`, `gap` off it, lined up
/// `along` it; on the opposite side when it does not fit there and that side has more room; then
/// moved the least that keeps it `PLACE_EDGE` inside `vp`.
pub fn place_at(anchor: ui.Rect, w: f32, h: f32, vp: ui.Rect, side: Side, along: Along, gap: f32) -> ui.Rect {
    let down = side == Side.Below || side == Side.Above
    let (lead, trail) = if down { (anchor.y - vp.y, vp.y + vp.h - anchor.y - anchor.h) } else { (anchor.x - vp.x, vp.x + vp.w - anchor.x - anchor.w) }
    let need = (if down { h } else { w }) + gap + PLACE_EDGE
    let first = side == Side.Above || side == Side.Before
    let on_lead = if first { lead >= need || lead >= trail } else { trail < need && lead > trail }
    let (a0, a1, size) = if down { (anchor.x, anchor.x + anchor.w, w) } else { (anchor.y, anchor.y + anchor.h, h) }
    let run = match along {
        Along.Start => a0,
        Along.Center => std.f32.floor((a0 + a1 - size) / 2.0),
        Along.End => a1 - size,
    }
    let x = if down { run } else if on_lead { anchor.x - gap - w } else { anchor.x + anchor.w + gap }
    let y = if !down { run } else if on_lead { anchor.y - gap - h } else { anchor.y + anchor.h + gap }
    let cx = std.f32.max(vp.x + PLACE_EDGE, std.f32.min(x, vp.x + vp.w - PLACE_EDGE - w))
    let cy = std.f32.max(vp.y + PLACE_EDGE, std.f32.min(y, vp.y + vp.h - PLACE_EDGE - h))
    ui.Rect.new(std.f32.floor(cx), std.f32.floor(cy), w, h)
}

/// How far inside the window a placed panel is kept.
pub const PLACE_EDGE: f32 = 8.0

/// The rows of a list of `n` equal rows `row_h` tall that show in a view `view` tall scrolled to
/// `y`, with `over` more past each edge: `first..end`, and the room the rows before and after take.
@derive(Copy, Eq, Show)
pub struct Window { first: u64, end: u64, before: f32, after: f32 }

pub fn window(n: u64, row_h: f32, y: f32, view: f32, over: u64) -> Window {
    if n == 0 || row_h <= 0.0 { return Window { first: 0, end: 0, before: 0.0, after: 0.0 } }
    let top = std.f32.max(0.0, y)
    let a = std.f32.floor(top / row_h).to_f64().to_u64()
    let b = std.f32.ceil((top + std.f32.max(view, row_h)) / row_h).to_f64().to_u64()
    let first = std.num.min(n, if a > over { a - over } else { 0 })
    let end = std.num.min(n, b + over)
    Window { first, end, before: first.to_f32() * row_h, after: (n - end).to_f32() * row_h }
}

/// Whether the caret shows now: a kit's field inks its caret clear while it does not.
pub fn Root.caret_on(r: Root) -> bool { !r.caret.off }

/// In `draw`, once, first in the window's root: a press off the top layer's panel closes it and
/// reaches nothing under it, unless that layer lets presses through (`Layer.pass`), and Escape
/// closes the innermost layer. Declared before the panels, so their own presses are theirs.
pub fn root<Msg: std.Clone>(mut v: ui.View<Msg>, r: Root, layers: Vec<Layer<Msg>>) {
    let _ = r
    if layers.is_empty() { return }
    let top = layers[layers.len() - 1]
    // A modal layer takes every press itself and gates the window's keys: it binds its own Escape.
    if top.scope.modal { return }
    if !top.pass { catcher(mut v, top.close.clone()) }
    v.key(ui.KeyIn.Escape, ui.Mods {}, top.close.clone())
}

/// What shows of box `id` inside whatever clips it (a scroll, a panel), as the last frame showed
/// it: where the focus ring goes. None when less than a point of it shows.
pub fn shown_box<Msg>(scene: ui.Scene<Msg>, id: ui.Id) -> Option<ui.Rect> {
    if id.is_none() { return .None }
    let r = scene.rect_of(id)?
    let ix = scene.slab.v.decl.find(id)?
    let u = ix.to_u64()
    if u >= scene.slab.shown.clip.len() { return .Some(r) }
    let c = scene.slab.shown.clip[u]
    if ui.engine.is_no_clip(c) { return .Some(r) }
    let x = std.f32.max(r.x, c.x)
    let y = std.f32.max(r.y, c.y)
    let w = std.f32.min(r.x + r.w, c.x + c.w) - x
    let h = std.f32.min(r.y + r.h, c.y + c.h) - y
    if w < 1.0 || h < 1.0 { .None } else { .Some(ui.Rect.new(x, y, w, h)) }
}
```

### 1.3 The change to pkg/prim/layer.blood

```diff
-pub struct Layer<Msg> { scope: Scope, close: Msg }
+/// `pass`: presses outside the layer's panel go on to what lies under it (a list that goes with
+/// typing, as the @ list), so the root lays no catcher for it.
+pub struct Layer<Msg> { scope: Scope, close: Msg, pass: bool = false }
```

`dismiss`, `scopes_of`, `catcher` and `place` stay as they are.

### 1.4 The change inside Focus.sync (pkg/prim/focus.blood)

Signature and every existing test unchanged (all of `focus_tests` pass with it). Two insertions:

```diff
     }
+    // A focus asked for that has landed is done, before this frame decides anything: a layer that
+    // opens or closes in the very frame it lands is then seen, not skipped.
+    if !f.ask.is_none() && now == f.ask { f.ask = ui.Id.none() }
     // The scopes open: each keeps what opened it; the innermost one closed is the one to leave.
     let opened = false
 ...
     let top = if f.open.is_empty() { Scope {} } else { f.open[f.open.len() - 1].scope }
+    // A layer that opens takes over a focus still being asked for under it.
+    if opened && !f.ask.is_none() && !top.root.is_none() && !within(scene, f.ask, top.root) { f.ask = ui.Id.none() }
```

Why: the decisions (layer opened, layer closed, modal, give back home) sit inside
`if f.ask.is_none() { … }`. When Escape closed a dialog and Enter reopened it before a frame had
seen the focus given back land, `f.ask` was still set, the "opened" frame skipped the block, and
on later frames `opened` was false: the dialog stayed open with the keyboard nowhere. Kit test 7
holds it. One edge remains and is left: a layer *closed* before any frame saw its home focused
goes home, not back to its opener (the pending ask is for the home that is gone); a frame follows
every event in a real window, so it needs two events inside one frame.

### 1.5 What existing primitives must leave marks (no signature changes)

A mark is left on "the target node" as `View.describe` picks it: the container still open before
its first child, else the container just closed, else the leaf just declared.

| Where | Call to add | Effect |
|---|---|---|
| `prim.select_input` (select.blood:265), last line | `reads(mut v)` | I-beam over selectable text |
| `prim.draw_editor` (editor_view.blood:289), on the node that takes the editor's input | `types(mut v, e)` | never ringed, I-beam, caret blink restarts on every change of text, caret or composition, caret away while a range is selected |
| `kit/tabs.blood` `seam` (line 134), after its `v.col` | `prim.quiet(mut v, .Some(!across))` (a seam drawn across is dragged up and down; check the sense against `groups.blood` when wiring) | never ringed, keeps the keyboard, resize shape |
| kit links that are nodes of their own (a link button, `file_chip`'s path) | `prim.link(mut v)` | the hand |
| `ui` fields (`v.field`) | nothing | `is_field` finds them in `scene.slab.v.fields`, focused or not |

A link inside flowed text (`kit/inline.blood`) is not a node, so no mark can sit on it; the app
keeps asking `link_at` and overrides the shape (section 1.8, row 14).

### 1.6 What an app still connects, and why

1. **The frame call**, after each frame, with the scene: the root reads what `ui` laid out, and
   `draw` gets the state read-only, so nothing can be remembered there.
2. **One message for the turn** (`Msg.Focused { turn }`) and `cmds.focus(turn.ask)` in `update`
   (`Root.took`): only `update` holds `ui.Cmds`, and only the app can post itself a message.
3. **The layers list**, outermost first: a stored closure cannot capture, so the root cannot keep
   "how to close this" itself; the app's table of `prim.Layer { scope, close, pass }` is that.
4. **The window's facts** in `FrameIn`: wall time, whether the window has the keys, Reduce Motion,
   and the press (click count, Shift) and whether the button is held. `ui` exposes none of the
   last three to a scene (it counts clicks only for `on_input` owners), so an app with no native
   hook passes `press: .None` and loses exactly two things: a press on nothing does not clear a
   text selection, and a double or triple click in a one-line field does not select by word and
   line. Everything else is on with defaults.
5. **`home`**: where the keyboard goes when nothing holds it (none is allowed).
6. **Acting on `FrameOut`**: `cursor` to `set_cursor`, `again` to `invalidate`, `left` to letting
   hover go, `due` to the loop's sleep. The root cannot reach the window.
7. **In `draw`**: `prim.root(…)` first; the kit's `Theme.rooted(r)`; `focus_ring(v, r.ring_at)`,
   `tip_layer` and `toasts` last. Looks are the kit's, so the root draws none of them.
8. **`Root.press(p)`** for the `Press` that `select_input` sends, and `Root.give(id)` wherever
   `update` moves the keyboard.

### 1.7 For direction D (probe): the exact lines

D.md 1.9 asks that the root be made with defaults, return the `prim.Turn`, work with no layers and
no home, and know quiet surfaces. All four hold and are tested (test 17). probe's two functions
become:

```blood
priv fn turn<S, Msg>(mut f: prim.Root, mut p: Page<S, Msg>, m: Model, key: bool, home: ui.Id) -> prim.Turn {
    let layers: Vec<prim.Layer<Msg>> = []
    f.frame(mut p.scene, prim.FrameIn { now: p.now_ns.to_i64(), key, still: true, quiet: m.quiet.clone() }, layers, home).turn
}
priv fn fresh() -> prim.Root { prim.Root {} }
```

What D changes against its stand-in: pass `m.quiet` in `FrameIn.quiet` (the field exists for
this), and where the walk still calls `kind_here` to know what to expect, read `f.kind` after the
frame (`Root.kind`: Text, Quiet or Control), which also knows marked editors and marked quiet
surfaces that `kind_here` cannot. `Model.quiet` stays for views that leave no mark. `still: true`
keeps the caret lit and `due` at 0, so nothing in a walk depends on the clock. One call after each
input, as D has it.

### 1.8 For direction F: today's connections, call by call

Line numbers are `abd4a0c`'s. "Stays" means the app keeps it as it is.

| # | Today | Becomes | Changes |
|---|---|---|---|
| 1 | `App.focus: prim.Focus`, `App.sel`, `App.scrolls`, `App.field_press`, `caret_since`/`caret_mark`/`caret_off`, `pressed_bits`, `reads` | one `App.root: prim.Root` (`a.root.focus`, `.sel`, `.scrolls`, `.field_press`, `.caret`, `.pressed`) | field paths only |
| 2 | main.blood:113 `prim.sync_scrolls(scene, a.scrolls, now, own)` | step 1 of `Root.frame`, `FrameIn.own` = the same `own` list (transcripts, threads) | none |
| 3 | main.blood:50, 109 `prim.sync_scroll` on the transcripts and the chat list; `pin_end`, `held_still`, `keep_grown` | stays, before `Root.frame` | none |
| 4 | main.blood:127 `a.sel.find(scene)` | step 2 | none |
| 5 | main.blood:130-135, 378 `keep_lit` | `a.root.reveal(list, row)` where the list's rows are all built; `keep_lit` stays for the model list, whose far rows are reckoned by height | optional |
| 6 | keys.blood:251 `focus_kind`, main.blood:192-195 `a.focus.sync(scene, a.active, kind, a.scopes())` | step 3; `FrameIn.key = a.active`, layers `a.layers()`, home `draft_id(a)`; the kind from marks: draft via `types` in `draw_editor`, fields by `is_field`, seams and crossings via `quiet` in the kit's `seam`, selectable text via `Root.press` | see B1 |
| 7 | main.blood:201, 341 `told` then `r.send(Msg.Focused { turn })`; update.blood:289 `a.blurred(m.from)`, `cmds.focus(turn.ask)` | `out.told()` then the same send; `if a.root.took(turn, mut cmds) is .Some(m) { a.blurred(m.from) }` | none |
| 8 | `App.give(cmds, id)` (`Focus.to`) | `a.root.give(id)` inside `App.give` | none |
| 9 | main.blood:203 ring via `focus_box`/`clip_of`/`cut` (keys.blood) | `a.root.ring_at` (`prim.shown_box`, the same arithmetic moved); `focus_box`'s app-only cases (a ring tight on a question card's row) stay as an override of the box | none |
| 10 | copying.blood `App.press_text`: `pressed_bits = …`, `a.sel.press(p)` | `a.root.press(p)`; holding a followed transcript still stays | none |
| 11 | copying.blood `clear_elsewhere`/`press_clears`, main.blood:1307 | step 4, from `FrameIn.press` | see B2 |
| 12 | main.blood:669-679 `press_field` → `a.field_press.sync(scene, a.pressed, held)`; 1303-1306 `a.pressed` from `Menu.down_kind()` | step 5; `FrameIn.press = a.pressed` (kind & 255, kind >= 256), `FrameIn.held = Menu.held…` as today | none |
| 13 | main.blood:683-695 `caret_mark`, 1288-1297 blink, kit/motion `caret_away`, window.blood theme tweak | step 6 and `Theme.rooted(a.root)` in `draw`; `FrameIn.still = a.still \|\| fl.on` (the frame log holds the caret lit) | see B3 |
| 14 | main.blood:283-294 cursor: resize over the sidebar's handle and seams, text from `reads_at`, hand from `link_at` | step 9 gives `a.root.cursor`; the app sets `if over_sidebar_handle { ResizeEW } else if link { Pointer } else { a.root.cursor }` when that differs from what it last set. `reads_at` (context.blood:434) goes once messages, replies and thoughts carry `reads` (they do through `select_input`); `link_at` stays for inline links and paths | see B4 |
| 15 | main.blood:343 `left` → post `EV_MOVE` off-window | `out.left` | none |
| 16 | view/lists.blood:50 `catcher(v, a)` (only while `a.list_open()`, always `Msg.CloseModels`), keys.blood:168 Escape chain | `prim.root(mut v, a.root, a.layers())` in window.blood where `catcher` is declared now | see B5 |
| 17 | view/lists.blood:20-41 `App.layers()`, `App.scopes()` | `layers()` stays (add `pass: true` on the @ and / list's layer); `scopes()` goes | none |
| 18 | `select_name`, IME, `keep_caret`, `Msg.Walk`, ⌘ hints, seam hover delay, `focus_line` debug, `margin_press`, `drag_scroll`, `know_paths` | stay, after `Root.frame`, reading `a.root.focus` and `out.turn` | none |

Behaviour that changes, each to be decided by F (each has a way to keep today's exactly):

- **B1 (kind from marks).** Today a seam is Quiet by an id test in `focus_kind`; with the root it
  is Quiet only if the kit's `seam` carries the mark. Miss the mark and a seam reached by Tab is
  ringed and a press on it gives the keyboard home. `model_tests` catches it.
- **B2 (press clears).** Today's condition is `a.margin is .Some(_)` (a press AppKit saw) and
  `press_clears` = hovered none, or the draft, or a field route. The root's: `FrameIn.press` is
  some, and hovered none, or a `ui` field (focused or not; today only the focused one has a
  route), or a node marked `types`. Wider by one case: a press in a field that does not yet have
  the keyboard now clears in the same frame instead of the next.
- **B3 (caret).** The same arithmetic (530 ms, lit from each move, away with a range). The mark
  now also changes when the composition changes, so the caret relights while an IME composes.
- **B4 (cursor).** `FrameOut.cursor` is told only on change, and is the arrow whenever the window
  does not have the keys. Today's code sets the shape every frame the hover changes; the result is
  the same if the app composes as in row 14.
- **B5 (catcher and Escape).** The root's catcher sends the *top layer's* `close`, not a fixed
  `Msg.CloseModels`, and exists for every non-modal, non-`pass` top layer, where today only
  `a.list_open()` lays one. So popovers and panels that today stay open under an outside press
  would close on it. To keep today's exactly: mark those layers `pass: true`. And `prim.root`
  binds Escape to the top layer's close, declared first; `keys.blood:168`'s chain binds Escape
  too and does `prim.dismiss(a.layers())` first. Two bindings of one key at window level: the
  first declared wins. Either drop `prim.dismiss` from the chain and let the root's binding close
  layers (the chain keeps dragging, Unfind, LeaveSteps, Home, Stop for when no layer is open:
  `prim.root` binds nothing then), or keep the chain whole and declare it before `prim.root`. The
  first is the design; `dismiss`'s "never past a modal" holds either way, since the root binds
  nothing under a modal top.
- **B6 (Focus.sync, section 1.4).** A layer opened in the frame an asked focus lands now gets the
  keyboard. No test of the app depends on the old behaviour (the package's own all pass).

## 2. The kit's base set

### 2.1 What an ordinary app expects, against what kit/ has

Has already (unchanged): buttons (four kinds, four sizes, busy and open states), chips, one-line
fields in three looks with a refused state, search field, title edit, list rows (aside, toggle,
gauge, marks), tiles, segments (a segmented control), tabs and strips with dividers, alerts and
alert bars, list notices, notice bars, the asking card, the suspense boundary (skeleton and
failure), spinner, gauge, kbd, section labels, the dotted separator, focus ring, faded scroll,
image viewer, table sheet, file chips, audio bar.

Judged, in rank order. The rank is value to a person starting an app, with dependencies first;
the implementer can stop after any row and the kit is coherent (each row lands with its gallery
entry, its tests and its README line).

| Rank | Component | Verdict | State machine | File |
|---|---|---|---|---|
| 1 | Labelled field with its error (`labelled`) | add | none | form.blood |
| 2 | Checkbox | add | `ui.kit.CheckState` | check.blood |
| 3 | Switch | add | a bool | check.blood |
| 4 | Radio group | add | `prim.rove` | check.blood |
| 5 | Panel and menu | add | `ui.kit.MenuState`, `MenuEntry`; `prim.place_at` | panel.blood |
| 6 | Select | add (needs 5) | the menu's | panel.blood |
| 7 | Dialog and confirmation | add | `prim.Layer` modal | dialog.blood |
| 8 | Tooltip | add | `ui.kit.TooltipState` in the root | panel.blood |
| 9 | Toast | add | `ui.kit.ToastQueue` in the root | toast.blood |
| 10 | Progress | add | none | form.blood |
| 11 | Badge | add | none | form.blood |
| 12 | Empty state | add | none | form.blood |
| 13 | Separator | has the dotted one; add the plain `rule` | none | form.blood |
| 14 | Virtual list | add, equal rows only | `prim.window` | list.blood |

The prototype keeps toasts and the virtual list in form.blood; move `toasts` (with `TOAST_W`,
`TOAST_EDGE`) to `kit/toast.blood`, `virtual_list` (with `VIRTUAL_OVER`) to `kit/list.blood`, and
`Theme.rooted` to `kit/theme.blood`. In the repository every file is `namespace final`.

Two rules of the final-ui skill meet this set and are kept as the *app's* rules, not the kit's:
rule 11 (errors inline, never a toast or dialog) governs Final's own views; the kit offers toasts
and dialogs because other apps expect them, and `kit/README.md` says when each is right.

Name check against the app at `abd4a0c` (`layers_tests` fails a kit name the app declares): one
clash, `PANEL_GAP` in view/composer.blood, so the kit's gap is `POP_GAP`. No other new name is
declared outside `kit/`. Run the check again against the tree as it is when implementing.

### 2.2 Each component

Common to all: disabled is "no message" (`Option<Msg>` none) or `live: false`, dimmed by the
kit's one rule and no Tab stop; hover and press fills are a list row's (`row_surface`); the ring
is the window's one ring (`Root.ring_at`); Space and Enter on a focused control are `ui`'s own
activation; a press gives the keyboard back home (the root). Gallery entries go in a new "Base"
section of `view/gallery.blood`, each control sending `Msg.Home` as the others do, so
`model_tests` holds them with no test of their own.

**1. `labelled(v, key, label, hint, error, t, body)`.** States: plain, with hint, with error (the
line under it in `destructive`; the field itself takes `refused: true` from the caller). The
line's room (`FIELD_NOTE_H`) is kept in every state, so nothing moves. Keys: the control's own.
Role: the label is text before the control; the error is a polite live region
(`describe_live_polite`), said as it comes. Gallery: one with a hint, one with an error over a
refused `text_field`.

**2. `checkbox(v, key, label, state, msg, t)`.** States: unchecked, checked, indeterminate (a
dash), each at rest, hover, pressed, focused (ring), disabled. Keys: Space, Enter. Role: a
selectable control with `ui.CHECKED` while checked; "mixed" appended to its name for the dash.
`describe_switch` is not used: it is for `Kind.Button` nodes and the kit's controls are rows.
Gallery: the three states and a disabled one.

**3. `switch(v, key, label, on, msg, t)`.** States: off, on, and the five above. Keys: Space,
Enter. Role: selectable with `CHECKED`, its name "<label>, on|off". The knob does not slide:
the kit's motion is stepped, and a two-state control answers at once. Gallery: off, on, disabled.

**4. `radio_group(v, key, name, options, at, live, t, pick)`.** States: one chosen; each radio at
rest, hover, pressed, focused; the group disabled. Keys on a focused radio: Up/Left the one
before, Down/Right the one after, round; Home, End; each *picks* (as a web radio group), and the
app moves the keyboard with it: `a.root.give(radio_id(group, i))` in the pick's arm. Each radio
is a Tab stop (`ui` cannot take a node out of the Tab order; AGENTS.md says so of every
composite). Role: `describe_radio(on)`, name "<option>, i of n"; the group says its `name`.
Gallery: three options.

**5. `panel(v, key, at, paper, t, body)` and `menu(v, key, anchor, vp, entries, state, w, paper,
t, step, take)`.** The panel is the shell every pop-up shares: raised paper, hairline, notch,
dithered shadow, at a rect from `prim.place_at`. The menu draws `ui.kit.MenuEntry`s: an action
(shortcut at its end via `kbd`, `destructive` in that ink, disabled dimmed), a rule, a section
label. States: closed (not drawn), open with one action lit (the `grain` fill of a lit row).
Keys while open (window-level `v.key`, computed in `draw` from the state machine: the message for
Down is `step(state after move_next)`): Up, Down round the takeable actions, Home, End, a letter
to the next action starting with it (`typeahead`), Enter and Space take the lit one; Escape and a
press outside are the root's. The keyboard sits on the menu's rows box, marked quiet (no ring:
the highlight says where it is). The app holds one `ui.kit.MenuState`, makes it with
`menu_opened(entries)`, lists a `prim.Layer { scope: Scope { root: panel_id(scope, key), home:
menu_home(scope, key) }, close }` while `state.open`, and draws the menu when
`root.rect(anchor id)` is known (the anchor is marked with `prim.anchor`; `select` marks itself).
The pointer does not move the highlight (hover has its own fill); Final's lists do that with
`point_model` from the frame loop, and a kit menu can too with `step`. Role: the rows box says
"menu", expanded; each action selectable, `SELECTED` while lit, `DISABLED` when off, its
shortcut after its name. Gallery: a menu button that opens the six-entry menu of the tests.

**6. `select(v, key, name, value, placeholder, open, w, msg, t)`.** The control only; its list is
a `menu` of one action an option, anchored on it. States: empty (placeholder, muted), chosen,
open (held in its pressed fill), hover, pressed, focused, disabled. Keys: Space, Enter open it;
then the menu's. Role: "<name>: <value>", `EXPANDED` while open. Gallery: one empty, one
chosen, one disabled.

**7. `dialog(v, key, title, w, close, t, body)`, `dialog_text`, `dialog_actions`, `confirm(v,
key, Confirm, yes, no, t)`.** A card centred over a scrim that takes every press. Its layer is
modal (`Scope { root: dialog_id(…), home, modal: true }`): Tab and presses stay inside, focus
sent outside comes back, and the keyboard returns to the opener on close. Escape is bound by the
dialog itself to `close` (decision 8). `confirm`'s home is its `no` button (`confirm_home`), so
Enter straight after it opens does the safe thing; its Escape is `no`. No motion: it comes and
goes at once, as the viewer. Role: `describe_dialog`, its title as the pane's title and a
heading. Gallery: a button that opens a destructive confirmation.

**8. `tooltip(v, text)` after a control, `tip_layer(v, r, vp, t)` once.** The root shows it
after the pointer has rested `ui.kit`'s 450 ms on the control, at once when moving from one
tooltip to the next within 300 ms, and when the keyboard's ring comes to the control; a press, the
pointer leaving or the window going behind hides it. An inverted box (ink paper, paper ink),
`TEXT_XS` medium, over the control, under it when there is no room, kept inside the window, cut
at `TIP_MAX_W`. It takes no input and no room. Role: none; it is decorative and the control's own
accessible name must already say what it does (an icon button's does). Gallery: an icon button
with one.

**9. `toasts(v, key, q, t, dismiss)` with `Root.toast(tone, title, detail)`.** A stack at the
lower right, newest lowest, each a card: the done dot (Success), the failed mark (Error), none
(Info, Warning), a title on one line, a detail wrapped under it, a Dismiss button. Gone after
`prim.TOAST_MS` (5 s), timed by the root's frames (`FrameOut.due` keeps a sleeping loop coming
back). States: shown, dismissed, expired. Keys: the Dismiss button is a Tab stop. Role: each a
polite live region. Gallery: a button that raises one of each tone.

**10. `progress(v, key, name, share, w, t)`.** The kit's `gauge` in ink over `selected`,
`PROGRESS_H` tall; `share < 0` is unknown progress, the kit's `march` (still under Reduce
Motion). Role: "<name>, 40 percent" with `describe_range`, or "<name>, in progress". Gallery:
0, 0.4, 1 and unknown.

**11. `badge(v, key, text, kind, t)`.** `Plain`, `Done`, `Failed`, `Strong`; `TAG_H` tall, micro
medium, never a control. Colour is never the only sign: Done and Failed carry their word. Role:
text. Gallery: the four.

**12. `empty_state(v, key, bits, title, text, t, body)`.** A `GLYPH_*` drawn four points a cell
in muted ink, a title, a muted line, and `body` for the one button. Role: text and the button.
Gallery: one with a button, in a box of fixed height.

**13. `rule(v, key, w, t)`.** One row of `hairline`; decorative. Gallery: between two entries.

**14. `virtual_list(v, key, b, r, n, row_h, w, t, row)`.** Equal rows only: `prim.window` says
which rows show (from `r.scrolls`, the last frame) and spacers stand for the rest, inside
`faded_scroll`. `row` draws row `i` with `v.row_ix(i, …)` (the kit's `list_row` does). 10,000
rows build about 20. The first frame has no view height and builds one row past `VIRTUAL_OVER`;
the root's `again` brings the next. Rows not built are not Tab stops and cannot be revealed by
id: bring row `i` into view by scrolling to `i * row_h`. Gallery: a 1,000-row list 120 points
tall.

### 2.3 The code, compiled

kit/check.blood:

```blood
namespace final

// Choices: a checkbox, a switch and a group of radios. Each is one row, its box on the rows' glyph
// column and its words after it; the whole row takes the press, and Space or Enter with the
// keyboard on it does the same (`ui`'s own, for a focused control).

/// The side of a checkbox's and a radio's box, and a switch's track.
pub const CHECK_SIDE: f32 = 14.0
pub const SWITCH_W: f32 = 26.0
pub const SWITCH_H: f32 = 14.0

/// A dash, a checkbox's mark while only some of what it stands for is on.
pub const GLYPH_DASH: str = "........|........|........|.######.|.######.|........|........|........"

/// A choice row's box: no fill at rest, `accent` under the pointer and `selected` pressed, as a
/// list's row; one that cannot be taken is at the theme's `dim` and takes nothing.
priv fn choice_row<Msg>(mut v: ui.View<Msg>, live: bool, t: Theme) -> ui.StyleId {
    v.style(ui.Style { pad: ui.Insets { left: SPACE_3, right: SPACE_4 }, ..row_surface(t, live, false) })
}

/// A checkbox: its box (`CHECK_SIDE`, a hairline on raised paper; filled with ink and the check in
/// the paper's colour while on, a dash while `Indeterminate`) and `label` after it. A press, Space
/// or Enter sends `msg`; without one it is disabled. A screen reader hears its label, whether it
/// is checked, and "mixed" for the dash.
pub fn checkbox<Msg>(mut v: ui.View<Msg>, key: str, label: str, state: ui.kit.CheckState, move msg: Option<Msg>, t: Theme) {
    let live = msg is .Some(_)
    let on = !(state is .Unchecked)
    let box = v.style(ui.Style { bg: .Some(if on { t.fg } else { t.input }), border: .Some(if on { t.fg } else { t.hairline_hover }), border_w: HAIRLINE, radius: NOTCH_RADIUS })
    v.row(key, ui.Box { style: choice_row(mut v, live, t), w: .Hug, h: .Fixed { pt: H_CONTROL }, gap: SPACE_4, align: .Center }) { mut v =>
        if move msg is .Some(m) { v.on_click(move m) }
        v.describe((if state is .Checked { ui.CHECKED } else { 0u8 }) | (if live { 0u8 } else { ui.DISABLED }) | ui.SELECTABLE, if state is .Indeterminate { "$label, mixed" } else { label.clone() })
        v.stack("box", ui.Box { style: box, w: .Fixed { pt: CHECK_SIDE }, h: .Fixed { pt: CHECK_SIDE }, align: .Center, justify: .Center }) { mut v =>
            if on { bitmap(mut v, "mark", if state is .Checked { GLYPH_CHECK } else { GLYPH_DASH }, t.body) }
        }
        v.decorative()
        v.text("label", label, ink(mut v, TEXT_MD, SANS, t.fg))
        v.decorative()
    }
}

/// A switch: `label`, then a track (`SWITCH_W` by `SWITCH_H`: `selected` off, ink on) with a square
/// knob at its off or on end. A press, Space or Enter sends `msg`; without one it is disabled.
pub fn switch<Msg>(mut v: ui.View<Msg>, key: str, label: str, on: bool, move msg: Option<Msg>, t: Theme) {
    let live = msg is .Some(_)
    let track = v.style(ui.Style { bg: .Some(if on { t.fg } else { t.selected }), radius: NOTCH_RADIUS, pad: ui.Insets.all(SPACE_1) })
    let knob = v.style(ui.Style { bg: .Some(if on { t.body } else { t.muted }) })
    let said = if on { "on" } else { "off" }
    v.row(key, ui.Box { style: choice_row(mut v, live, t), w: .Hug, h: .Fixed { pt: H_CONTROL }, gap: SPACE_4, align: .Center }) { mut v =>
        if move msg is .Some(m) { v.on_click(move m) }
        v.describe((if on { ui.CHECKED } else { 0u8 }) | (if live { 0u8 } else { ui.DISABLED }) | ui.SELECTABLE, "$label, $said")
        v.text("label", label, ink(mut v, TEXT_MD, SANS, t.fg))
        v.decorative()
        v.row("track", ui.Box { style: track, w: .Fixed { pt: SWITCH_W }, h: .Fixed { pt: SWITCH_H }, justify: if on { .End } else { .Start } }) { mut v =>
            v.rect("knob", ui.Box { style: knob, w: .Fixed { pt: SWITCH_H - SPACE_1 * 2.0 }, h: .Fixed { pt: SWITCH_H - SPACE_1 * 2.0 } })
        }
        v.decorative()
    }
}

/// A group of radios named `name`, one a row: a square box with a filled middle on the one at
/// `at`, and its words. A press picks one (`pick`); with the keyboard on a radio, Up and Down (and
/// Left and Right) pick the one before or after, round, Home and End the first and last, and the
/// app moves the keyboard along (`Root.give(radio_id(group, i))` as it takes the pick). Not `live`,
/// none can be taken.
pub fn radio_group<Msg: std.Clone>(mut v: ui.View<Msg>, key: str, name: str, options: Vec<str>, at: u64, live: bool, t: Theme, pick: |u64| -> Msg) {
    let n = options.len()
    v.col(key, ui.Box { w: .Hug }) { mut v =>
        v.describe(0u8, name)
        for i in 0..n {
            let on = i == at
            let box = v.style(ui.Style { bg: .Some(t.input), border: .Some(if on { t.fg } else { t.hairline_hover }), border_w: HAIRLINE, radius: NOTCH_RADIUS })
            let dot = v.style(ui.Style { bg: .Some(t.fg) })
            let said = options[i].clone()
            let pos = i + 1
            v.row_ix(i, ui.Box { style: choice_row(mut v, live, t), w: .Hug, h: .Fixed { pt: H_CONTROL }, gap: SPACE_4, align: .Center }) { mut v =>
                if live { v.on_click(pick(i)) }
                v.describe_radio(on)
                v.describe((if live { 0u8 } else { ui.DISABLED }), "$said, $pos of $n")
                if live {
                    for k in [ui.KeyIn.Up, ui.KeyIn.Down, ui.KeyIn.Left, ui.KeyIn.Right, ui.KeyIn.Home, ui.KeyIn.End] {
                        if prim.rove(k, i, n, k == ui.KeyIn.Left || k == ui.KeyIn.Right) is .Some(to) { v.on_key(k, ui.Mods {}, pick(to)) }
                    }
                }
                v.stack("box", ui.Box { style: box, w: .Fixed { pt: CHECK_SIDE }, h: .Fixed { pt: CHECK_SIDE }, align: .Center, justify: .Center }) { mut v =>
                    if on { v.rect("dot", ui.Box { style: dot, w: .Fixed { pt: 6.0 }, h: .Fixed { pt: 6.0 } }) }
                }
                v.decorative()
                v.text("label", options[i], ink(mut v, TEXT_MD, SANS, t.fg))
                v.decorative()
            }
        }
    }
}

/// The radio of group `group` (its id) that the keyboard goes to with a pick of `i`.
pub fn radio_id(group: ui.Id, i: u64) -> ui.Id { group.index(i) }
```

kit/panel.blood:

```blood
namespace final

// What opens over the window from a control: a panel placed against its anchor, a menu and a select
// on it, a tooltip. Each is drawn in the window's root stack, after the page, and is a
// `prim.Layer` in the app's list while it is open, so the root closes it and returns the keyboard.

/// The gap between a panel and what it opens from, and the padding inside a panel of rows.
pub const POP_GAP: f32 = SPACE_3
pub const PANEL_PAD: f32 = SPACE_2

/// A raised panel at `at` (window points, from `prim.place_at`): raised paper in a hairline on the
/// one corner, notched into `paper` (the colour under it), a dithered shadow under its foot. It is
/// keyed `key`, and its box, the layer's root, is `key`/"panel". `body` lays out what it holds.
@inline
pub fn panel<Msg>(mut v: ui.View<Msg>, key: str, at: ui.Rect, paper: ui.Color, t: Theme, body: |mut ui.View<Msg>| -> ()) {
    let style = v.style(ui.Style { overlay: true, pad: ui.Insets.all(PANEL_PAD), ..card_surface(t) })
    v.col(key, ui.Box { w: .Fill, h: .Fill, pad: ui.Insets { left: at.x, top: at.y } }) { mut v =>
        v.col("panel", ui.Box { style, w: .Fixed { pt: at.w } }) { mut v =>
            notch_marks(mut v, paper, t.hairline)
            body(mut v)
            shadow_below(mut v, "shadow", at.w, PANEL_PAD + HAIRLINE, t.shadow)
        }
    }
}

/// The id of the panel `key` declared in scope `under`: its layer's root.
pub fn panel_id(under: ui.Id, key: str) -> ui.Id { under.child(key).child("panel") }

/// The room a menu's rule takes.
pub const MENU_RULE_H: f32 = SPACE_4 + CELL

/// How tall a menu of `entries` is, to place it before it is drawn.
pub fn menu_height(entries: [ui.kit.MenuEntry]) -> f32 {
    let h: f32 = PANEL_PAD * 2.0 + HAIRLINE * 2.0
    for e in entries {
        h += match e {
            ui.kit.MenuEntry.Action { id: _, label: _, shortcut: _, disabled: _, destructive: _ } => ROW_H,
            ui.kit.MenuEntry.Separator => MENU_RULE_H,
            ui.kit.MenuEntry.SectionHeader { label: _ } => H_SM,
        }
    }
    h
}

/// A menu `w` wide opened from the anchor whose box is `anchor`, in a window `vp`: `entries` as rows
/// (an action with its shortcut at its end, one that is `destructive` in that ink, a disabled one
/// dimmed; a rule; a section's label), the one `state` highlights lit. Up and Down move the
/// highlight round the actions that can be taken, Home and End go to the first and last, a letter
/// goes to the next action that starts with it, and Enter and Space take the one lit: each move
/// sends `step` with the state after it. A click or a take sends `take` with the entry's place.
/// Escape and a press off it are the root's (its `prim.Layer`: root `panel_id(scope, key)`, home
/// `menu_home(scope, key)`).
pub fn menu<Msg: std.Clone>(mut v: ui.View<Msg>, key: str, anchor: ui.Rect, vp: ui.Rect, entries: [ui.kit.MenuEntry], state: ui.kit.MenuState, w: f32, paper: ui.Color, t: Theme, step: |ui.kit.MenuState| -> Msg, take: |u64| -> Msg) {
    let at = prim.place_at(anchor, w, menu_height(entries), vp, .Below, .Start, POP_GAP)
    let inner = w - PANEL_PAD * 2.0 - HAIRLINE * 2.0
    let lit = state.select_highlighted(entries)
    panel(mut v, key, at, paper, t) { mut v =>
        v.col("rows", ui.Box { w: .Fill }) { mut v =>
            // The rows' box holds the keyboard, unringed: the highlight says where it is.
            v.on_click(step(state))
            prim.quiet(mut v, .None)
            v.describe(ui.EXPANDED, "menu")
            let down = state
            let _ = down.move_next(entries)
            v.key(ui.KeyIn.Down, ui.Mods {}, step(down))
            let up = state
            let _ = up.move_prev(entries)
            v.key(ui.KeyIn.Up, ui.Mods {}, step(up))
            let home = state
            let _ = home.move_first(entries)
            v.key(ui.KeyIn.Home, ui.Mods {}, step(home))
            let end = state
            let _ = end.move_last(entries)
            v.key(ui.KeyIn.End, ui.Mods {}, step(end))
            if lit is .Some(i) {
                v.key(ui.KeyIn.Enter, ui.Mods {}, take(i.to_u64()))
                v.key(ui.KeyIn.Space, ui.Mods {}, take(i.to_u64()))
            }
            let seen: Vec<u8> = []
            for i in 0..entries.len() {
                match entries[i] {
                    ui.kit.MenuEntry.Action { id: _, label, shortcut, disabled, destructive } => {
                        let on = lit is .Some(l) && l.to_u64() == i
                        // A letter goes to the next action that starts with it.
                        let low = std.text.lower(label)
                        let first: [u8] = low
                        if !disabled && first.len() > 0 && first[0] < 128u8 && first[0] != ' ' && !seen.contains(first[0]) {
                            seen.push(first[0])
                            let s = state
                            if s.typeahead(entries, low[0..1]) { v.key(ui.KeyIn.Char { ch: first[0].to_u32() }, ui.Mods {}, step(s)) }
                        }
                        let said = if shortcut.is_empty() { label.clone() } else { "$label, $shortcut" }
                        v.row_ix(i, ui.Box { style: v.style(row_surface(t, !disabled, on)), w: .Fixed { pt: inner }, h: .Fixed { pt: ROW_H }, align: .Center }) { mut v =>
                            if !disabled { v.on_click(take(i)) }
                            v.describe((if on { ui.SELECTED } else { 0u8 }) | (if disabled { ui.DISABLED } else { 0u8 }) | ui.SELECTABLE, said)
                            v.stack("in", ui.Box { w: .Fixed { pt: inner }, h: .Fixed { pt: ROW_H } }) { mut v =>
                                if on { row_fill(mut v, inner, ROW_H, t.input, t) }
                                v.row("words", ui.Box { w: .Fixed { pt: inner }, h: .Fixed { pt: ROW_H }, align: .Center, gap: ROW_GAP, pad: ui.Insets { left: MENU_ROW_PAD, right: MENU_ROW_PAD } }) { mut v =>
                                    let room = inner - MENU_ROW_PAD * 2.0 - (if shortcut.is_empty() { 0.0 } else { kbd_width(mut v, shortcut) + ROW_GAP })
                                    v.text("name", prim.ellipsize(mut v, label, ui.Font.sized(TEXT_MD, SANS), room), ink(mut v, TEXT_MD, SANS, if destructive { t.destructive } else { t.fg }))
                                    v.spacer("gap", .Fill, .Fixed { pt: 0.0 })
                                    if !shortcut.is_empty() { kbd(mut v, "keys", shortcut, t) }
                                }
                            }
                            v.decorative()
                        }
                    }
                    ui.kit.MenuEntry.Separator => {
                        v.row_ix(i, ui.Box { w: .Fixed { pt: inner }, h: .Fixed { pt: MENU_RULE_H }, align: .Center }) { mut v => separator(mut v, "rule", "", inner, t) }
                        v.decorative()
                    }
                    ui.kit.MenuEntry.SectionHeader { label } => {
                        v.row_ix(i, ui.Box { w: .Fixed { pt: inner }, h: .Fixed { pt: H_SM }, align: .Center }) { mut v => section_label(mut v, "label", "", label, 0.0, ui.Insets { left: MENU_ROW_PAD }, t) }
                    }
                }
            }
        }
    }
}

/// Where the keyboard is while menu `key` (declared in scope `under`) is open: its layer's home.
pub fn menu_home(under: ui.Id, key: str) -> ui.Id { panel_id(under, key).child("rows") }

/// A menu's state as it opens: open, its first action lit.
pub fn menu_opened(entries: [ui.kit.MenuEntry]) -> ui.kit.MenuState {
    let s = ui.kit.MenuState { open: true }
    let _ = s.move_first(entries)
    s
}

/// A select's control: an Outline box `w` wide and `H_CONTROL` tall with the chosen `value` (or
/// `placeholder`, muted) and the pop-up chevron, held in its pressed fill while its menu is up
/// (`open`). A press, Space or Enter sends `msg` (open its menu: `menu` with one action an option,
/// anchored on this control, which is marked an anchor); without one it is disabled. `name` is
/// what a screen reader hears before its value.
pub fn select<Msg>(mut v: ui.View<Msg>, key: str, name: str, value: str, placeholder: str, open: bool, w: f32, move msg: Option<Msg>, t: Theme) {
    let live = msg is .Some(_)
    let style = v.style(ui.Style { bg: .Some(if open { t.selected } else { t.input }), hover_bg: if live && !open { .Some(t.accent) } else { .None }, pressed_bg: if live { .Some(t.selected) } else { .None }, border: .Some(t.hairline), hover_border: .Some(if live { t.hairline_hover } else { t.hairline }), border_w: HAIRLINE, radius: NOTCH_RADIUS, opacity: if live { 1.0 } else { t.dim } })
    let shown = if value.is_empty() { placeholder.clone() } else { value.clone() }
    v.row(key, ui.Box { style, w: .Fixed { pt: w }, h: .Fixed { pt: H_CONTROL }, align: .Center, gap: SPACE_3, pad: ui.Insets { left: FIELD_INSET, right: SPACE_4 } }) { mut v =>
        if move msg is .Some(m) { v.on_click(move m) }
        v.describe((if open { ui.EXPANDED } else { 0u8 }) | (if live { 0u8 } else { ui.DISABLED }), "$name: $shown")
        let room = w - FIELD_INSET - SPACE_4 - SPACE_3 - 8.0 - HAIRLINE * 2.0
        v.text("value", prim.ellipsize(mut v, shown, ui.Font.sized(TEXT_MD, SANS), room), ink(mut v, TEXT_MD, SANS, if value.is_empty() { t.muted } else { t.fg }))
        v.spacer("gap", .Fill, .Fixed { pt: 0.0 })
        bitmap(mut v, "chevron", GLYPH_UPDOWN, t.muted)
    }
    prim.anchor(mut v)
}

/// The widest a tooltip grows; longer words are cut.
pub const TIP_MAX_W: f32 = 240.0

/// A control's tooltip: called right after the control, it leaves `text` on it (`prim.tips`). It
/// draws nothing: `tip_layer` shows the one tooltip the root has up.
pub fn tooltip<Msg>(mut v: ui.View<Msg>, text: str) { prim.tips(mut v, text) }

/// The tooltip the root shows now, drawn once, last in the window's root stack: its words in a
/// small inverted box over the control they are for, centred on it, under it when there is no
/// room over it (`vp` is the window). It takes no input and no room, and a screen reader hears
/// nothing of it: the control's own name says what it does.
pub fn tip_layer<Msg>(mut v: ui.View<Msg>, r: prim.Root, vp: ui.Rect, t: Theme) {
    let .Some((text, anchor)) = r.tip_shown() else { return }
    let font = ui.Font.sized(TEXT_XS, SANS_MEDIUM)
    let w = std.f32.min(TIP_MAX_W, std.f32.ceil(v.measure_text(text, font)) + SPACE_4 * 2.0)
    let at = prim.place_at(anchor, w, H_ICON_SM, vp, .Above, .Center, SPACE_2)
    let style = v.style(ui.Style { bg: .Some(t.fg), radius: NOTCH_RADIUS })
    v.col("tip", ui.Box { style: v.style(ui.Style { overlay: true, blocks_input: false }), w: .Fill, h: .Fill, pad: ui.Insets { left: at.x, top: at.y } }) { mut v =>
        v.row("box", ui.Box { style, w: .Fixed { pt: w }, h: .Fixed { pt: H_ICON_SM }, align: .Center, justify: .Center }) { mut v =>
            v.text("text", prim.ellipsize(mut v, text, font, w - SPACE_4 * 2.0), ink(mut v, TEXT_XS, SANS_MEDIUM, t.body))
        }
    }
    v.decorative()
}
```

kit/dialog.blood:

```blood
namespace final

// A dialog: a card in the middle of the window over a scrim, modal (its `prim.Layer`'s scope is
// modal, so Tab and presses stay inside it and Escape closes it).

/// How wide a dialog is, and its padding.
pub const DIALOG_W: f32 = 360.0
pub const DIALOG_PAD: f32 = SPACE_8

/// A dialog `w` wide: the window behind it under a scrim that takes every press, and a card with
/// `title` and `body` (its words, its fields, then `dialog_actions`). Keyed `key`; its card, the
/// layer's root, is `dialog_id(scope, key)`. Escape sends `close` (the layer's own close). A screen
/// reader hears a dialog named `title`.
@inline
pub fn dialog<Msg: std.Clone>(mut v: ui.View<Msg>, key: str, title: str, w: f32, close: Msg, t: Theme, body: |mut ui.View<Msg>| -> ()) {
    let scrim = v.style(ui.Style { overlay: true, blocks_input: true, bg: .Some(t.shadow) })
    let card = v.style(ui.Style { pad: ui.Insets.all(DIALOG_PAD), ..card_surface(t) })
    v.col(key, ui.Box { style: scrim, w: .Fill, h: .Fill, align: .Center, justify: .Center }) { mut v =>
        // The scrim gates the window's own keys, the root's Escape among them: the dialog binds its own.
        v.key(ui.KeyIn.Escape, ui.Mods {}, close.clone())
        v.col("card", ui.Box { style: card, w: .Fixed { pt: w }, gap: SPACE_4 }) { mut v =>
            v.describe_dialog()
            v.describe_pane_title(title)
            v.text("title", prim.ellipsize(mut v, title, ui.Font.sized(TEXT_H3, SANS_MEDIUM), w - DIALOG_PAD * 2.0 - HAIRLINE * 2.0), ink(mut v, TEXT_H3, SANS_MEDIUM, t.fg))
            v.describe_heading()
            body(mut v)
        }
    }
}

/// The id of dialog `key`'s card, declared in scope `under`: its layer's root.
pub fn dialog_id(under: ui.Id, key: str) -> ui.Id { under.child(key).child("card") }

/// A dialog's words: muted, wrapped to its room.
pub fn dialog_text<Msg>(mut v: ui.View<Msg>, key: str, text: str, t: Theme) {
    v.text_box(key, text, .Fill, .Hug, v.style(ui.Style { font: ui.Font.sized(TEXT_MD, SANS), color: .Some(t.muted) }))
}

/// A dialog's buttons: at its foot, on its right, the one that goes on last.
@inline
pub fn dialog_actions<Msg>(mut v: ui.View<Msg>, body: |mut ui.View<Msg>| -> ()) {
    v.row("actions", ui.Box { w: .Fill, gap: SPACE_4, justify: .End, pad: ui.Insets { top: SPACE_4 } }) { mut v => body(mut v) }
}

/// A question that needs a yes before something that cannot be taken back: what will happen
/// (`title`), what it means (`text`), and two buttons, `no` (Outline) then `yes` (Destructive when
/// `destructive`, else Primary). Its layer's home is the `no` button (`confirm_home`), so Enter
/// right after it opens does the safe thing; its close is `no`'s message.
pub struct Confirm { title: str, text: str = "", yes: str = "OK", no: str = "Cancel", destructive: bool = false }

pub fn confirm<Msg: std.Clone>(mut v: ui.View<Msg>, key: str, c: Confirm, yes: Msg, no: Msg, t: Theme) {
    dialog(mut v, key, c.title, DIALOG_W, no.clone(), t) { mut v =>
        if !c.text.is_empty() { dialog_text(mut v, "text", c.text, t) }
        dialog_actions(mut v) { mut v =>
            button(mut v, "no", "", c.no, .Outline, .Default, .Some(no.clone()), t)
            button(mut v, "yes", "", c.yes, if c.destructive { .Destructive } else { .Primary }, .Default, .Some(yes.clone()), t)
        }
    }
}

/// Where the keyboard goes as confirm `key` (declared in scope `under`) opens: its `no` button.
pub fn confirm_home(under: ui.Id, key: str) -> ui.Id { dialog_id(under, key).child("actions").child("no") }
```

kit/form.blood (with the toasts, the virtual list and `Theme.rooted`, to be moved as 2.1 says):

```blood
namespace final

// What a form and a page are made of besides their controls: a field with its label and its error,
// a progress bar, a badge, an empty state, a rule, toasts, and a long list of equal rows.

/// The room under a labelled control for its hint or its error.
pub const FIELD_NOTE_H: f32 = 16.0

/// A control under its `label`, with one line under it: `error` in `destructive` when there is one
/// (said to a screen reader as it comes), else `hint` in muted ink, else nothing; the line's room
/// is kept either way, so nothing moves when an error comes or goes. `body` is the control (a
/// `text_field` with `refused` set while there is an error, a `select`, …).
@inline
pub fn labelled<Msg>(mut v: ui.View<Msg>, key: str, label: str, hint: str, error: str, t: Theme, body: |mut ui.View<Msg>| -> ()) {
    v.col(key, ui.Box { w: .Fill, gap: SPACE_2 }) { mut v =>
        v.text("label", label, ink(mut v, TEXT_SM, SANS_MEDIUM, t.fg))
        body(mut v)
        v.row("under", ui.Box { w: .Fill, h: .Fixed { pt: FIELD_NOTE_H }, align: .Center }) { mut v =>
            if !error.is_empty() {
                v.text_box("error", error, .Fill, .Hug, ink(mut v, TEXT_XS, SANS, t.destructive))
                v.describe_live_polite()
            } else if !hint.is_empty() { v.text_box("hint", hint, .Fill, .Hug, ink(mut v, TEXT_XS, SANS, t.muted)) }
        }
    }
}

/// How tall a progress bar is.
pub const PROGRESS_H: f32 = FIELD_CELL * 2.0

/// A progress bar `w` wide named `name`: a gauge of `share` (0..1) in ink over a quiet rest; with
/// no share known (below 0) a band marching along it (still under Reduce Motion). A screen reader
/// hears its name and percent, or "in progress".
pub fn progress<Msg>(mut v: ui.View<Msg>, key: str, name: str, share: f32, w: f32, t: Theme) {
    v.row(key, ui.Box { w: .Fixed { pt: w }, h: .Fixed { pt: PROGRESS_H } }) { mut v =>
        if share < 0.0 {
            v.describe(0u8, "$name, in progress")
            march(mut v, "band", w, PROGRESS_H, t.fg, t.still)
        } else {
            let s = std.f32.min(1.0, share)
            let pct = std.f32.floor(s * 100.0 + 0.5).to_f64().to_u64()
            v.describe(0u8, "$name, $pct percent")
            v.describe_range(s, 0.0, 1.0)
            gauge(mut v, "bar", w, PROGRESS_H, s, t.fg, t.selected)
        }
    }
}

/// What a badge says of its thing: nothing in particular, that it is done, that it failed, or a
/// count or a state to notice.
@derive(Copy, Eq, Show)
pub enum BadgeKind { Plain, Done, Failed, Strong }

pub const TAG_H: f32 = 18.0

/// A badge: one or two words in micro medium on a small notched box, never a control. `Plain` is
/// muted on `accent`; `Done` and `Failed` are their hue's ink in a hairline of it; `Strong` is the
/// paper's colour on ink.
pub fn badge<Msg>(mut v: ui.View<Msg>, key: str, text: str, kind: BadgeKind, t: Theme) {
    let (bg, edge, fg) = match kind {
        BadgeKind.Plain => (t.accent, ui.Color.clear(), t.muted),
        BadgeKind.Done => (ui.Color.clear(), t.done, t.done),
        BadgeKind.Failed => (ui.Color.clear(), t.destructive, t.destructive),
        BadgeKind.Strong => (t.fg, ui.Color.clear(), t.body),
    }
    let style = v.style(ui.Style { bg: .Some(bg), border: .Some(edge), border_w: HAIRLINE, radius: NOTCH_RADIUS, pad: ui.Insets { left: SPACE_3, right: SPACE_3 } })
    v.row(key, ui.Box { style, w: .Hug, h: .Fixed { pt: TAG_H }, align: .Center }) { mut v =>
        v.text("text", text, ink(mut v, TEXT_XS, SANS_MEDIUM, fg))
    }
}

/// How many points a cell of an empty state's mark is.
pub const EMPTY_SCALE: f32 = 4.0

/// A page or a pane with nothing in it yet: a mark, what is missing (`title`), what brings it
/// (`text`, muted, wrapped), and `body` for the one button that does, all centred in the room
/// given. Its mark is a bitmap (`bits`, a `GLYPH_*`) drawn large in muted ink; none when empty.
@inline
pub fn empty_state<Msg>(mut v: ui.View<Msg>, key: str, bits: str, title: str, text: str, t: Theme, body: |mut ui.View<Msg>| -> ()) {
    v.col(key, ui.Box { w: .Fill, h: .Fill, align: .Center, justify: .Center, gap: SPACE_4, pad: ui.Insets.all(SPACE_12) }) { mut v =>
        if !bits.is_empty() {
            let (cols, rows) = bitmap_size(bits)
            v.canvas_static("mark", ui.Size { w: cols.to_f32() * EMPTY_SCALE, h: rows.to_f32() * EMPTY_SCALE }, |mut c| { paint_bitmap(mut c, bits, 0.0, 0.0, EMPTY_SCALE, t.muted) })
            v.decorative()
        }
        v.text("title", title, ink(mut v, TEXT_H3, SANS_MEDIUM, t.fg))
        if !text.is_empty() { v.text_box("text", text, .Hug, .Hug, v.style(ui.Style { font: ui.Font.sized(TEXT_MD, SANS), color: .Some(t.muted), text_align: .Some(ui.TextAlign.Center) })) }
        body(mut v)
    }
}

/// A plain rule `w` wide (0 to fill): one row of `hairline`, between the parts of a panel or a
/// page (the dotted `separator` is the transcript's, with its label).
pub fn rule<Msg>(mut v: ui.View<Msg>, key: str, w: f32, t: Theme) {
    v.rect(key, ui.Box { style: v.style(ui.Style { bg: .Some(t.hairline) }), w: if w > 0.0 { .Fixed { pt: w } } else { .Fill }, h: .Fixed { pt: HAIRLINE } })
    v.decorative()
}

/// How wide a toast is and how far the stack stands off the window's corner.
pub const TOAST_W: f32 = 320.0
pub const TOAST_EDGE: f32 = SPACE_8

/// The toasts of `q` at the window's lower right, the newest lowest: each a card with a mark for
/// its tone (the done dot, the failed mark, none), its title, its detail under it in muted ink,
/// and a dismiss button when it can be dismissed (`dismiss` with its id). They take presses only
/// on themselves, and each is said to a screen reader as it comes.
pub fn toasts<Msg>(mut v: ui.View<Msg>, key: str, q: ui.kit.ToastQueue, t: Theme, dismiss: |u64| -> Msg) {
    if q.is_empty() { return }
    let card = v.style(ui.Style { overlay: true, pad: ui.Insets { left: SPACE_6, top: SPACE_4, right: SPACE_4, bottom: SPACE_4 }, ..card_surface(t) })
    let room = TOAST_W - SPACE_6 - SPACE_4 - HAIRLINE * 2.0
    v.col(key, ui.Box { style: v.style(ui.Style { overlay: true, blocks_input: false }), w: .Fill, h: .Fill, align: .End, justify: .End, gap: SPACE_4, pad: ui.Insets.all(TOAST_EDGE) }) { mut v =>
        let items = q.items()
        for i in 0..items.len() {
            let lead: f32 = match items[i].tone { ui.kit.ToastTone.Success => 4.0 + SPACE_4, ui.kit.ToastTone.Error => 8.0 + SPACE_4, _ => 0.0 }
            let words = room - lead - (if items[i].dismissible { H_ICON_SM + SPACE_4 } else { 0.0 })
            v.row_ix(items[i].id, ui.Box { style: card, w: .Fixed { pt: TOAST_W }, gap: SPACE_4, align: .Center }) { mut v =>
                v.describe_live_polite()
                match items[i].tone {
                    ui.kit.ToastTone.Success => bitmap(mut v, "mark", GLYPH_DOT, t.done),
                    ui.kit.ToastTone.Error => bitmap(mut v, "mark", GLYPH_FAILED, t.destructive),
                    _ => (),
                }
                v.col("words", ui.Box { w: .Fixed { pt: words } }) { mut v =>
                    v.text("title", prim.ellipsize(mut v, items[i].title, ui.Font.sized(TEXT_MD, SANS_MEDIUM), words), ink(mut v, TEXT_MD, SANS_MEDIUM, t.fg))
                    if !items[i].detail.is_empty() { v.text_box("detail", items[i].detail, .Fill, .Hug, v.style(ui.Style { font: ui.Font.sized(TEXT_SM, SANS), color: .Some(t.muted) })) }
                }
                if items[i].dismissible { button(mut v, "dismiss", "xmark", "Dismiss", .Ghost, .IconSm, .Some(dismiss(items[i].id)), t) }
            }
        }
    }
}

/// How many rows past each edge a virtual list builds, so a scroll shows rows at once.
pub const VIRTUAL_OVER: u64 = 8

/// A list of `n` equal rows `row_h` tall in a scroll view `key`, `w` wide in box `b`, that builds
/// only the rows in view and a few past each edge (`prim.window`, from where the root's last frame
/// found it scrolled, `r.scrolls`): `row` draws row `i` (as `v.row_ix(i, …)`, `row_h` tall). The
/// fades at its edges are `faded_scroll`'s.
@inline
pub fn virtual_list<Msg>(mut v: ui.View<Msg>, key: str, b: ui.Box, r: prim.Root, n: u64, row_h: f32, w: f32, t: Theme, row: |mut ui.View<Msg>, u64| -> ()) {
    let id = v.scope_id().child(key).child("list")
    let at = r.scrolls.of(id)
    let win = prim.window(n, row_h, at.y, at.view, VIRTUAL_OVER)
    faded_scroll(mut v, key, b, r.scrolls, w, t) { mut v =>
        if win.before > 0.0 { v.spacer("before", .Fixed { pt: w }, .Fixed { pt: win.before }) }
        for i in win.first..win.end { row(mut v, i) }
        if win.after > 0.0 { v.spacer("after", .Fixed { pt: w }, .Fixed { pt: win.after }) }
    }
}

/// The theme as the root has the window this frame: Reduce Motion, the selection greyed while the
/// window is behind, and the caret clear while it is between blinks.
pub fn Theme.rooted(t: Theme, r: prim.Root) -> Theme {
    Theme { still: r.still, selection: if r.key { t.selection } else { t.selected }, primary: if r.caret.off { t.body_clear } else { t.primary }, ..t }
}
```

And one line in kit/marks.blood: `@inline` before `pub fn faded_scroll` (trap 2 below).

## 3. Compiler and ui traps hit

Each cost a round; each is settled in the code above.

1. **`View.last_closed` is private.** A package cannot find "the target node" as `View.describe`
   does:
   `[check] rejected sealed_field_read: `last_closed` is private: read it through a public function of its package (prim.mark) at pkg/prim/root.blood:28:19`.
   Fix (`prim.mark`): ask `ui` to leave a mark it has no use for (`v.describe_traversal(n)` with a
   number no view uses), find that mark and make it the primitives' own. `v.decl.marks` and
   `v.decl.bytes` are writable from a package.
2. **A closure that captures a closure parameter cannot go to a plain function.** `menu` passes
   `panel` a body that calls its own `step` and `take`; `virtual_list` passes `faded_scroll` one
   that calls `row`:
   `[access] rejected view_escapes: borrowed view … `v` borrows `lit` here … `v` holds a view of local `lit` past its scope`.
   Fix: `@inline` on the function that takes the body (`panel`, `dialog`, `dialog_actions`,
   `labelled`, `empty_state`, `faded_scroll`), as the app's own `popover` already is. Rule for the
   kit: every component that takes a `body` is `@inline`.
3. **A `move` parameter cannot be moved inside a nested closure**:
   `[access] rejected moved_read_param: cannot move out of read parameter `no``. `confirm` and
   `dialog` take `Msg: std.Clone` and clone.
4. **Stored closures capture nothing** (as PLAN says):
   `[check] unsupported closure: a closure or function can be stored or returned only as a `fn(T) -> R`, and only if it captures nothing`.
   Test helpers are named functions.
5. **`@derive(std.Clone)` is refused** on non-linear types
   (`rejected derive_attr: remove Clone; non-linear types implement Clone automatically`).
6. **`scene.field_route(id)` answers only for the focused field.** For the pointer's shape over a
   field that is not focused use `scene.slab.v.fields` (`prim.is_field`).
7. **A full-window modal backdrop gates window keys, and the first binding declared for a key
   wins even when it is the gated one.** With the root's Escape declared first and the dialog's
   second, Escape did nothing. Hence decision 8.
8. **Space is `ui.KeyIn.Space`, not `Char { ch: ' ' }`; `Char.ch` is a `u32`.** A `str` has no
   `.slice`: `s[a..b]`.
9. **Indexing a temporary array in an assignment** (`a.size = ["S", "M"][i]`) is refused with a
   message that points elsewhere:
   `[access] rejected mut_place_empty: a `mut` argument names an empty or missing place … at demo/main.blood:42:5 (expr 0)`
   (the whole `match`). Bind the array first.
10. **Template interpolation in names.** `"$of-tip"` and friends are fine; anything computed goes
    in a `let` first, so the string holds only `$name`.
11. **In headless tests, bindings are those of the last frame drawn.** A key or a press sent
    straight after another fires the *old* frame's message (a second Down moved the menu from the
    state before the first; a press after a catcher closed a menu hit the catcher again). Draw a
    frame after every input, as a window does (`b_key`, `b_click` in the kit's tests).
12. **Anchors lag one frame.** The first frames of a headless scene lay text out twice; a box read
    back then can be stale. `Root.frame` sets `again` whenever an anchor's box changed, so the
    next draw places by the settled box.
13. **Float equality after a scroll** differs in the sixth digit (359.769287 vs 359.769226):
    compare with a tolerance.
14. **`blood lint`** flags `clone` then `clear` (use `std.mem.take`); its `unwired_export` warnings
    for the new components go once the gallery uses them, and `swappable_str_params` advice on
    `labelled`, `select` and `empty_state` is the same advice `text_field` already carries.

## 4. Tests

### 4.1 pkg/prim/root_tests.blood (17 tests, all passing; the file follows)

Tests 1 to 8 are the cases of `focus_tests` and `layer_tests` run through `Root.frame` with *no
kind passed in*; the expected values are those of the originals.

| # | Test | Expected |
|---|---|---|
| 1 | Blur is told whatever takes focus away | press on a field: `Moved { from: none, to: name, came: Pointer }`; a frame with no change: no move; press on a button, Tab, an asked focus: each `from` and `to` right; the focused field removed from the view: `gone: true`, `again`, `told()` some |
| 2 | Ring rules | none after a press; none after a key following a press; on the control Tab reached; none while `key: false` with `left` and `again` set and no move told; back when the window returns; a field reached by the keyboard: no ring, `Root.kind == Text` found by the root |
| 3 | Asked focus | asked each frame until it lands (`came: Asked`, ringed); one that never lands is asked exactly `FOCUS_TRIES` (30) times, then told as a blur with `gone: true`; the turn after is only the ring |
| 4 | Press on a control gives the keyboard home | the button's message is sent once, `turn.ask == home`, no ring; after it lands, `came: Pointer`; a press on the field asks nothing; a node marked `quiet` keeps the keyboard (`kind == Quiet`); so does the node `Root.press` named, until focus leaves it (`pressed` none after); Tab to a control keeps it, ringed |
| 5 | An asked focus wins over home | either order gives `turn.ask == asked` and it lands ringed |
| 6 | A layer takes and returns the keyboard | opened: `ask == the layer's home`; closed after a keyboard open: `ask == opener`, then ringed; opened by a press: closed, `ask == window home` |
| 7 | A modal layer keeps focus | focus sent outside: `ask == the layer's home` |
| 8 | Escape and the catcher | Escape sends the top layer's close once; a press off the panel closes it and the button under it gets nothing; a press on the panel's own button is the button's; with `pass: true` the press reaches the button under and nothing closes; with nothing open Escape sends nothing |
| 9 | Caret blink | lit at the move (`since == now`); away at +530 ms + 1 with `again`; lit again at +1060 ms + 1; `due` is the remainder (`CARET_BLINK - 1`); lit throughout with `still: true`; never away on a control |
| 10 | Pointer shape | `Text` over a field that is not focused; told once (next frame `cursor` none); `Default` over a button; `Text` over `reads`; `Pointer` over `link`; `ResizeEW` over `quiet(.Some(true))`; `Default` when `key: false` |
| 11 | Press clears the selection | kept on a button; cleared in a field (`cleared`, `again`); cleared on nothing; not without a press; not while dragging |
| 12 | Scroll views and reveal | a 20-row list in a 60-point view: `view 60, most 340, y 0` with no call of its own; `reveal(rows, row 10)` shows the row whole within 10 frames; a view listed in `own` is not kept |
| 13 | Marks | found on the marked node only (not its child, not another, not none); no `MARK_TRAVERSAL` mark is left behind |
| 14 | `place_at` | below-start `(100,66)`, below-end `x 60`, below-centre `x 80`; asked above with no room: below; low in the window: above (`y 144`) whichever was asked; fits neither way: the roomier side, clamped (`y 92`); past the right edge `x 272`; a tooltip at the left edge `(8,74)`; `After` `x 186`, `Before` `x 34` |
| 15 | `window` | 0 rows: empty; top: `0..11`; scrolled 3000: `92..111`, `before 2760`; the end: `9989..10000`, `after 0`; no view height yet: one row; fewer rows than the view: all; `row_h 0`: none |
| 16 | Tooltip's words | `tip_text` of the tipped button is its words, of its neighbour empty; its mark is `TIP \| ANCHOR`; after a frame `Root.rect` is its box and the neighbour's none |
| 17 | No layers, no home, a quiet id (D's test 23) | Tab to a control: ringed, `Control`; the same node named in `FrameIn.quiet`: moved told, no ring, `Quiet`, nothing asked; with a home: a press on it keeps the keyboard, a press on a plain control asks home |

```blood
namespace prim

// The cases of focus_tests, layer_tests and the rest again through the one call (`Root.frame`),
// and what only the root does: the kind of what is focused found by itself, a press that clears
// the selection, the caret's blink, the pointer's shape, a row asked into sight.

@derive(Eq)
priv enum Rm { Text { s: str }, Tap, Close, Sel { p: Press } }

priv struct Rf { show: bool = true, v: str = "", taps: u64 = 0, closes: u64 = 0, open: bool = false, modal: bool = false, pass: bool = false, quiet: bool = false, root: Root = Root {} }

priv fn rf_layers(s: Rf) -> Vec<Layer<Rm>> {
    let out: Vec<Layer<Rm>> = []
    if s.open { out.push(Layer { scope: Scope { root: ui.key("root").child("list"), home: ui.key("root").child("list").child("find"), modal: s.modal }, close: Rm.Close, pass: s.pass }) }
    out
}

priv fn rf_draw(s: Rf, mut v: ui.View<Rm>) {
    v.stack("root", ui.Box { w: .Fill, h: .Fill }) { mut v =>
        root(mut v, s.root, rf_layers(s))
        v.col("page", ui.Box { gap: 8.0 }) { mut v =>
            if s.show { v.field("name", "Name", s.v, ui.FieldSpec {}, { move t => Rm.Text { s: t } }) }
            v.button("ok", "OK", Rm.Tap)
            v.button("go", "Go", Rm.Tap)
            if s.quiet { quiet(mut v, .Some(true)) }
            v.row("words", ui.Box { w: .Fixed { pt: 120.0 }, h: .Fixed { pt: 20.0 } }) { mut v => v.text("t", "Some words", ui.StyleId.none()) }
            v.on_click(Rm.Tap)
            reads(mut v)
            v.row("link", ui.Box { w: .Fixed { pt: 120.0 }, h: .Fixed { pt: 20.0 } }) { mut v => v.text("t", "A link", ui.StyleId.none()) }
            v.on_click(Rm.Tap)
            link(mut v)
            v.scroll("rows", ui.Box { w: .Fixed { pt: 120.0 }, h: .Fixed { pt: 60.0 } }) { mut v =>
                for i in 0..20u64 { v.row_ix(i, ui.Box { w: .Fill, h: .Fixed { pt: 20.0 } }) { mut v => v.text("t", "Row", ui.StyleId.none()) } }
            }
        }
        if s.open {
            v.col("list", ui.Box { w: .Fixed { pt: 140.0 }, gap: 4.0, style: v.style(ui.Style { overlay: true }) }) { mut v =>
                v.field("find", "Find", s.v, ui.FieldSpec {}, { move t => Rm.Text { s: t } })
                v.button("pick", "Pick", Rm.Tap)
            }
        }
    }
}

priv fn rf_heard(mut s: Rf, move msg: Rm, move cmds: ui.Cmds<Rm>) -> ui.Cmds<Rm> {
    match msg {
        Rm.Text { s: t } => s.v = t,
        Rm.Tap => s.taps += 1,
        Rm.Close => {
            s.closes += 1
            s.open = false
        }
        Rm.Sel { p } => s.root.press(p),
    }
    move cmds
}

priv fn rf_click(mut w: ui.Scene<Rm>, mut s: Rf, id: ui.Id) {
    let r = w.rect_of(id) ?? ui.Rect.zero()
    w.input_with(mut s, .Move { x: r.x + 4.0, y: r.y + 4.0 }, rf_draw, rf_heard)
    w.input_with(mut s, .Down { x: r.x + 4.0, y: r.y + 4.0 }, rf_draw, rf_heard)
    w.input_with(mut s, .Up { x: r.x + 4.0, y: r.y + 4.0 }, rf_draw, rf_heard)
}

priv fn rf_open() -> (ui.Scene<Rm>, ui.Window, Rf) {
    let sh = ui.Window.headless(.Dark)
    let s = Rf {}
    let w = ui.Scene.open<Rm>(64u64, 320.0, 400.0)
    w.prefer(.Instant)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
    (w, sh, s)
}

priv fn rf_redraw(mut w: ui.Scene<Rm>, mut sh: ui.Window, s: Rf) {
    w.invalidate()
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
}

/// One frame of the root at wall time `now`, the window in front, as the window loop calls it.
priv fn rf_frame(mut w: ui.Scene<Rm>, mut s: Rf, now: i64, home: ui.Id) -> FrameOut {
    let layers = rf_layers(s)
    s.root.frame(mut w, FrameIn { now }, layers, home)
}

/// Gives the keyboard where the turn asks, as `Root.took` has `ui` do, and draws the frame after.
priv fn rf_give(mut w: ui.Scene<Rm>, mut sh: ui.Window, mut s: Rf, o: FrameOut) {
    if !o.turn.ask.is_none() { w.input_with(mut s, .Focus { id: o.turn.ask }, rf_draw, rf_heard) }
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
}

priv fn rf_over(w: ui.Scene<Rm>, id: ui.Id) -> (f32, f32) {
    let r = w.rect_of(id) ?? ui.Rect.zero()
    (r.x + 4.0, r.y + 4.0)
}

priv fn rf_chosen() -> Selection {
    let p = rf_page()
    Selection { group: p, owner: p.child("words"), leaves: [p.child("words")], anchor: Spot { x: 1.0 }, focus: Spot { x: 9.0 } }
}

/// A click on `id`, then the frame that hears of the press.
priv fn rf_pressed(mut w: ui.Scene<Rm>, mut s: Rf, id: ui.Id) -> FrameOut {
    rf_click(mut w, mut s, id)
    let layers = rf_layers(s)
    s.root.frame(mut w, FrameIn { now: 0, press: .Some((1, false)) }, layers, rf_none())
}

priv fn rf_tipped(_s: Rf, mut v: ui.View<Rm>) {
    v.col("page", ui.Box {}) { mut v =>
        v.button("a", "A", Rm.Tap)
        tips(mut v, "Does A")
        v.button("b", "B", Rm.Tap)
    }
}

priv fn rf_page() -> ui.Id { ui.key("root").child("page") }
priv fn rf_none() -> ui.Id { ui.Id.none() }

test "root: blur is told whatever takes focus away, and a control that leaves the window with it" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    rf_click(mut w, mut s, p.child("name"))
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.moved == .Some(Moved { from: ui.Id.none(), to: p.child("name"), gone: false, came: Came.Pointer })
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.moved is .None
    rf_click(mut w, mut s, p.child("ok"))
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.moved == .Some(Moved { from: p.child("name"), to: p.child("ok"), gone: false, came: Came.Pointer })
    w.input_with(mut s, .Key { key: .Tab }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.moved == .Some(Moved { from: p.child("ok"), to: p.child("go"), gone: false, came: Came.Keys })
    w.input_with(mut s, .Focus { id: p.child("name") }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 0, rf_none())
    s.show = false
    rf_redraw(mut w, mut sh, s)
    let gone = rf_frame(mut w, mut s, 0, rf_none())
    assert gone.turn.moved == .Some(Moved { from: p.child("name"), to: ui.Id.none(), gone: true, came: Came.Keys }) && gone.again && gone.told() is .Some(_)
}

test "root: the ring goes round a control the keyboard brought focus to, never after a press, never round text, never behind" {
    let (w, _sh, s) = rf_open()
    let p = rf_page()
    rf_click(mut w, mut s, p.child("ok"))
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.ring.is_none()
    w.input_with(mut s, .Key { key: .Char { ch: 'a' } }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.ring.is_none()
    w.input_with(mut s, .Key { key: .Tab }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.ring == p.child("go") && s.root.ring == p.child("go")
    // The window behind: no ring, focus where it was, and the frame says the window left.
    let layers = rf_layers(s)
    let behind = s.root.frame(mut w, FrameIn { now: 0, key: false }, layers, rf_none())
    assert behind.turn.ring.is_none() && behind.turn.moved is .None && behind.left && behind.again
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.ring == p.child("go")
    // A field reached by the keyboard shows its caret, not a ring: the root finds it is text.
    w.input_with(mut s, .Focus { id: p.child("name") }, rf_draw, rf_heard)
    let t2 = rf_frame(mut w, mut s, 0, rf_none())
    assert t2.turn.moved is .Some(_) && t2.turn.ring.is_none() && s.root.kind == Kind.Text
}

test "root: a focus asked for is asked again until it lands, and one that never comes is let go as a blur" {
    let (w, _sh, s) = rf_open()
    let p = rf_page()
    s.root.give(p.child("go"))
    assert rf_frame(mut w, mut s, 0, rf_none()).turn.ask == p.child("go")
    w.input_with(mut s, .Focus { id: p.child("go") }, rf_draw, rf_heard)
    let t = rf_frame(mut w, mut s, 0, rf_none())
    assert t.turn.moved == .Some(Moved { from: ui.Id.none(), to: p.child("go"), gone: false, came: Came.Asked }) && t.turn.ask.is_none() && t.turn.ring == p.child("go")
    let gone = p.child("never")
    s.root.give(gone)
    let asks: u64 = 0
    let last = rf_frame(mut w, mut s, 0, rf_none())
    while last.turn.ask == gone {
        asks += 1
        last = rf_frame(mut w, mut s, 0, rf_none())
    }
    assert asks == FOCUS_TRIES && last.turn.moved == .Some(Moved { from: gone, to: p.child("go"), gone: true, came: Came.Asked })
    assert rf_frame(mut w, mut s, 0, rf_none()).turn == Turn { ring: p.child("go") }
}

test "root: a press on a control acts and gives the keyboard back home; text and quiet surfaces keep it" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    let home = p.child("name")
    w.input_with(mut s, .Focus { id: home }, rf_draw, rf_heard)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_draw)
    let _ = rf_frame(mut w, mut s, 0, home)
    rf_click(mut w, mut s, p.child("ok"))
    let t = rf_frame(mut w, mut s, 0, home)
    assert s.taps == 1 && t.turn.ask == home && t.turn.ring.is_none()
    rf_give(mut w, mut sh, mut s, t)
    let back = rf_frame(mut w, mut s, 0, home)
    assert w.focused() == home && back.turn.moved is .Some(m) && m.came == Came.Pointer && back.turn.ring.is_none() && back.turn.ask.is_none()
    // A press on text keeps the keyboard there.
    rf_click(mut w, mut s, home)
    assert rf_frame(mut w, mut s, 0, home).turn.ask.is_none()
    // A surface a primitive marked quiet keeps it too, with nothing passed in.
    s.quiet = true
    rf_redraw(mut w, mut sh, s)
    rf_click(mut w, mut s, p.child("go"))
    assert rf_frame(mut w, mut s, 0, home).turn.ask.is_none() && w.focused() == p.child("go") && s.root.kind == Kind.Quiet
    // So does the text a press selected in (`Root.press`), until focus leaves it.
    s.quiet = false
    rf_redraw(mut w, mut sh, s)
    w.input_with(mut s, .Focus { id: home }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 0, home)
    s.root.press(Press { push: .Down, x: 0.0, y: 0.0, group: p, owner: p.child("words") })
    rf_click(mut w, mut s, p.child("words"))
    assert rf_frame(mut w, mut s, 0, home).turn.ask.is_none() && s.root.kind == Kind.Quiet
    w.input_with(mut s, .Focus { id: home }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 0, home)
    assert s.root.pressed.is_none()
    // The keyboard reaching a control keeps it there, ringed.
    w.input_with(mut s, .Key { key: .Tab }, rf_draw, rf_heard)
    let keyed = rf_frame(mut w, mut s, 0, home)
    assert keyed.turn.ask.is_none() && keyed.turn.ring == p.child("ok")
}

test "root: a focus asked for wins over the home, whichever comes first" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    let home = p.child("name")
    s.root.give(p.child("go"))
    rf_click(mut w, mut s, p.child("ok"))
    assert rf_frame(mut w, mut s, 0, home).turn.ask == p.child("go")
    let (w2, sh2, s2) = rf_open()
    w2.input_with(mut s2, .Focus { id: home }, rf_draw, rf_heard)
    let _ = w2.step_with(s2, mut sh2, ui.OutlineText {}, rf_draw)
    let _ = rf_frame(mut w2, mut s2, 0, home)
    rf_click(mut w2, mut s2, p.child("ok"))
    assert rf_frame(mut w2, mut s2, 0, home).turn.ask == home
    s2.root.give(p.child("go"))
    let t = rf_frame(mut w2, mut s2, 0, home)
    assert t.turn.ask == p.child("go")
    rf_give(mut w2, mut sh2, mut s2, t)
    let landed = rf_frame(mut w2, mut s2, 0, home)
    assert w2.focused() == p.child("go") && landed.turn.ask.is_none() && landed.turn.ring == p.child("go")
    let _ = sh
}

test "root: a layer takes the keyboard as it opens and gives it back to what opened it, when the keyboard did" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    let home = p.child("name")
    let find = ui.key("root").child("list").child("find")
    w.input_with(mut s, .Focus { id: home }, rf_draw, rf_heard)
    w.input_with(mut s, .Key { key: .Tab }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 0, home)
    assert w.focused() == p.child("ok")
    s.open = true
    rf_redraw(mut w, mut sh, s)
    let t = rf_frame(mut w, mut s, 0, home)
    assert t.turn.ask == find
    rf_give(mut w, mut sh, mut s, t)
    let _ = rf_frame(mut w, mut s, 0, home)
    s.open = false
    rf_redraw(mut w, mut sh, s)
    let shut = rf_frame(mut w, mut s, 0, home)
    assert shut.turn.ask == p.child("ok")
    rf_give(mut w, mut sh, mut s, shut)
    assert rf_frame(mut w, mut s, 0, home).turn.ring == p.child("ok")
    // Opened by a press: closed, the keyboard goes home.
    rf_click(mut w, mut s, p.child("ok"))
    let o = rf_frame(mut w, mut s, 0, home)
    rf_give(mut w, mut sh, mut s, o)
    s.open = true
    rf_redraw(mut w, mut sh, s)
    let pressed = rf_frame(mut w, mut s, 0, home)
    assert pressed.turn.ask == find
    rf_give(mut w, mut sh, mut s, pressed)
    let _ = rf_frame(mut w, mut s, 0, home)
    rf_click(mut w, mut s, ui.key("root").child("list").child("pick"))
    assert rf_frame(mut w, mut s, 0, home).turn.ask == find
    w.input_with(mut s, .Focus { id: find }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 0, home)
    s.open = false
    rf_redraw(mut w, mut sh, s)
    assert rf_frame(mut w, mut s, 0, home).turn.ask == home
}

test "root: a modal layer keeps the keyboard inside it" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    let home = p.child("name")
    let find = ui.key("root").child("list").child("find")
    s.open = true
    s.modal = true
    rf_redraw(mut w, mut sh, s)
    let o = rf_frame(mut w, mut s, 0, home)
    rf_give(mut w, mut sh, mut s, o)
    assert w.focused() == find
    let _ = rf_frame(mut w, mut s, 0, home)
    w.input_with(mut s, .Focus { id: p.child("ok") }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, home).turn.ask == find
}

test "root: Escape closes the top layer, and a press off its panel closes it and reaches nothing under it" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    s.open = true
    rf_redraw(mut w, mut sh, s)
    w.input_with(mut s, .Key { key: .Escape }, rf_draw, rf_heard)
    assert s.closes == 1 && !s.open
    s.open = true
    rf_redraw(mut w, mut sh, s)
    // "go" lies under no panel: the press is the catcher's, not the button's.
    let before = s.taps
    rf_click(mut w, mut s, p.child("go"))
    assert s.closes == 2 && s.taps == before && !s.open
    // A press inside the panel is the panel's own.
    s.open = true
    rf_redraw(mut w, mut sh, s)
    rf_click(mut w, mut s, ui.key("root").child("list").child("pick"))
    assert s.closes == 2 && s.taps == before + 1
    // A layer that lets presses through (a list that goes with typing) has no catcher.
    s.pass = true
    rf_redraw(mut w, mut sh, s)
    rf_click(mut w, mut s, p.child("go"))
    assert s.closes == 2 && s.taps == before + 2
    // Nothing open: Escape is not bound, a press is the control's.
    s.open = false
    rf_redraw(mut w, mut sh, s)
    w.input_with(mut s, .Key { key: .Escape }, rf_draw, rf_heard)
    assert s.closes == 2
}

test "root: the caret is lit from each move, away between blinks and while there is a selection, held lit when still" {
    let (w, _sh, s) = rf_open()
    let p = rf_page()
    w.input_with(mut s, .Focus { id: p.child("name") }, rf_draw, rf_heard)
    let first = rf_frame(mut w, mut s, 1000, rf_none())
    assert !s.root.caret.off && s.root.caret.since == 1000 && s.root.caret_on()
    let _ = first
    // Half a second on it is away, and the frame says to draw again; a second on it is back.
    let away = rf_frame(mut w, mut s, 1000 + CARET_BLINK + 1, rf_none())
    assert s.root.caret.off && away.again
    let back = rf_frame(mut w, mut s, 1000 + CARET_BLINK * 2 + 1, rf_none())
    assert !s.root.caret.off && back.again
    assert s.root.caret.due(1000 + CARET_BLINK * 2 + 1) == CARET_BLINK - 1
    // Reduce Motion holds it lit.
    let layers = rf_layers(s)
    let _ = s.root.frame(mut w, FrameIn { now: 1000 + CARET_BLINK + 1, still: true }, layers, rf_none())
    assert !s.root.caret.off
    // A control has no caret to hide.
    w.input_with(mut s, .Focus { id: p.child("ok") }, rf_draw, rf_heard)
    let _ = rf_frame(mut w, mut s, 5000, rf_none())
    let _ = rf_frame(mut w, mut s, 5000 + CARET_BLINK + 1, rf_none())
    assert !s.root.caret.off
}

test "root: the pointer is the I-beam over a field and text one reads, the hand over a link, a resize shape over a divider, the arrow elsewhere" {
    let (w, sh, s) = rf_open()
    let p = rf_page()
    let (x, y) = rf_over(w, p.child("name"))
    w.input_with(mut s, .Move { x, y }, rf_draw, rf_heard)
    let a = rf_frame(mut w, mut s, 0, rf_none())
    assert a.cursor == .Some(ui.PointerCursor.Text) && s.root.cursor == ui.PointerCursor.Text
    // Told once, when it changes.
    assert rf_frame(mut w, mut s, 0, rf_none()).cursor is .None
    let (x2, y2) = rf_over(w, p.child("ok"))
    w.input_with(mut s, .Move { x: x2, y: y2 }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).cursor == .Some(ui.PointerCursor.Default)
    let (x3, y3) = rf_over(w, p.child("words"))
    w.input_with(mut s, .Move { x: x3, y: y3 }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).cursor == .Some(ui.PointerCursor.Text)
    let (x4, y4) = rf_over(w, p.child("link"))
    w.input_with(mut s, .Move { x: x4, y: y4 }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).cursor == .Some(ui.PointerCursor.Pointer)
    s.quiet = true
    rf_redraw(mut w, mut sh, s)
    let (x5, y5) = rf_over(w, p.child("go"))
    w.input_with(mut s, .Move { x: x5, y: y5 }, rf_draw, rf_heard)
    assert rf_frame(mut w, mut s, 0, rf_none()).cursor == .Some(ui.PointerCursor.ResizeEW)
    // Behind another app the pointer is the arrow.
    let layers = rf_layers(s)
    assert s.root.frame(mut w, FrameIn { now: 0, key: false }, layers, rf_none()).cursor == .Some(ui.PointerCursor.Default)
}

test "root: a press that selected nothing clears the selection on nothing or in a field, and keeps it on a control" {
    let (w, _sh, s) = rf_open()
    let p = rf_page()
    s.root.sel = rf_chosen()
    let on_button = rf_pressed(mut w, mut s, p.child("ok"))
    assert !on_button.cleared && !s.root.sel.empty()
    let in_field = rf_pressed(mut w, mut s, p.child("name"))
    assert in_field.cleared && in_field.again && s.root.sel.empty()
    s.root.sel = rf_chosen()
    w.input_with(mut s, .Move { x: 300.0, y: 390.0 }, rf_draw, rf_heard)
    let layers = rf_layers(s)
    assert s.root.frame(mut w, FrameIn { now: 0, press: .Some((1, false)) }, layers, rf_none()).cleared
    // No press, no clearing; and a selection being dragged is the press's own.
    s.root.sel = rf_chosen()
    assert !rf_frame(mut w, mut s, 0, rf_none()).cleared
    s.root.sel.dragging = true
    let layers2 = rf_layers(s)
    assert !s.root.frame(mut w, FrameIn { now: 0, press: .Some((1, false)) }, layers2, rf_none()).cleared
}

test "root: every scroll view is read back with no call of its own, and a row asked for is brought into sight" {
    let (w, sh, s) = rf_open()
    let rows = rf_page().child("rows")
    let _ = rf_frame(mut w, mut s, 0, rf_none())
    let at = s.root.scrolls.of(rows)
    assert at.view == 60.0 && at.most == 340.0 && at.y == 0.0
    s.root.reveal(rows, rows.index(10))
    let frames: u64 = 0
    while s.root.show is .Some(_) && frames < 10 {
        let _ = rf_frame(mut w, mut s, 0, rf_none())
        rf_redraw(mut w, mut sh, s)
        frames += 1
    }
    let _ = rf_frame(mut w, mut s, 0, rf_none())
    let (view, row) = (w.rect_of(rows) ?? ui.Rect.zero(), w.rect_of(rows.index(10)) ?? ui.Rect.zero())
    assert frames < 10 && row.y >= view.y && row.y + row.h <= view.y + view.h
    // A view the app keeps itself is left alone.
    let fresh = Root {}
    let _ = fresh.frame(mut w, FrameIn { now: 0, own: [rows] }, rf_layers(s), rf_none())
    assert fresh.scrolls.ids.is_empty()
}

test "root: a mark is found on the node it was left on, on no other, and says nothing to a screen reader" {
    let (w, _sh, _s) = rf_open()
    let p = rf_page()
    assert marked(w, p.child("words")).0 == READS && marked(w, p.child("link")).0 == LINK
    assert marked(w, p.child("ok")).0 == 0u32 && marked(w, p.child("words").child("t")).0 == 0u32 && marked(w, ui.Id.none()).0 == 0u32
    for mk in w.slab.v.decl.marks { assert mk.extra != ui.engine.MARK_TRAVERSAL }
}

test "root: a panel goes on the side asked, flips where it does not fit and the other side has more room, and stays inside the window" {
    let vp = ui.Rect.new(0.0, 0.0, 400.0, 300.0)
    let a = ui.Rect.new(100.0, 40.0, 80.0, 20.0)
    assert place_at(a, 120.0, 100.0, vp, .Below, .Start, 6.0) == ui.Rect.new(100.0, 66.0, 120.0, 100.0)
    assert place_at(a, 120.0, 100.0, vp, .Below, .End, 6.0) == ui.Rect.new(60.0, 66.0, 120.0, 100.0)
    assert place_at(a, 120.0, 100.0, vp, .Below, .Center, 6.0) == ui.Rect.new(80.0, 66.0, 120.0, 100.0)
    // No room over it: asked above, it goes below.
    assert place_at(a, 120.0, 100.0, vp, .Above, .Start, 6.0).y == 66.0
    // Low in the window: asked below, it goes above.
    let low = ui.Rect.new(100.0, 250.0, 80.0, 20.0)
    assert place_at(low, 120.0, 100.0, vp, .Below, .Start, 6.0).y == 144.0
    assert place_at(low, 120.0, 100.0, vp, .Above, .Start, 6.0).y == 144.0
    // Fits neither way: the side with more room, kept inside the window.
    let mid = ui.Rect.new(100.0, 120.0, 80.0, 20.0)
    assert place_at(mid, 120.0, 200.0, vp, .Below, .Start, 6.0).y == 92.0
    // Past the right edge it is moved in; a tooltip by a left edge too.
    assert place_at(ui.Rect.new(360.0, 40.0, 30.0, 20.0), 120.0, 50.0, vp, .Below, .Start, 6.0).x == 272.0
    assert place_at(ui.Rect.new(0.0, 100.0, 20.0, 20.0), 100.0, 22.0, vp, .Above, .Center, 4.0) == ui.Rect.new(8.0, 74.0, 100.0, 22.0)
    // Beside it.
    assert place_at(a, 60.0, 40.0, vp, .After, .Start, 6.0) == ui.Rect.new(186.0, 40.0, 60.0, 40.0)
    assert place_at(a, 60.0, 40.0, vp, .Before, .Start, 6.0) == ui.Rect.new(34.0, 40.0, 60.0, 40.0)
}

test "root: a window of equal rows is those in view and a few past each edge" {
    assert window(0, 30.0, 0.0, 90.0, 8) == Window { first: 0, end: 0, before: 0.0, after: 0.0 }
    assert window(10000, 30.0, 0.0, 90.0, 8) == Window { first: 0, end: 11, before: 0.0, after: 299670.0 }
    assert window(10000, 30.0, 3000.0, 90.0, 8) == Window { first: 92, end: 111, before: 2760.0, after: 296670.0 }
    assert window(10000, 30.0, 299910.0, 90.0, 8) == Window { first: 9989, end: 10000, before: 299670.0, after: 0.0 }
    // A view not laid out yet (no height) still builds a row; fewer rows than the view holds all.
    assert window(100, 30.0, 0.0, 0.0, 0) == Window { first: 0, end: 1, before: 0.0, after: 2970.0 }
    assert window(3, 30.0, 0.0, 900.0, 8) == Window { first: 0, end: 3, before: 0.0, after: 0.0 }
    assert window(5, 0.0, 0.0, 90.0, 8).end == 0
}

test "root: a tooltip's words are kept on its control and no screen reader hears them" {
    let sh = ui.Window.headless(.Dark)
    let s = Rf {}
    let w = ui.Scene.open<Rm>(64u64, 320.0, 200.0)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_tipped)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, rf_tipped)
    let page = ui.key("page")
    assert tip_text(w, page.child("a")) == "Does A" && tip_text(w, page.child("b")) == "" && marked(w, page.child("a")).0 == TIP | ANCHOR
    let _ = s.root.frame(mut w, FrameIn { now: 1 }, [], ui.Id.none())
    assert s.root.rect(page.child("a")) == w.rect_of(page.child("a")) && s.root.rect(page.child("b")) is .None
}

test "root: with no layers and no home, a surface named quiet is never ringed and keeps the keyboard a press gave it" {
    let (w, _sh, s) = rf_open()
    let p = rf_page()
    let none: Vec<Layer<Rm>> = []
    // Reached by the keyboard: a control is ringed, the same node named quiet is not.
    w.input_with(mut s, .Focus { id: p.child("go") }, rf_draw, rf_heard)
    let plain = s.root.frame(mut w, FrameIn { now: 0, still: true }, none, ui.Id.none())
    assert plain.turn.moved is .Some(_) && plain.turn.ring == p.child("go") && s.root.kind == Kind.Control
    let fresh = Root {}
    let named = fresh.frame(mut w, FrameIn { now: 0, still: true, quiet: [p.child("go")] }, none, ui.Id.none())
    assert named.turn.moved is .Some(_) && named.turn.ring.is_none() && fresh.kind == Kind.Quiet && named.turn.ask.is_none()
    // Pressed, with a home: a control gives the keyboard back, the quiet one keeps it.
    let home = p.child("name")
    let held = Root {}
    w.input_with(mut s, .Focus { id: home }, rf_draw, rf_heard)
    let _ = held.frame(mut w, FrameIn { now: 0, still: true, quiet: [p.child("go")] }, none, home)
    rf_click(mut w, mut s, p.child("go"))
    let kept = held.frame(mut w, FrameIn { now: 0, still: true, quiet: [p.child("go")] }, none, home)
    assert kept.turn.ask.is_none() && kept.turn.ring.is_none() && w.focused() == p.child("go")
    rf_click(mut w, mut s, p.child("ok"))
    assert held.frame(mut w, FrameIn { now: 0, still: true, quiet: [p.child("go")] }, none, home).turn.ask == home
}
```

### 4.2 kit/base_tests.blood (7 tests, all passing; the file follows)

| # | Test | Expected |
|---|---|---|
| 18 | Checkbox and switch | a press checks and flips; Space on the focused checkbox unchecks; with no message a press does nothing and it is not among `prim.tab_stops` |
| 19 | Radio group | Down on radio 0 picks 1 and, two frames on, focus and ring are on radio 1; End picks 2; Down from the last wraps to 0; a press picks |
| 20 | Menu | Enter on the focused select opens it with entry 1 lit (0 is a section label); the root asks the menu's home and it lands, unringed; the panel is at the select's left, `POP_GAP` under it, 180 wide; Down 1→2, Down skips the disabled 3 and the rule to 5, Down wraps to 1; `d` goes to Delete, `p` (Print, disabled) moves nothing; Home then Enter takes 1 and closes; the keyboard goes back to the select; Escape closes and takes nothing; a press outside closes and the switch under it does not flip; a press on the disabled row takes nothing and leaves it open; a press on row 2 takes it |
| 21 | Confirmation | Enter on the asking button opens it; the root asks its `no` button; Escape answers no once and the keyboard returns to the asking button; reopened by Enter in the very frame that focus landed, its home is still asked (section 1.4) and Enter answers no again; a press on the page behind does nothing; focus sent to the page comes back to `no`; a press on yes answers yes |
| 22 | Tooltip | nothing at 100 ms and 400 ms after the pointer came (`due > 0`); shown at 700 ms with its words; its box is `H_ICON_SM` tall, `SPACE_2` over the control, and the control has not moved; gone when the pointer leaves |
| 23 | Toasts | two pushed: both drawn, `due > 0`; Dismiss removes one; the other is gone between 5.0 s and 5.6 s; the stack then draws nothing |
| 24 | Virtual list | 10,000 rows in a 90-point view: rows 0 and 10 built, 12 not; the scroll range is `10000 * ROW_H - 90`; scrolled 3000 points: row 100 built at the view's top, rows 0 and 120 not; a press on row 101 sends 101 |

```blood
namespace final

// The base set held to the root's model: each component drawn on one page with a `prim.Root`,
// pressed and keyed as a person would.

@derive(Eq)
priv enum Bm { Check, Flip, Pick { i: u64 }, Open, Close, Step { s: ui.kit.MenuState }, Take { i: u64 }, Ask, Yes, No, Drop { id: u64 }, Text { s: str }, Row { i: u64 } }

priv struct Bs {
    root: prim.Root = prim.Root {},
    check: ui.kit.CheckState = ui.kit.CheckState.Unchecked,
    on: bool = false,
    radio: u64 = 0,
    menu: ui.kit.MenuState = ui.kit.MenuState {},
    taken: Vec<u64> = [],
    asking: bool = false,
    yes: u64 = 0,
    no: u64 = 0,
    rows: Vec<u64> = [],
    off: bool = false,
    low: bool = false,
}

priv fn b_entries() -> Vec<ui.kit.MenuEntry> {
    [ui.kit.MenuEntry.SectionHeader { label: "File" }, ui.kit.MenuEntry.Action { id: "new", label: "New", shortcut: "⌘N" }, ui.kit.MenuEntry.Action { id: "open", label: "Open" }, ui.kit.MenuEntry.Action { id: "off", label: "Print", disabled: true }, ui.kit.MenuEntry.Separator, ui.kit.MenuEntry.Action { id: "del", label: "Delete", destructive: true }]
}

priv fn b_root() -> ui.Id { ui.key("root") }

priv fn b_layers(s: Bs) -> Vec<prim.Layer<Bm>> {
    let out: Vec<prim.Layer<Bm>> = []
    if s.menu.open { out.push(prim.Layer { scope: prim.Scope { root: panel_id(b_root(), "menu"), home: menu_home(b_root(), "menu") }, close: Bm.Close }) }
    if s.asking { out.push(prim.Layer { scope: prim.Scope { root: dialog_id(b_root(), "sure"), home: confirm_home(b_root(), "sure"), modal: true }, close: Bm.No }) }
    out
}

priv fn b_draw(s: Bs, mut v: ui.View<Bm>) {
    let t = Theme.dark().rooted(s.root)
    let vp = ui.Rect.new(0.0, 0.0, v.width(), v.height())
    v.stack("root", ui.Box { w: .Fill, h: .Fill }) { mut v =>
        prim.root(mut v, s.root, b_layers(s))
        v.col("page", ui.Box { w: .Fill, h: .Fill, gap: SPACE_3, pad: ui.Insets.all(SPACE_4), justify: if s.low { .End } else { .Start } }) { mut v =>
            checkbox(mut v, "check", "Remember me", s.check, if s.off { .None } else { .Some(Bm.Check) }, t)
            switch(mut v, "switch", "Notifications", s.on, .Some(Bm.Flip), t)
            radio_group(mut v, "radio", "Size", ["Small", "Medium", "Large"], s.radio, true, t, { i => Bm.Pick { i } })
            select(mut v, "select", "File", "", "Choose…", s.menu.open, 160.0, .Some(Bm.Open), t)
            button(mut v, "ask", "", "Delete…", .Outline, .Default, .Some(Bm.Ask), t)
            tooltip(mut v, "Deletes it for good")
            labelled(mut v, "name", "Name", "As on your card", if s.off { "A name is needed" } else { "" }, t) { mut v =>
                text_field(mut v, "f", "", "Name", "", .Outline, false, s.off, .None, t, { move x => Bm.Text { s: x } }) { mut _v => }
            }
            progress(mut v, "prog", "Upload", 0.4, 200.0, t)
            progress(mut v, "wait", "Upload", -1.0, 200.0, t)
            badge(mut v, "badge", "New", .Strong, t)
            rule(mut v, "rule", 0.0, t)
            virtual_list(mut v, "many", ui.Box { w: .Fixed { pt: 200.0 }, h: .Fixed { pt: 90.0 } }, s.root, 10000, ROW_H, 200.0, t) { mut v, i => list_row(mut v, i, Row { name: "Row $i" }, .Some(Bm.Row { i }), 200.0, t) }
        }
        if s.menu.open {
            if s.root.rect(b_root().child("page").child("select")) is .Some(anchor) {
                menu(mut v, "menu", anchor, vp, b_entries(), s.menu, 180.0, t.body, t, { m => Bm.Step { s: m } }, { i => Bm.Take { i } })
            }
        }
        if s.asking { confirm(mut v, "sure", Confirm { title: "Delete the file?", text: "It cannot be brought back.", yes: "Delete", destructive: true }, Bm.Yes, Bm.No, t) }
        toasts(mut v, "toasts", s.root.toasts, t, { id => Bm.Drop { id } })
        tip_layer(mut v, s.root, vp, t)
        if s.root.ring_at is .Some(at) { focus_ring(mut v, at, t) }
    }
}

priv fn b_heard(mut s: Bs, move msg: Bm, move cmds: ui.Cmds<Bm>) -> ui.Cmds<Bm> {
    match msg {
        Bm.Check => s.check = if s.check is .Checked { ui.kit.CheckState.Unchecked } else { ui.kit.CheckState.Checked },
        Bm.Flip => s.on = !s.on,
        Bm.Pick { i } => {
            s.radio = i
            s.root.give(radio_id(b_root().child("page").child("radio"), i))
        }
        Bm.Open => s.menu = menu_opened(b_entries()),
        Bm.Close => s.menu = ui.kit.MenuState {},
        Bm.Step { s: m } => s.menu = m,
        Bm.Take { i } => {
            s.taken.push(i)
            s.menu = ui.kit.MenuState {}
        }
        Bm.Ask => s.asking = true,
        Bm.Yes => {
            s.yes += 1
            s.asking = false
        }
        Bm.No => {
            s.no += 1
            s.asking = false
        }
        Bm.Drop { id } => s.root.untoast(id),
        Bm.Text { s: _ } => (),
        Bm.Row { i } => s.rows.push(i),
    }
    move cmds
}

priv fn b_open() -> (ui.Scene<Bm>, ui.Window, Bs) {
    let sh = ui.Window.headless(.Dark)
    let s = Bs {}
    let w = ui.Scene.open<Bm>(64u64, 480.0, 640.0)
    w.prefer(.Instant)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    (w, sh, s)
}

/// Draws again, runs the root's frame at `now`, gives the focus it asks for, and draws once more:
/// one turn of a window's loop.
priv fn b_turn(mut w: ui.Scene<Bm>, mut sh: ui.Window, mut s: Bs, now: i64) -> prim.FrameOut {
    w.invalidate()
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    let layers = b_layers(s)
    let o = s.root.frame(mut w, prim.FrameIn { now }, layers, ui.Id.none())
    if !o.turn.ask.is_none() { w.input_with(mut s, .Focus { id: o.turn.ask }, b_draw, b_heard) }
    w.invalidate()
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
    o
}

priv fn b_click(mut w: ui.Scene<Bm>, mut s: Bs, id: ui.Id) {
    let r = w.rect_of(id) ?? ui.Rect.zero()
    w.input_with(mut s, .Move { x: r.x + 4.0, y: r.y + 4.0 }, b_draw, b_heard)
    w.input_with(mut s, .Down { x: r.x + 4.0, y: r.y + 4.0 }, b_draw, b_heard)
    w.input_with(mut s, .Up { x: r.x + 4.0, y: r.y + 4.0 }, b_draw, b_heard)
    w.invalidate()
    let sh = ui.Window.headless(.Dark)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
}

/// A key, then the frame drawn after it, whose bindings are those of the state it left.
priv fn b_key(mut w: ui.Scene<Bm>, mut s: Bs, k: ui.KeyIn) {
    w.input_with(mut s, .Key { key: k }, b_draw, b_heard)
    w.invalidate()
    let sh = ui.Window.headless(.Dark)
    let _ = w.step_with(s, mut sh, ui.OutlineText {}, b_draw)
}

priv fn b_page() -> ui.Id { b_root().child("page") }

test "base: a checkbox and a switch take a press and Space; a disabled one is no stop and takes nothing" {
    let (w, sh, s) = b_open()
    b_click(mut w, mut s, b_page().child("check"))
    assert s.check is .Checked
    b_click(mut w, mut s, b_page().child("switch"))
    assert s.on
    let _ = b_turn(mut w, mut sh, mut s, 0)
    w.input_with(mut s, .Focus { id: b_page().child("check") }, b_draw, b_heard)
    b_key(mut w, mut s, .Space)
    assert s.check is .Unchecked
    s.off = true
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_click(mut w, mut s, b_page().child("check"))
    assert s.check is .Unchecked
    for stop in prim.tab_stops(w, ui.Id.none()) { assert stop.0 != b_page().child("check") }
}

test "base: a radio group's arrows pick round with the keyboard going along" {
    let (w, sh, s) = b_open()
    let g = b_page().child("radio")
    w.input_with(mut s, .Focus { id: radio_id(g, 0) }, b_draw, b_heard)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_key(mut w, mut s, .Down)
    assert s.radio == 1
    let _ = b_turn(mut w, mut sh, mut s, 0)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert w.focused() == radio_id(g, 1) && s.root.ring == radio_id(g, 1)
    b_key(mut w, mut s, .End)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert s.radio == 2 && w.focused() == radio_id(g, 2)
    b_key(mut w, mut s, .Down)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert s.radio == 0
    b_click(mut w, mut s, radio_id(g, 1))
    assert s.radio == 1
}

test "base: a menu opens under its select with the keyboard, moves by arrows and letters, takes with Enter, and closes by Escape and a press outside" {
    let (w, sh, s) = b_open()
    let sel = b_page().child("select")
    let _ = b_turn(mut w, mut sh, mut s, 0)
    w.input_with(mut s, .Focus { id: sel }, b_draw, b_heard)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_key(mut w, mut s, .Enter)
    assert s.menu.open && s.menu.highlighted == .Some(1u32)
    let o = b_turn(mut w, mut sh, mut s, 0)
    assert o.turn.ask == menu_home(b_root(), "menu") && w.focused() == menu_home(b_root(), "menu")
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert s.root.ring.is_none()
    let (a, p) = (w.rect_of(sel) ?? ui.Rect.zero(), w.rect_of(panel_id(b_root(), "menu")) ?? ui.Rect.zero())
    assert p.x == a.x && p.y == a.y + a.h + POP_GAP && p.w == 180.0
    b_key(mut w, mut s, .Down)
    assert s.menu.highlighted == .Some(2u32)
    b_key(mut w, mut s, .Down)
    assert s.menu.highlighted == .Some(5u32)
    b_key(mut w, mut s, .Down)
    assert s.menu.highlighted == .Some(1u32)
    b_key(mut w, mut s, .Char { ch: 'd' })
    assert s.menu.highlighted == .Some(5u32)
    b_key(mut w, mut s, .Char { ch: 'p' })
    assert s.menu.highlighted == .Some(5u32)
    b_key(mut w, mut s, .Home)
    b_key(mut w, mut s, .Enter)
    assert s.taken == [1] && !s.menu.open
    let back = b_turn(mut w, mut sh, mut s, 0)
    assert back.turn.ask == sel && w.focused() == sel
    // Escape and a press outside close it and take nothing; the press reaches nothing under it.
    b_key(mut w, mut s, .Enter)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_key(mut w, mut s, .Escape)
    assert !s.menu.open && s.taken == [1]
    b_click(mut w, mut s, sel)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert s.menu.open
    b_click(mut w, mut s, b_page().child("switch"))
    assert !s.menu.open && !s.on
    // A press on a row takes it; a disabled row takes nothing.
    b_click(mut w, mut s, sel)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_click(mut w, mut s, menu_home(b_root(), "menu").index(3))
    assert s.menu.open && s.taken == [1]
    b_click(mut w, mut s, menu_home(b_root(), "menu").index(2))
    assert !s.menu.open && s.taken == [1, 2]
}

test "base: a confirmation is modal, opens on its safe button, and Escape answers no" {
    let (w, sh, s) = b_open()
    let ask = b_page().child("ask")
    let no = confirm_home(b_root(), "sure")
    w.input_with(mut s, .Focus { id: ask }, b_draw, b_heard)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_key(mut w, mut s, .Enter)
    assert s.asking
    let o = b_turn(mut w, mut sh, mut s, 0)
    assert o.turn.ask == no && w.focused() == no
    let _ = b_turn(mut w, mut sh, mut s, 0)
    // Escape is the dialog's own key (its scrim gates the window's): it answers no, and the
    // keyboard goes back to the button that asked.
    b_key(mut w, mut s, .Escape)
    assert !s.asking && s.no == 1 && s.yes == 0
    let back = b_turn(mut w, mut sh, mut s, 0)
    assert back.turn.ask == ask && w.focused() == ask
    // Enter on the safe button right after it opens answers no too.
    b_key(mut w, mut s, .Enter)
    // The dialog opens in the very frame the focus given back landed: its home is still asked.
    let again = b_turn(mut w, mut sh, mut s, 0)
    assert again.turn.ask == no && w.focused() == no
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_key(mut w, mut s, .Enter)
    assert !s.asking && s.no == 2
    // A press on the page behind reaches nothing; focus sent outside comes back.
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_click(mut w, mut s, ask)
    assert s.asking
    let _ = b_turn(mut w, mut sh, mut s, 0)
    b_click(mut w, mut s, b_page().child("switch"))
    assert !s.on && s.asking
    w.input_with(mut s, .Focus { id: b_page().child("check") }, b_draw, b_heard)
    let kept = b_turn(mut w, mut sh, mut s, 0)
    assert kept.turn.ask == no
    b_click(mut w, mut s, dialog_id(b_root(), "sure").child("actions").child("yes"))
    assert s.yes == 1 && !s.asking
}

test "base: a tooltip shows once the pointer has rested on its control, and goes with the pointer or a press" {
    let (w, sh, s) = b_open()
    let ask = b_page().child("ask")
    let ms: i64 = 1000000
    let _ = b_turn(mut w, mut sh, mut s, 1 * ms)
    let r = w.rect_of(ask) ?? ui.Rect.zero()
    w.input_with(mut s, .Move { x: r.x + 4.0, y: r.y + 4.0 }, b_draw, b_heard)
    let o = b_turn(mut w, mut sh, mut s, 100 * ms)
    assert s.root.tip_shown() is .None && o.due > 0
    let _ = b_turn(mut w, mut sh, mut s, 400 * ms)
    assert s.root.tip_shown() is .None
    let _ = b_turn(mut w, mut sh, mut s, 700 * ms)
    assert s.root.tip_shown() is .Some(tip) && tip.0 == "Deletes it for good"
    let _ = b_turn(mut w, mut sh, mut s, 710 * ms)
    let box = w.rect_of(b_root().child("tip").child("box")) ?? ui.Rect.zero()
    assert box.h == H_ICON_SM && box.y + box.h + SPACE_2 == r.y && w.rect_of(ask) == .Some(r)
    w.input_with(mut s, .Move { x: 470.0, y: 630.0 }, b_draw, b_heard)
    let _ = b_turn(mut w, mut sh, mut s, 720 * ms)
    assert s.root.tip_shown() is .None
}

test "base: a toast is drawn, can be dismissed, and goes by itself" {
    let (w, sh, s) = b_open()
    let ms: i64 = 1000000
    let _ = b_turn(mut w, mut sh, mut s, 1 * ms)
    let a = s.root.toast(.Success, "Saved", "")
    let b = s.root.toast(.Error, "Could not upload", "The server did not answer.")
    let o = b_turn(mut w, mut sh, mut s, 2 * ms)
    assert o.due > 0 && w.rect_of(b_root().child("toasts").index(a)) is .Some(_) && w.rect_of(b_root().child("toasts").index(b)) is .Some(_)
    b_click(mut w, mut s, b_root().child("toasts").index(b).child("dismiss"))
    let _ = b_turn(mut w, mut sh, mut s, 3 * ms)
    assert s.root.toasts.len() == 1
    let t: i64 = 3
    while t < 7000 && !s.root.toasts.is_empty() {
        t += 500
        let _ = b_turn(mut w, mut sh, mut s, t * ms)
    }
    assert s.root.toasts.is_empty() && t >= 5000 && t <= 5600
    assert w.rect_of(b_root().child("toasts")) is .None
}

test "base: a virtual list of ten thousand rows builds only those in view, wherever it is scrolled" {
    let (w, sh, s) = b_open()
    let list = b_page().child("many").child("list")
    let _ = b_turn(mut w, mut sh, mut s, 0)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    assert w.rect_of(list.index(0)) is .Some(_) && w.rect_of(list.index(10)) is .Some(_) && w.rect_of(list.index(12)) is .None
    let .Some(range) = w.scroll_range_for(list.bits) else { assert false; return }
    assert range.most == 10000.0 * ROW_H - 90.0
    let _ = w.eph.scroll_by(list, 3000.0, range.most, w.now_ns)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    let _ = b_turn(mut w, mut sh, mut s, 0)
    let row = w.rect_of(list.index(100)) ?? ui.Rect.zero()
    assert row.h == ROW_H && w.rect_of(list.index(0)) is .None && w.rect_of(list.index(120)) is .None
    let view = w.rect_of(list) ?? ui.Rect.zero()
    assert std.f32.abs(row.y - view.y) < 0.01
    b_click(mut w, mut s, list.index(101))
    assert s.rows == [101]
}
```

### 4.3 Tests to add when implementing (not prototyped; expected results fixed here)

25. `types`: an editor drawn with `draw_editor` and focused has `Root.kind == Text`, no ring, the
    I-beam over it; typing a character moves `caret.since` to that frame; a selected range sets
    `caret.off` at once and keeps it.
26. `select_input` leaves `READS` on its node; a press there followed by `Root.press` leaves
    `kind == Quiet` and no home asked.
27. The kit's `seam` carries `QUIET` and the resize bit of its axis: Tab to a divider rings
    nothing, and the pointer over it is the resize shape for that axis.
28. `Theme.rooted`: `primary == body_clear` exactly while `caret.off`; `selection == selected`
    exactly while `!key`; `still` follows the root.
29. Tooltip by keyboard: Tab to the tipped button shows its tooltip after the same delay with no
    pointer over it; `key: false` hides it.
30. Tooltip warm-up: leaving a shown tooltip for another tipped control within 300 ms shows the
    second with no delay (`TooltipState.Cooldown`).
31. Menu at the window's foot: the anchor low enough that `menu_height + POP_GAP + 8` does not
    fit under it: the panel's foot is `POP_GAP` over the anchor's top.
32. A menu with no takeable action: opens with nothing lit, Enter does nothing, Escape closes.
33. `kit_tests`' worst case (the break-ui catalog) extended with each new component fed
    `UNBROKEN`, a one-letter label, Cyrillic and emoji at 280 and 520 points wide: no run wraps
    but `dialog_text`, a toast's detail and an empty state's text; every run is set in the kit's
    faces (`view_tests`' rule).
34. `theme_tests`: the tooltip's `body` on `fg`, a `Strong` badge's `body` on `fg`, a `Done` and a
    `Failed` badge's ink on `body`, `surface` and `input`, a checked box's `body` on `fg`: each at
    least 4.5:1 in both themes; a checkbox's and a radio's `hairline_hover` edge at least 3:1 on
    `input` (if it is not, use `muted` for the edge and say so in theme.blood).
35. `model_tests` over the gallery with the Base section: the stop count rises by the controls
    added and every rule holds with no new test.
36. `place_tests`-style: the gallery's menu and confirmation opened at the window's least size
    stay inside the window.

## 5. Deliberately left out

- **Combobox / autocomplete, date picker, slider, accordion, drawer, avatar, breadcrumb,
  pagination, data table.** A slider and an accordion have `ui.kit` helpers and the kit has
  `segments` and `alert_fold`; none is in the brief's list and each is a file of its own later.
  A combobox is Final's search-plus-list, which stays the app's until direction F shows its
  shape.
- **Variable-height virtual lists.** `prim.Sizes` and `prim.shown` (the transcript's) and `ui`'s
  own `v.list` exist; the kit's list is equal rows only.
- **Nested menus, checkable menu items, menu bars, context-menu placement at the pointer.**
  Final's context menus are native.
- **Toasts pausing under the pointer, toast actions, stacking limits beyond `ToastQueue`'s.**
  `ToastQueue.pause` exists; the root does not call it.
- **Motion in the new components.** Pop-ups come and go at once (as Final's lists do, for the
  reason view/lists.blood gives: a field that fades in loses the focus it was given).
- **A per-node cursor in `ui`, a blur on unmount in `ui`, taking a node out of the Tab order.**
  Still the root's stand-ins.
- **Right-to-left layout.**
- **Changing the signature of any existing `prim` or `kit` function.** Only additions, one
  defaulted field, one `@inline`, two lines inside `Focus.sync`.
- **Moving `focus_box`, `reads_at`, `link_at` or the Escape chain out of the app.** That is F's.

## 6. README text

### 6.1 pkg/prim/README.md (new)

```markdown
# prim

Behaviour for Blood's `ui` with no look of its own: what a browser does for a page and `ui`
leaves to the app. Focus and its ring (ringed only when the keyboard brought it, never round
text), focus given back when a press leaves it on a button or a layer closes, layers that close
on Escape and on a press outside, text selection, the caret's blink, the pointer's shape,
scroll views read back, roving arrows, tooltips' timing, placement of panels against their
controls. Every ink, font and radius is a parameter: looks are a kit's.

It is on by default through one value and three calls.

    // 1. In the app's state.
    root: prim.Root = prim.Root {}

    // 2. In draw, first in the window's root stack.
    prim.root(mut v, a.root, layers(a))

    // 3. After each frame, with the window's scene.
    let out = a.root.frame(mut scene, prim.FrameIn { now }, layers(a), home)
    if out.cursor is .Some(shape) { let _ = window.set_cursor(shape) }
    // ...then, outside the scene's borrow:
    if out.told() is .Some(turn) { send(Msg.Focused { turn }) }   // update: a.root.took(turn, mut cmds)
    if out.again { invalidate() }

`layers(a)` is the one table the app keeps: what is open over the window, outermost first, each a
`prim.Layer { scope: prim.Scope { root, home, modal }, close, pass }`. `home` is where typing
lives (`ui.Id.none()` if nowhere). The complete program is in kit/README.md.

What the app tells it (`FrameIn`): the time, whether the window has the keys, Reduce Motion, and,
if it can know them, a press's click count and whether the button is held. Without the last two,
a press on nothing does not clear a text selection and a double click in a field does not select
a word; everything else works.

What a view leaves for it, each one call after the node: `prim.reads(mut v)` (text one reads: the
I-beam), `prim.link(mut v)` (the hand), `prim.quiet(mut v, resize)` (keeps the keyboard, never
ringed: a divider), `prim.types(mut v, editor)` (an editor the app draws), `prim.anchor(mut v)`
(a panel opens from here: `root.rect(id)`), `prim.tips(mut v, text)` (a tooltip).

The parts stand alone too: `prim.Focus`, `prim.Selection`, `prim.Scrolls`, `prim.FieldPress`,
`prim.rove`, `prim.place_at`, `prim.window`, `prim.Tiles`, the editor's layout and drawing.
`Root` is those, called in the one order that is right.
```

(The three snippets in it are fragments, shown indented, not fenced as `blood`, so
`pkg/check.sh`'s extraction of the kit README's one fenced program is not disturbed. They are
the lines of the program in 6.2, which compiles.)

### 6.2 kit/README.md: what changes

Keep the file's opening and its "Starting an app on it" steps. Replace its one fenced program
with this one (compiled as `demo/main.blood` in the scratch workspace, with the kit's tests
running beside it; `pkg/check.sh` extracts and checks it as before):

```blood
namespace myapp

// A window on the kit with the root connected: a button with a tooltip, a checkbox, and a menu
// that opens under a select, closes on Escape or a press outside, and gives the keyboard back.

@derive(Eq)
pub enum Msg { Check, Open, Close, Step { s: ui.kit.MenuState }, Take { i: u64 }, Saved, Drop { id: u64 }, Focused { turn: prim.Turn } }

pub struct App { root: prim.Root = prim.Root {}, check: ui.kit.CheckState = ui.kit.CheckState.Unchecked, menu: ui.kit.MenuState = ui.kit.MenuState {}, size: str = "" }

fn sizes() -> Vec<ui.kit.MenuEntry> { [ui.kit.MenuEntry.Action { id: "s", label: "Small" }, ui.kit.MenuEntry.Action { id: "m", label: "Medium" }, ui.kit.MenuEntry.Action { id: "l", label: "Large" }] }

/// What is open over the window, outermost first: the one list the root needs.
fn layers(a: App) -> Vec<prim.Layer<Msg>> {
    if !a.menu.open { return [] }
    [prim.Layer { scope: prim.Scope { root: panel_id(ui.key("root"), "menu"), home: menu_home(ui.key("root"), "menu") }, close: Msg.Close }]
}

fn draw(_w: u64, a: App, mut v: ui.View<Msg>) {
    let t = Theme.dark().rooted(a.root)
    let vp = ui.Rect.new(0.0, 0.0, v.width(), v.height())
    v.stack("root", ui.Box { w: .Fill, h: .Fill, style: v.style(ui.Style { bg: .Some(t.body) }) }) { mut v =>
        prim.root(mut v, a.root, layers(a))
        v.col("page", ui.Box { w: .Fill, h: .Fill, gap: SPACE_4, pad: ui.Insets.all(SPACE_8) }) { mut v =>
            checkbox(mut v, "check", "Remember me", a.check, .Some(Msg.Check), t)
            select(mut v, "size", "Size", a.size, "Choose a size", a.menu.open, 180.0, .Some(Msg.Open), t)
            button(mut v, "save", "", "Save", .Primary, .Default, .Some(Msg.Saved), t)
            tooltip(mut v, "Saves what you chose")
        }
        if a.menu.open {
            if a.root.rect(ui.key("root").child("page").child("size")) is .Some(anchor) {
                menu(mut v, "menu", anchor, vp, sizes(), a.menu, 180.0, t.body, t, { s => Msg.Step { s } }, { i => Msg.Take { i } })
            }
        }
        toasts(mut v, "toasts", a.root.toasts, t, { id => Msg.Drop { id } })
        tip_layer(mut v, a.root, vp, t)
        if a.root.ring_at is .Some(at) { focus_ring(mut v, at, t) }
    }
}

fn update(mut a: App, move m: Msg, mut c: ui.Cmds<Msg>) {
    match m {
        Msg.Check => a.check = if a.check is .Checked { ui.kit.CheckState.Unchecked } else { ui.kit.CheckState.Checked },
        Msg.Open => a.menu = menu_opened(sizes()),
        Msg.Close => a.menu = ui.kit.MenuState {},
        Msg.Step { s } => a.menu = s,
        Msg.Take { i } => {
            if sizes()[i] is ui.kit.MenuEntry.Action { id: _, label, shortcut: _, disabled: _, destructive: _ } { a.size = label.clone() }
            a.menu = ui.kit.MenuState {}
        }
        Msg.Saved => {
            let _ = a.root.toast(.Success, "Saved", "")
        }
        Msg.Drop { id } => a.root.untoast(id),
        // The one message for focus: `ui` is asked for the focus the root wants; what `took`
        // returns is what focus left, for an app that ends something on a blur.
        Msg.Focused { turn } => {
            let _ = a.root.took(turn, mut c)
        }
    }
}

pub fn main() -> u8 {
    provide { ui.WindowHost } {
        let r = ui.app.Runner.open<u64, Msg>()
        defer r.close()
        for f in FACES { r.font(f.0, "assets/fonts/${f.1}") }
        let a = App {}
        while r.next(mut a, { _a, mut sh => sh.window(0u64, "Kit", 480.0, 360.0) }, draw, update) {
            // After each frame: the root reads the scene once.
            let .Some(ix) = r.find_slot(0u64) else { continue }
            let out = prim.FrameOut {}
            if move r.take_slot(ix) is .Some(lw) {
                out = a.root.frame(mut lw.session.scene, prim.FrameIn { now: std.perf.now_ns().to_i64() }, layers(a), ui.Id.none())
                if out.cursor is .Some(shape) { let _ = lw.sh.set_cursor(shape) }
                r.restore_slot(ix, move lw)
            }
            if out.told() is .Some(turn) { let _ = r.send(mut a, 0u64, Msg.Focused { turn }, update) }
            if out.again { r.invalidate(0u64) }
        }
        0
    }
}
```

Add after the paragraph that lists the files:

```markdown
The base set, a file a family: `check.blood` (checkbox, switch, radio group), `panel.blood` (the
pop-up panel, menu, select, tooltip), `dialog.blood` (dialog, confirmation), `form.blood` (a field
with its label and error, progress, badge, empty state, rule), `toast.blood`, `list.blood` (a long
list that builds only the rows in view). Their state machines are Blood's own (`ui.kit.MenuState`,
`CheckState`, `TooltipState`, `ToastQueue`); their behaviour is `prim`'s, through one
`prim.Root` in the app's state, connected as the program above does. With it every control here
rings only for the keyboard, gives the keyboard back after a press, and every pop-up closes on
Escape and on a press outside and returns the keyboard to what opened it.

When to use which: an error belongs beside what caused it (`labelled`'s error line, an `alert`);
a toast is for something that happened elsewhere and needs no answer; a `confirm` only before
what cannot be undone. A component that takes a `body` is `@inline`, and a new one must be too.
```

## 7. Tasks for the implementer, in order

Gate after each numbered task: `blood check`, `blood test` (the task's tests), and at the end
`blood lint`, `blood build`, `sh pkg/check.sh`. Touch only `pkg/prim/**`, `pkg/edit/**`, `kit/**`
and `view/gallery.blood`. The app must build unchanged after every task.

1. `pkg/prim/layer.blood`: add `pass` (1.3). `pkg/prim/focus.blood`: the two insertions (1.4).
   Run `blood test pkg/prim`: all existing tests pass.
2. Add `pkg/prim/root.blood` (1.2) and `pkg/prim/root_tests.blood` (4.1) as given. 17 pass.
3. Leave the marks (1.5): `reads` in `select_input`, `types` in `draw_editor`. Add tests 25, 26.
   Watch the frame log's build phases on the transcript afterwards (section 8, item 2).
4. `kit/marks.blood`: `@inline` on `faded_scroll`. `kit/tabs.blood`: `prim.quiet` in `seam`; test
   27. `kit/theme.blood`: `Theme.rooted`; test 28.
5. Rank 1: `labelled` in `kit/form.blood`, its gallery entry, its line in kit/README.md.
6. Ranks 2 to 4: `kit/check.blood` whole, tests 18 and 19, gallery entries.
7. Rank 5 and 6: `kit/panel.blood` (`panel`, menu, select), test 20, tests 31 and 32, gallery
   entry. The gallery needs a `prim.Root` of its own or the app's: use whatever root the gallery's
   host passes; until F moves the app, the gallery keeps a `prim.Root` in the gallery's own state
   and `view/gallery.blood` calls its `frame` where `model_tests` drives it. If that cannot be
   done without touching the app's loop, draw the menu and the confirmation *open* as static
   entries and leave their opening to `base_tests`; say which was done in the commit.
8. Rank 7: `kit/dialog.blood`, test 21, gallery entry.
9. Rank 8: `tooltip` and `tip_layer`, tests 22, 29, 30.
10. Rank 9: `kit/toast.blood`, test 23.
11. Ranks 10 to 13: `progress`, `badge`, `empty_state`, `rule`, with gallery entries.
12. Rank 14: `kit/list.blood`, test 24.
13. `kit/kit_tests.blood` worst cases (33), `kit/theme_tests.blood` contrasts (34), the gallery's
    walk (35, 36).
14. READMEs (section 6). Replace kit/README.md's program; `sh pkg/check.sh` builds it. Note that
    the check's demo runs the kit's tests in namespace `myapp`: `base_tests.blood` names nothing
    of the app, so it runs there too.
15. Finish gate, and a line in AGENTS.md's Layers and Focus sections naming `prim.Root` (the
    owner's file: propose the text in the commit message rather than editing it if AGENTS.md is
    outside the wave's files).

## 8. Uncertain

1. **`FrameIn.press` for an app without a native hook.** `ui` gives a scene no click count and no
   "a press happened on nothing". Until it does, such an app loses the two behaviours of 1.6
   item 4. Worth asking Blood for; the root needs one line when it exists.
2. **Marks and the transcript's memo.** Each mark edits the memo it sits in (`notch_marks`' own
   comment warns of this). `select_input` already attaches an `on_input` there, so one more mark
   should cost nothing, but it was not measured: compare the frame log's B phases on a long chat
   before and after task 3.
3. **A one-action menu.** The menu's home (its rows box) and its only row then have the same box,
   and `model_tests` fails two Tab stops that share one. The gallery's menu has several actions;
   if a single-action menu must pass the walk, give the rows box `SPACE_1` of padding.
4. **`prim.mark` rides on `describe_traversal`** with a number no view uses. If a later `ui`
   reads traversal marks at declaration rather than at the frame's end, or seals `decl.marks`,
   the trick breaks; the fix would be a public "target node" in `ui`. Test 13 fails first.
5. **The hairline of a checkbox on raised paper** may be under 3:1 in the light theme (test 34
   decides; the fallback is named there).
6. **Live looks were not seen.** Nothing here was run in a window (no screenshots were allowed);
   sizes and inks follow the kit's tokens and were checked only by layout assertions.
7. **B5** (catcher for every non-modal top layer) is the one migration choice with a visible
   effect; F decides per layer with `pass`.
