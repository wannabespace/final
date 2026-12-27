# prim

Behaviour for Blood's `ui` with no look of its own: what a browser does for a page and `ui`
leaves to the app. Focus and its ring (ringed only when the keyboard brought it, never round
text), focus given back when a press leaves it on a button or a layer closes, layers that close
on Escape and on a press outside, text selection, the caret's blink, the pointer's shape,
scroll views read back and scrolled by Page Down, Page Up, Home, End and Space, the keyboard put on
a new screen, roving arrows, a list's one highlight moved by the pointer too, tooltips' timing, placement of panels against their
controls. Every ink, font and radius is a parameter: looks are a kit's.

It is on by default through one value and three calls (a fourth where a panel opens over a dialog).

    // 1. In the app's state.
    root: prim.Root = prim.Root {}

    // 2. In draw, first in the window's root stack.
    prim.root(mut v, a.root, layers(a), { turn => Msg.Focused { turn } })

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

With nothing open over the window the keys a browser scrolls by scroll here: the innermost scroll
view round what has the keyboard that can go further, else the largest. A key the app binds itself
(`View.key`) is the app's, Home, End and Space in a field are the field's, and Space on a control
presses it. A scroll view the app keeps itself (`FrameIn.own`) is left alone.

A change of screen is told by `prim.screen(mut v)` on the node that holds the screen, keyed by its
address: when it is another node than the frame before, the keyboard goes to the text in it marked
`prim.heading(mut v, takes)`, else to its first control, once there is one. It stays where it is in a
field that stayed, where typing has a home (`home`), and where the app gave it as it went. A heading
is no Tab stop: it can hold the keyboard only while `takes`, `a.root.wanted()` being its id. A
screen's filter or tab is best left out of its key, or each is a new screen.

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
(a panel opens from here: `root.rect(id)`), `prim.tips(mut v, text)` (a tooltip),
`prim.switches(mut v, on)` (a row that is a switch or a checkbox, to a screen reader) and
`prim.named(mut v, name)` (a field's name apart from its placeholder). `prim.listed` is a column a
screen reader hears as a list.

Whether a key or the pointer opened a layer is `root.opened_by_key(id)`, right from its first frame:
a kit lets what the pointer opened come and shows what a key opened at once. `FrameIn.still`
(Reduce Motion) is told to `ui`, which then puts every box at its place and keeps its fades.

A number that moves by the app's own hand is a `prim.Sprung`: `aim(to, spring)` turns it round from
where it is with the speed it has, `at(now, spring)` is its value in the frame drawn at `now`
(`v.now_ns`), and `frame(scene.shown_ns, scene.now_ns, spring)` after each frame says whether to draw
another. It is a closed form of the time and knows no `ui`, so a test reads it at any moment. `prim.Glide` says for how long siblings may glide after
a change, where the same rows must not when they scroll.

The parts stand alone too: `prim.Focus`, `prim.Selection`, `prim.Scrolls`, `prim.FieldPress`,
`prim.rove`, `prim.place_at`, `prim.window`, `prim.Tiles`, the editor's layout and drawing.
`Root` is those, called in the one order that is right.

## Tabs and splits

`prim.Tiles` is a layout: groups of tabs, side by side and one over another, each tab a key of the
app's. `Root.dock` lets it be dragged about: a tab, or anything outside it, splits a group where it
is let go at an edge, joins it in the middle, goes among its tabs over its strip. It knows where a
drop would land from the frame drawn, holds what is dragged by its key while a list reorders
under it, joins where a split has no room, scrolls a strip that hides tabs, and lets go on Escape,
behind another window and when what was pressed is gone. The app draws the groups, says what they are, sends one
message, and keeps the layout it is answered:

```blood
namespace panes

// A list at the side and a pane of tabs and splits, with no kit: boxes and words.

pub struct App {
    root: prim.Root = prim.Root { dock: prim.Dock { least_w: 200.0, least_h: 120.0 } },
    tiles: prim.Tiles = prim.Tiles {},
}

pub enum Msg { Open { key: str }, Dock { e: prim.DockMsg } }

pub fn update(mut a: App, move m: Msg, mut _c: ui.Cmds<Msg>) {
    match m {
        Msg.Open { key } => a.tiles.show(key, false),
        Msg.Dock { e } => match a.root.dock.on(a.tiles, move e) {
            prim.DockDid.Moved { tiles, .. } => a.tiles = tiles,
            prim.DockDid.Laid { tiles } => a.tiles = tiles,
            _ => {}, // Out: let go out of the window, for the app to open one there or not
        },
    }
}

pub fn draw(a: App, mut v: ui.View<Msg>) {
    let d = a.root.dock
    let at = prim.Area { x: 120.0, w: v.width() - 120.0, h: v.height() }
    v.stack("root", ui.Box { w: .Fill, h: .Fill }) { mut v =>
        v.col("list", ui.Box { w: .Fixed { pt: 120.0 } }) { mut v =>
            for key in ["one", "two", "three"] {
                let open = Msg.Open { key: key.clone() }
                v.button(key, key, open.clone())
                prim.drags(mut v, d, key, key, true, .Some(open), { move e => Msg.Dock { e } })
            }
        }
        v.stack("groups", ui.Box { w: .Fill, h: .Fill, pad: ui.Insets { left: at.x } }) { mut v =>
            let (boxes, _) = d.layout(a.tiles, at)
            for b in boxes {
                let g = a.tiles.groups[a.tiles.at(b.group) ?? 0].clone()
                v.col("g${b.group}", ui.Box { w: .Fill, h: .Fill, pad: ui.Insets { left: b.x - at.x, top: b.y - at.y } }) { mut v =>
                    v.row("strip", ui.Box { w: .Fixed { pt: b.w }, h: .Fixed { pt: 28.0 }, gap: d.tab_gap }) { mut v =>
                        for i in 0..g.tabs.len() {
                            let pick = Msg.Dock { e: prim.DockMsg.Pick { group: b.group, tab: i } }
                            v.button(g.tabs[i], g.tabs[i], pick.clone())
                            prim.drags(mut v, d, g.tabs[i], g.tabs[i], true, .Some(pick), { move e => Msg.Dock { e } })
                            prim.dock_tab(mut v, b.group)
                        }
                    }
                    prim.dock_strip(mut v, b.group)
                    v.col("body", ui.Box { w: .Fixed { pt: b.w }, h: .Fixed { pt: b.h - 28.0 } }) { mut v => v.text("says", a.tiles.shown_in(b.group), ui.StyleId.none()) }
                    prim.dock_body(mut v, b.group)
                }
            }
            prim.seams(mut v, a.root, a.tiles, at, { move e => Msg.Dock { e } })
        }
        // While something is dragged nothing under it lights; then where it would land: a box of the
        // layout as it will be, or the gap in a strip.
        prim.dock_sheet(mut v, d, { move e => Msg.Dock { e } })
        if d.landing(a.tiles) is .Some(l) {
            v.col("land", ui.Box { pad: ui.Insets { left: l.x, top: l.y } }) { mut v =>
                v.rect("box", ui.Box { style: v.style(ui.Style { border: .Some(ui.Color.srgb(59u8, 130u8, 246u8, 1.0)), border_w: 2.0 }), w: .Fixed { pt: l.w }, h: .Fixed { pt: l.h } })
                v.decorative()
            }
        }
        if d.busy() { v.key(ui.KeyIn.Escape, ui.Mods {}, Msg.Dock { e: prim.DockMsg.Cancel }) }
    }
}
```

Its frame is `Root.frame`, as above, and nothing more. `a.tiles.text()` is the layout to save and
`prim.parse_tiles(text)` reads it back. The kit's `dock` and `dock_over` are all of this drawn, and
[examples/panes](../examples/panes) is an app on them.

| Call | What it is |
| --- | --- |
| `Dock { gap, least_w, least_h, tab_gap, room_w, room_h, yields }` | the sizes, given once: the least a group is, how large a split may make the window, and how far what lies left of the groups gives way to them |
| `Dock { single: true }` | each group holds one key under a title, with no strip of tabs: in a group's middle what is dropped takes that key's place, or, from another group, the two change places (`tiles.swap(a, b)` for a key or a command) |
| `drags(v, dock, key, title, out, click, wrap)` | the control just drawn drags `key`; a press that does not travel is `click` |
| `dock_sheet(v, dock, wrap)` | drawn over everything but the ghost: while something is dragged, nothing under it takes the hover |
| `dock_strip`, `dock_tab`, `dock_body` `(v, group)` | what the node just drawn is |
| `seams(v, root, tiles, at, wrap)` | the dividers and their crossings: pointer, keys, cursor, double click, name |
| `root.seam_lines(tiles, at, me)` | the dividers that show now, to draw |
| `dock.on(tiles, msg)` | in `update`: `Moved`, `Laid`, `Out` or `Nothing` |
| `dock.layout(tiles, at)`, `dock.strip(group, widths, shown, room)` | the groups' boxes; how far a strip is scrolled |
| `dock.shown(tiles, at, now)`, `dock.shade(tiles, now)`, `dock.gliding(group, tab)` | the same as a frame draws them: a group on its way (`Pane`, with the room to lay it out in), the shade on its way, and whether a tab glides |
| `dock.went(was, to, moved)` | an app of its own close button says so, and the groups move there; `dock.on` says it of what it does |
| `dock.pace`, `dock.hop_pace` | the springs: a group's and a tab's, and the shade's |
| `dock.dragging()`, `dock.landing(tiles)` | what is under the pointer (`past`: beyond the window's edge; `out`: and may be let go there), and where it would land |
| `dock.dropped(tiles, key, group, zone, at)`, `dock.fits(tiles)`, `dock.least(tiles)` | the same rules, for a command or a key |
| `dock.busy()`, `dock.cancel()` | whether Escape is its own, and calling a drag off |

Where things will be and what a frame shows are apart: `layout`, `landing` and every rule answer with
the first, at once, so a press, a drop or a saved layout never waits. What the pointer changed moves
there; what a key changed, a divider dragged and anything under Reduce Motion is there at once.

`dock.blood`, `flight.blood`, `tiles.blood`, `strip.blood` and `pan.blood` name no `ui`: they are the model, for any
platform. One other than `ui` gives `dock.read` a `DockFrame` (the boxes of its strips, tabs and
bodies, the time and the clocks of this frame and the next, whether a press is held, the seam under the pointer) after each frame, sends `dock.on` its pointer's steps
(`DragStep`, a click being a press for which `travelled` is false) and draws `dock.seam_boxes`;
`dock_ui.blood` is that for `ui`.

While a button is down, ask `ui` nothing by giving it a press of your own (`Scene.dispatch_pick`):
that ends the drag. A drop on another window of the app is not known to it. A seam held as the window goes behind
another stays where it was dragged to.

## Limits

`ui` has no public way yet to some of what this needs, so `inside.blood` reads it from `ui`'s own
state, and no other file here does. An upgrade of Blood that breaks `prim` breaks that file:

- **The frame declared and laid out** (`Scene.slab`): the marks on nodes, what clips a box, which
  nodes are scroll views, a field's words, whether a canvas is painted from the clock.
- **What `ui` remembers between frames** (`Scene.eph`): how far a view is scrolled (and moving it),
  whether a press brought the focus, where the pointer is, a field's caret and selection.
- **Its routes** (`Scene.routing`, `Scene.latch`): the Tab stops, and where each letter of a field is.
- **The keys bound** (`View.key`), to leave the app its own, and which node lies in which.
- **Roles** `ui` gives no public way to: `View.describe_switch` does nothing on a row (`switches`), a
  one-line field's name is its placeholder (`named`), and a list must know its count before its rows
  are drawn (`listed` counts them after). A control given no press leaves the accessibility tree, so
  `disabled` keeps it there, named, by a drag it does not take.
- **A mark of its own** (`MARK_PRIM`): `reads`, `link`, `quiet`, `types`, `anchor`, `tips`, `screen` and `heading` ask `ui`
  for a traversal mark, the one kind that finds the node just declared, and make it theirs.
- **A field's letter stops** (`field_stops`), written into the view being declared.
