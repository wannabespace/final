# Changelog

Every package carries the repository's version. Until 1.0 any release may change an API; what
changed is said here.

## 0.1.0 (unreleased)

The first release.

- `rx`: signals, memos and effects by revision, with `Stamp` for the revision of a memoised view.
- `route`: path patterns, search params, typed routes through the `Route` trait, guards with
  redirects, and a bounded history with `admit`, `hold` and `land` for data that loads.
- `flow`: `Resource` with `due` and the suspense phases, `Jobs`, `Kept`, `Beats`.
- `edit`: the editor's model.
- `prim`: focus, layers, selection, scrolling, field presses, roving, placement and the rest of
  the behaviours, with `Root` as their one owner; `Sprung` and `Glide` for what an app moves by
  hand. `Root.dock` is tabs and splits dragged about a window: `drags`, `seams`, and `Dock.on` for
  what a drop did; what a press changed there moves to its place (`Dock.shown`), and its model names
  no `ui`. The keys a browser scrolls by scroll, and a change of `screen` puts the keyboard on its
  `heading`.
- `probe`: a headless page for any `ui.App`, readers of a frame, and the interaction model as
  one assertion.
- `snap`: `page`, `fragment`, `page_pair`, `site` and `audit`.
- The kit: the components listed in its README, in two themes, moving by `motion.blood`'s springs.
- The umbrella package, the example apps, and `check.sh` as the gate.
