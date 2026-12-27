# prim

Behaviour for Blood's `ui` with no look of its own: what a browser does for a page and `ui`
leaves to the app. Focus and its ring (ringed only when the keyboard brought it, never round
text), focus given back when a press leaves it on a button or a layer closes, layers that close
on Escape and on a press outside, text selection, the caret's blink, the pointer's shape,
scroll views read back, roving arrows, tooltips' timing, placement of panels against their
controls. Every ink, font and radius is a parameter: looks are a kit's.

It is on by default through one value and three calls (a fourth where a panel opens over a dialog).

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
    runner.set_idle_wait_ms(out.wait_ms(60000))   // a caret, a tooltip and a toast change by the clock

`layers(a)` is the one table the app keeps: what is open over the window, outermost first, each a
`prim.Layer { scope: prim.Scope { root, home, modal }, close, pass }`. `home` is where typing
lives (`ui.Id.none()` if nowhere). The complete program is in kit/README.md.

A dialog's scrim lies over everything drawn before it, so a modal layer binds its own Escape (the
kit's `dialog` does), and an app whose dialog opens a panel over itself (a select in a form)
calls `prim.over(mut v, layers(a))` after its dialogs and before those panels: Escape and a press
outside then close the panel, not the dialog.

`Root.reveal(list, row)` scrolls a row into sight over the next frames, `Root.give(id)` moves the
keyboard, `Root.press(p)` takes the `Press` that `prim.select_input` sends, and `Root.toast` raises
a toast. `Root.frame` runs once after every frame: an input that arrives before it is read
against the frame before.

What the app tells it (`FrameIn`): the time, whether the window has the keys, Reduce Motion, and,
if it can know them, a press's click count and whether the button is held. Without the last two,
a press on nothing does not clear a text selection and a double click in a field does not select
a word; everything else works.

What a view leaves for it, each one call after the node: `prim.reads(mut v)` (text one reads: the
I-beam), `prim.link(mut v)` (the hand), `prim.quiet(mut v, resize)` (keeps the keyboard, never
ringed: a divider), `prim.types(mut v, editor)` (an editor the app draws;
`draw_editor` leaves it itself, as `select_input` leaves `reads`), `prim.anchor(mut v)`
(a panel opens from here: `root.rect(id)`), `prim.tips(mut v, text)` (a tooltip).

Whether a key or the pointer opened a layer is `root.opened_by_key(id)`, right from its first frame:
a kit lets what the pointer opened come and shows what a key opened at once. `FrameIn.still`
(Reduce Motion) is told to `ui`, which then puts every box at its place and keeps its fades.

What moves by the app's own hand is a `prim.Sprung` (a number) or a `prim.SprungRect` (a box):
`aim(to, now, spring)` turns it round from where it is with the speed it has, `at(now, spring)` is
its value then, `moving(now)` says whether to draw again. They are closed forms of the time and know
no `ui`, so a test reads them at any moment. `prim.Glide` says for how long siblings may glide after
a change, where the same rows must not when they scroll.

The parts stand alone too: `prim.Focus`, `prim.Selection`, `prim.Scrolls`, `prim.FieldPress`,
`prim.rove`, `prim.place_at`, `prim.window`, `prim.Tiles`, the editor's layout and drawing.
`Root` is those, called in the one order that is right.

## Limits

`ui` has no public way yet to some of what this needs, so `inside.blood` reads it from `ui`'s own
state, and no other file here does. An upgrade of Blood that breaks `prim` breaks that file:

- **The frame declared and laid out** (`Scene.slab`): the marks on nodes, what clips a box, which
  nodes are scroll views, a field's words, whether a canvas is painted from the clock.
- **What `ui` remembers between frames** (`Scene.eph`): how far a view is scrolled (and moving it),
  whether a press brought the focus, where the pointer is, a field's caret and selection.
- **Its routes** (`Scene.routing`, `Scene.latch`): the Tab stops, and where each letter of a field is.
- **A mark of its own** (`MARK_PRIM`): `reads`, `link`, `quiet`, `types`, `anchor` and `tips` ask `ui`
  for a traversal mark, the one kind that finds the node just declared, and make it theirs.
- **A field's letter stops** (`field_stops`), written into the view being declared.
