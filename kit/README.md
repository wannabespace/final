# The kit

Components for Blood's `ui`, as a folder you copy: like shadcn/ui it is no package. An app copies
`kit/` and owns it. It stands on the packages `flow`, `edit` and `prim` and on Blood's `ui` and
`motion`, and names nothing else, which `check.sh` proves by building the program below on a copy
of it in another namespace and running the kit's tests there.

`theme.blood` is the tokens: both themes' inks (`Theme.dark()`, `Theme.light()`), the type scale
(`TEXT_*`), spacing (`SPACE_*`), heights (`H_*`) and the faces (`SANS`, `MONO`, …, and `FACES`, each
face's font file). `pixel.blood` is the pixel style's primitives (the grid, the notched corner,
dithered fades and shadows, gauges, bitmap marks), `motion.blood` how everything moves (the springs, the stepped beats and the styles that carry them),
`inline.blood` text in runs laid into lines. The rest is a file a family, its tests beside it:
buttons, chips, fields, rows, alerts and notices, the asking card, tabs, the image viewer, the
suspense boundary, marks and the focus ring, each generic over the app's message type.

`dock.blood` is tabs and splits whole: `dock` draws the groups of a `prim.Tiles` layout with their
tabs, cards and dividers, moving to where a press put them, `dock_over` where what is dragged would land, its ghost, and the sheet that keeps the hover from what lies under it. An app that
draws its own groups uses the parts: `tab`, `tab_strip`, `dock_lines`, `dock_over`. Anything outside
them is made draggable with `prim.drags`.

`page.blood` is a screen's parts: `page` (a centred column `PAGE_W` wide that scrolls, keyed by the
screen's address), `title` (its heading), `list` and `item`. Going to another page puts the keyboard
on its title, or on its first control when it has none, as routers on the web do; nothing else is
to be called for it.

The base set, a file a family: `check.blood` (checkbox, switch, radio group), `panel.blood` (the
pop-up panel, menu, select, tooltip), `dialog.blood` (dialog, confirmation), `form.blood` (a field
with its label and error, progress, badge, empty state, rule), `toast.blood`, `list.blood` (a long
list that builds only the rows in view). Their state machines are Blood's own (`ui.kit.MenuState`,
`CheckState`, `TooltipState`, `ToastQueue`); their behaviour is `prim`'s, through one
`prim.Root` in the app's state, connected as the program below does. With it every control here
rings only for the keyboard, gives the keyboard back after a press, and every pop-up closes on
Escape and on a press outside and returns the keyboard to what opened it.

They move by themselves, from `motion.blood`'s springs: a menu the pointer opened fades in as it
rises from its control, one a key opened is there at once, a dialog dims the window under it, a
toast pushes the others up. What goes, goes at once. None makes a press or a key wait, and
`FrameIn { still: true }` (the system's Reduce Motion) leaves only the fades.

When to use which: an error belongs beside what caused it (`labelled`'s error line, an `alert`);
a toast is for something that happened elsewhere and needs no answer; a `confirm` only before
what cannot be undone. A component that takes a `body` is `@inline`, and a new one must be too.

A menu that opens over a dialog needs `prim.over(mut v, layers)` after the dialog; a radio
group's pick moves the keyboard with `Root.give(radio_id(group, i))`; a menu taller than the
window scrolls, its lit row kept in sight by `menu_lit`. An icon button's tooltip is for the eye
only: its own label is what a screen reader hears.

A field finds out for itself whether it has the keyboard, from `Theme.rooted`, and takes a name for
a screen reader apart from its placeholder. One of several buttons says whether it is the one chosen
with `button_in(…, State { chosen: .Some(on) }, …)`: its pressed fill holds, and a screen reader
hears a radio button. `segments` is the other choice among a few, one control on one track.

What a screen reader hears is `ui`'s to say, and it has no role for some of these: a checkbox is a
switch, which macOS announces as a checkbox, both with their state; a tab, a menu's row and a select
are buttons, with what they are in their words ("tab, 2 of 5") or their state; `segments` is a button
with its value; a menu and progress are groups.

## Starting an app on it

1. From a clone of the toolkit's repository (they are in no package, so `blood pkg lock` brings
   neither), copy `kit/` into the app, and the `fonts` folder (Geist, under the OFL, with its
   `OFL.txt`) beside it. Both are at the repository's root.
2. Write `package.blood` as the repository's README says under Install, with
   `Dep { name: "motion", source: .Blood }` after its `ui.app` line.
3. Give its files the app's namespace, so its names are bare there:
   `sed -i '' '1s/^namespace .*/namespace myapp/' kit/*.blood` (on macOS).
4. Put the program below in `main.blood`, then `blood pkg lock` and `blood run`, from the app's
   folder, where it finds `fonts`. It registers the faces as its window opens. `blood test` runs the
   kit's tests too.

```blood
namespace myapp

// A window on the kit with the root connected: a button with a tooltip, a checkbox, and a menu
// that opens under a select, closes on Escape or a press outside, and gives the keyboard back.

@derive(Copy, Eq)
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
        prim.root(mut v, a.root, layers(a), { turn => Msg.Focused { turn } })
        v.col("page", ui.Box { w: .Fill, h: .Fill, gap: SPACE_4, pad: ui.Insets.all(SPACE_8) }) { mut v =>
            checkbox(mut v, "check", "Remember me", a.check, .Some(Msg.Check), t)
            select(mut v, "size", "Size", a.size, "Choose a size", a.menu.open, 180.0, .Some(Msg.Open), t)
            button(mut v, "save", "", "Save", .Primary, .Default, .Some(Msg.Saved), t)
            tooltip(mut v, "Saves what you chose")
        }
        if a.menu.open {
            if a.root.rect(ui.key("root").child("page").child("size")) is .Some(anchor) {
                menu(mut v, "menu", anchor, vp, a.root, sizes(), a.menu, 180.0, t.body, t, { s => Msg.Step { s } }, { i => Msg.Take { i } })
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
        Msg.Open => {
            a.menu = menu_opened(sizes())
            menu_lit(mut a.root, ui.key("root"), "menu", a.menu)
        }
        Msg.Close => a.menu = ui.kit.MenuState {},
        Msg.Step { s } => {
            a.menu = s
            menu_lit(mut a.root, ui.key("root"), "menu", s)
        }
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
        for f in FACES { r.font(f.0, "fonts/${f.1}") }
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
            // A caret's blink, a tooltip's delay and a toast's end come by the clock alone.
            r.set_idle_wait_ms(out.wait_ms(60000))
        }
        0
    }
}
```

To retheme, change `theme.blood`, where every colour is and nowhere else: `Theme.dark()` and
`Theme.light()`, the scale, `FACES` for other fonts. Its tests hold each ink against the papers it
sits on (WCAG ratios), so a change that leaves a role unreadable fails there first.

`OWN` is a face left for the app's own marks, which the kit has no font for: register a font
there (`r.font(OWN, path)`) and a mark named `own.A` is drawn as the letter A of it, in any ink.

The one rule: a view writes no hover or press style; every interactive look is the kit's. A view
composes components and gives them its messages; a look that is missing is a new variant here,
with its states, never a style at the call site.
