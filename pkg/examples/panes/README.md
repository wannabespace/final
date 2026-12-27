# Panes

Notes in tabs and splits. Drag a row of the list, or a tab, to the edge of a pane to split it, to
its middle to join it, among its tabs to put it there; drag the line between two panes, or press the
arrows on it. The layout is there again the next time.

| File | What it holds |
| --- | --- |
| `app.blood` | the app: the notes, the layout, `update` and `draw` |
| `main.blood` | the window loop: gives `prim.Root` its frame, and saves the layout when it changed |
| `app_tests.blood` | the tests, which drag as a person does (`probe`) |
| `site.blood`, `site_tests.blood` | the window's first frame written as static HTML (`snap`); an app needs neither |
| `kit/` | its own copy of the kit, as any app has |

What makes it dock is four things: `prim.drags` after a row of the list, the kit's `dock` where the
panes go, `dock_over` last, and `a.root.dock.on` in `update`, which answers the layout to keep.

From the repository's root:

```text
blood pkg lock
blood test examples/panes
blood run panes.main
```

The layout is kept in `.panes/layout` in the folder it runs in.

## Starting from it

Copy this folder out of the repository, `fonts/` into it, and give it a name of its own:

```text
cp -R examples/panes ../myapp && cp -R fonts ../myapp/ && cd ../myapp
sed -i '' '1s/^namespace .*/namespace myapp/' *.blood kit/*.blood      # on macOS
```

Then replace `package.blood` by the one under Install in the repository's README, with
`Dep { name: "motion", source: .Blood }` and `Dep { name: "html", source: .Blood }` more among its
`deps`. Without the static page:

```text
rm site.blood site_tests.blood
sed -i '' '/site/d' main.blood
```
