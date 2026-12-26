# The kit

Final's components, the fourth layer of its interface: Blood's `ui`, then the framework `flow`,
the primitives `prim` (behaviour with no look, over the editor's model `edit`), then this folder,
Final's look. Like shadcn/ui it is no package: a new app copies the folder and owns it. It names
only `ui`, `motion`, `flow`, `prim`, `edit`, `std` and itself, which Final's `layers_tests.blood` holds and
`pkg/check.sh` proves by building the example below on a copy of it.

`theme.blood` is the tokens: both themes' inks (`Theme.dark()`, `Theme.light()`), the type scale
(`TEXT_*`), spacing (`SPACE_*`), heights (`H_*`) and the faces (`SANS`, `MONO`, …, and `FACES`, each
face's font file). `pixel.blood` is the pixel style's primitives (the grid, the notched corner,
dithered fades and shadows, gauges, bitmap marks), `motion.blood` the stepped beats and the spring,
`inline.blood` text in runs laid into lines. The rest is a file a family, its tests beside it:
buttons, chips, fields, rows, alerts and notices, the asking card, tabs, the image viewer, the
suspense boundary, marks and the focus ring, each generic over the app's message type.

## Starting an app on it

1. Copy `kit/` into the app, and Final's `assets/fonts` (Geist, under the OFL) beside it.
2. Add the packages from a tag of Final's repository: `blood pkg add github:<owner>/final@<tag>
   --path pkg/flow`, the same for `pkg/edit` and `pkg/prim`, then `ui`, `ui.app` and
   `motion` as `blood guide ui` says.
3. Give its files the app's namespace, so its names are bare there:
   `sed -i '' 's/^namespace final$/namespace myapp/' kit/*.blood`.
4. Register the faces as the window opens, as here. `blood test` runs the kit's tests too.

```blood
namespace myapp

@derive(Copy, Eq) pub enum Msg { Tap }

fn draw(_w: u64, n: u64, mut v: ui.View<Msg>) {
    let t = Theme.dark()
    v.col("page", ui.Box { h: .Fill, gap: SPACE_3, pad: ui.Insets.all(SPACE_4), style: v.style(ui.Style { bg: .Some(t.body) }) }) { mut v =>
        button(mut v, "go", "arrow.up", "Pressed ${n}", .Primary, .Default, .Some(Msg.Tap), t)
        chip(mut v, "where", "folder", "myapp", .Some(false), .Some(Msg.Tap), .None, t)
        list_row(mut v, 0, Row { symbol: "square", name: "A row", under: "Its second line" }, .Some(Msg.Tap), 320.0, t)
    }
}

pub fn main() -> u8 {
    provide { ui.WindowHost } {
        let r = ui.app.Runner.open<u64, Msg>()
        defer r.close()
        for f in FACES { r.font(f.0, "assets/fonts/${f.1}") }
        let n: u64 = 0
        while r.next(mut n, { _n, mut sh => sh.window(0u64, "Kit", 400.0, 300.0) }, draw, { mut n, move _m, mut _c => n += 1 }) {}
        0
    }
}
```

To retheme, change `theme.blood`, where every colour is and nowhere else: `Theme.dark()` and
`Theme.light()`, the scale, `FACES` for other fonts. Its tests hold each ink against the papers it
sits on (WCAG ratios), so a change that leaves a role unreadable fails there first.

The one rule: a view writes no hover or press style; every interactive look is the kit's. A view
composes components and gives them its messages; a look that is missing is a new variant here,
with its states, never a style at the call site.
