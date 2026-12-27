# Contributing

## The gate

```text
sh check.sh
```

must pass before a change is merged; CI runs the same script. It builds a tree of its own in a
temporary folder, so it never writes here. Its header lists its seven steps. While you work,
`blood test rx` (or any package's folder) is the inner loop.

## How the repository is laid out

- A package is a folder at the root with a `package.blood`: `rx`, `route`, `flow`, `edit`,
  `prim`, `probe`, `snap`, and `all`, the umbrella. Its files are flat in the folder, their
  tests beside them in `*_tests.blood`.
- `kit/` is not a package: an app copies it. Its files are in namespace `app` here.
- `examples/tasks` is an app on all of it, with its own copy of the kit in `examples/tasks/kit`.
  `check.sh` fails when that copy is not `kit/` in the example's namespace: after changing
  `kit/`, run `for f in kit/*.blood; do sed '1s/^namespace .*/namespace app/' "$f" > "examples/tasks/$f"; done`.
- `examples/panes` is a small one on `prim.Dock` and the kit's `dock`, its copy of the kit made the same
  way, in namespace `panes`.
- `fonts/` holds the kit's fonts and their licence.

## Rules a change keeps

1. **A package names nothing above it.** The order is `rx`, `route`, `flow` (`std` only), `edit`
   (`ui.doc`), `prim` (`ui`, `edit`), `probe` (`ui`, `prim`), `snap` (`ui`, `html`, `route`), then
   the kit (`ui`, `motion`, `flow`, `prim`, `edit`). `prim` has no ink, font or radius of its
   own: a look is the kit's.
2. **A sibling is named, never pathed.** `Dep { name: "edit" }`, with no `source`: Blood refuses
   a fetched package whose dependency is a path.
3. **A package's namespace is its name.** Blood refuses anything else in a fetched package.
4. **Every claim has a test.** A README says what a test shows, and names its limits. Words
   such as fast, simple or powerful are not claims.
5. **Every `blood` block in a README compiles.** `check.sh` reads a block by its first line:
   `namespace x` makes it a file of an app of its own, depending on every package (a `main`
   that opens no window is run and must exit 0); `Package {` is the consumer's manifest, of
   which the root README has one; anything else is a test file of that README's own package,
   written as it would stand in `readme_tests.blood`. Fence what is only a fragment as `text`.
6. **Lint is silent.** `blood lint` prints nothing for the packages and the example (the kit's copy in it aside). An advice
   answered on purpose is listed in `blood-lint.json`, with the reason in the type's comment.
7. **One version.** `VERSION` in `all/bloodkit.blood`, `version` in every `package.blood` and
   a section of `CHANGELOG.md` move together.
8. **The name is written two ways only**: `bloodkit` where it is an identifier (the umbrella's
   name, an address, a command) and `Bloodkit` in prose. `rename.sh` rewrites exactly those.
9. **Nothing of an application.** No app's name, paths, messages or types in a package or in
   the kit, and no logo or trademark of anyone in the repository.

## A new package

Make its folder with a `package.blood` (name, the repository's version, its dependencies by
name), its sources and tests, and a README with one block. Add it to `all/package.blood` (with
the `caps` it needs, which a consumer then grants), to the umbrella's test, to the table in
`README.md`, to rule 1 above and to `workspace.blood`.

## A new kit component

A plain function generic over the message type, in the file of its family, taking the theme
last among its values. It writes every state it has (rest, hover, pressed, focused, disabled)
itself: a view that uses it writes no style. One that takes a body is `@inline`. It gets a row
in the example's gallery (`examples/tasks/gallery.blood`), which puts it under the interaction
model's test and on the static gallery page, and a line in `kit/README.md`.

## Commits and releases

One change a commit, its message a sentence saying what is now true. A release is: the version
moved (rule 7), `sh check.sh` green on `main`, the tag `v<version>` pushed. The README's
install block names that tag.
