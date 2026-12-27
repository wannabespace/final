# Tasks

A task list, to read and to start an app from. It uses every layer of the toolkit once.

Read the files in this order:

| File | What it holds |
| --- | --- |
| `app.blood` | the app without its window: the screens and their addresses (`route`), the tasks, the filter and the draft as signals with two memos (`rx`), the messages and `update` |
| `view.blood` | `draw`: what each screen shows, made of the kit's components |
| `store.blood` | the tasks as a file, read as a message and written when an effect says they changed |
| `main.blood` | the window loop: read the file when it is due (`flow.Resource`), write it, give `prim.Root` its frame |
| `app_tests.blood` | the tests, which type and press as a person does (`probe`) |
| `gallery.blood`, `site.blood`, `site_tests.blood` | a page of the kit's components, every page written as static HTML (`snap`), and their tests; an app needs none of them |
| `kit/` | its own copy of the kit, as any app has |

From the repository's root:

```text
blood pkg lock
blood test examples/tasks             # its tests, and the kit's
blood run app.main                    # the window
blood run app.main -- --site dist     # its pages as static HTML, in dist/
```

In a copy of its own (below) `blood run` alone is enough: `app.main` picks this app among the
repository's packages. The first `blood pkg lock` needs the network, to fetch Blood's own packages.

The tasks are kept in `.tasks/tasks` in the folder it runs in.

## Starting from it

Copy this folder out of the repository, `fonts/` into it, and give it a name of its own:

```text
cp -R examples/tasks ../myapp && cp -R fonts ../myapp/ && cd ../myapp
sed -i '' '1s/^namespace .*/namespace myapp/' *.blood kit/*.blood      # on macOS
```

Then replace `package.blood` by the one under Install in the repository's README, with
`Dep { name: "motion", source: .Blood }` and `Dep { name: "html", source: .Blood }` more among its
`deps`. `blood pkg lock`, `blood test` and
`blood run` work there. Without the gallery and the static pages it is a smaller start: their files,
and the lines that name them, each of which says so:

```text
rm gallery.blood site.blood site_tests.blood
sed -i '' '/[Gg]allery/d' app.blood view.blood      # on macOS
sed -i '' '/site/d' main.blood
```

## The static pages

They are frames, not an app: nothing on them presses. They are set in a fixed-width font, which the
frames were measured for, so the words fit their boxes; in the window the kit's own font is used.
