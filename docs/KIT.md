# Final on MarrowKit: what comes next

How the two are tied (the packages by Git, `kit/` a copy with a lock, `kit.sh`) is AGENTS.md's MarrowKit
section and `kit.sh`'s header. This is what is still to take, and what was weighed and left. Read with
MarrowKit's `docs/UI-SDK.md`, on its branch `ui-sdk-parity`.

## Final's views against the kit

What a person should feel: the keyboard of UI-SDK.md inside every control, and a Mac around it. Its
section 2 is the contract and Final keeps each exception there: a press leaves no focus on a button, a
modal is not closed by a stray click, disabled rows are skipped, text is edited by the system's keys.
Beyond it Final stays native where the Mac has the thing: context menus (`menu.m`, NSMenu), the menu
bar, the Open panel, the key's sheet, banners.

| Final's | The kit's | Verdict |
| --- | --- | --- |
| image viewer, dock, fields, title edit, segments, tiles, rows, alerts, notices, the asking card, suspense, file chips, the table sheet | the same files | already the kit's; they follow by `pull` |
| segments, tiles, the model card's levels | `segments`, `radio_group` after UI-SDK step 1 (one Tab stop, arrows pick) | **take, by pull**. The largest gain by keyboard for no view code: Tab crosses a group in one press. `segments(seek)` becomes `segments(pick)` |
| the find lists: Line, project and machines, model search, / and @ (`found_by`, `slash_fit`, `Msg.MenuTo`, `round_step`) | `prim.Finder` (`components`): accents folded, fuzzy, Page keys by ten, the runs that answered in ink (`Row.found`), "3 results" said | **take the model, keep the dress**: `Finder` under Final's own popover and rows, one list at a time, the Line list first. Not `command_dialog`: Final's lists open from their chips, have levels with a Back row, asides, rows that create, and lists that are still coming |
| `App.layers`, its own catcher, ring and pointer shape; no `prim.root` | `prim.root`, and after UI-SDK step 3 `Popup` with reasons | **wait**. `view/lists.blood` says why `prim.root` is not drawn: a press outside closes one level only. Step 3 lists "one press closes every non-modal level"; adopt when it is there, not before |
| no tooltips | `tooltip`, `tip_layer` | **take after that**: an icon button names itself under a resting pointer, as on a Mac. Needs `FrameOut.due` to reach `set_idle_wait_ms` |
| the transcript's Markdown (`lib/markdown.blood`, 703 lines) | `kit/markdown.blood` (936) | **no.** Final's comes a block at a time and fades from a byte (`fresh`), selects across replies (`prim.Selection` by tag), links paths it has checked, draws diffs, diagrams, formulas and shown files, leaves the question to the card, and is held by frame-fault and perf tests. The kit's would have to gain all of it first. Its names also collide with Final's, hence `out` |
| the sidebar's rows (`view/sidebar.blood`, 958 lines) | a sidebar on `components`, not written | **no.** Two-line rows, a draft row, a status mark, a grip, shelves, rename in place |
| context menus | a context menu, coming | **no.** NSMenu is the Mac's |
| confirmations as a page of their popover, the key's native sheet | `dialog`, `confirm` | **no** |
| banners (the system's), "Copied" in its button | `toasts` | **no.** Final has no toast, on purpose |
| the composer | `edit`, `prim`'s editor view; a textarea, coming | **no**: it is those packages already |
| checkbox, switch, menu, select, progress, badge, page, virtual list | in the copy, in the gallery | nothing to turn; they are held by `model_tests` and wait for a use |

## The order

What a person asked for is Final on the kit's source with styles of its own over it, as shadcn/ui is used. S1 to S3
made the ground: the packages pinned, `kit/` a copy with a lock, the three places a look lies (AGENTS.md, MarrowKit).
Today every token is MarrowKit's too, so Final has no style of its own yet; the day it wants one, `kit/theme.blood`
becomes `own` and nothing else moves. S4 to S6 put Final's own lists, layers and pointer code on the kit's. Each passes
the whole gate and ships alone. S about a day, M two or three, L four or five, of a person's time.

### First, one MarrowKit commit to pin

Its `main` is what Final pins (`5217a31`). Three things are to be there, in this order:

1. **What Final's kit has and MarrowKit's has not.** Small, no word of Final in it, a line of CHANGELOG each:
   - `kit/shown.blood`: `play_mark(v, corner, t)`, and `file_still` giving it `card`: in a card the mark is in the lower
     corner, clear of the thumbnail's subject. Until it is there the file is `own` in `kit/kit.lock`; after the pull its
     line there goes back to `same` by hand, since a pull keeps an `own` line.
   - `ui.EXPANDED` said of a control whose list is open, in `button_as` (`kit/button.blood`), `chip_named`
     (`kit/chip.blood`) and `notice_bar` (`kit/notice.blood`): a line each, from Final's branches `account-login` and
     `anchored`. `ui-sdk-parity` has the first two in the same words, and not the third. When those branches merge here
     before that pin, `design_tests` fails until the three files are `own` in the lock, with that as the why.
2. **`components`** (`f456837`), which has `prim.Finder` and merges into `5217a31` with no conflict. S4 needs only this.
3. **`ui-sdk-parity`** (`cdd4149`), its steps 1 to 3, which S5 and S6 need. It conflicts with `5217a31` in `kit/row.blood`,
   `kit/tile.blood`, `prim/README.md` and the site's drawings, and with `components` in those and in `kit/chip.blood`,
   `kit/field.blood`, `kit/shown.blood`, `prim/focus.blood`, `prim/layer.blood` and `prim/root.blood` as well. That
   merge is work in MarrowKit, by whoever knows both, before S5.

After each: `sh kit.sh pull <clone>`, `sh kit.sh pin <commit>`, `./marrow launcher`, the gate. The new files of the
kit come with a pull; one whose names are Final's own fails `layers_tests` and is then `out`, as `markdown.blood` is.

### S4: the find lists on `prim.Finder` (M for the first, then S to M each)

`Finder` holds what was typed, what it finds and the one lit; the popover, the rows and their words stay Final's. A
row that makes something ("New branch “x”", "Create x here") is no answer to the search, so it is appended to the
items as `Given` or kept after the hits; to settle on the first list, with a test, before the second.

| Order | List | Files | What goes |
| --- | --- | --- | --- |
| 1 | Line | `places.blood` (`place_rows`, `all_places`, `place_find`), `view/line.blood`, `lit.blood`, `update.blood` (`Msg.FindPlace`, `MenuStep`) | the filter in `place_rows`, its share of `menu_ix` |
| 2 | projects and machines | `machines.blood`, `view/lists.blood` (`find_field`), `update.blood` (`Msg.TypePlace`) | their filter; their levels, Back row and rows still coming stay |
| 3 | / commands | `view/slash.blood` (`slash_rows_for`, `slash_fit`, `in_order`) | `slash_fit`, `in_order` |
| 4 | models | `models.blood` (`model_rows`, `found_by`, `find_model`, `step_models`) | `found_by` becomes each item's `words`; the tiles keep `step_tiles` |
| 5 | @ files | `mention_rows` | only if the time of a keystroke on a large repository holds (`Finder.set` folds every item) |

Proof: `lit_tests`, `hover_tests`, `place_tests` and each list's own tests pass unchanged but for the order of what is
found, which `Fuzzy` changes and `Contains` does not: begin with `Contains`. Stop after the first list if it saved nothing.

### S5: the pull after UI-SDK steps 1 and 2 (S to M)

What breaks on the pull, and all of it is Final's to follow:

- The kit's functions ask `Msg: std.Clone`, and Final's `Msg` (`update.blood`) derives `Eq` alone. First, by itself:
  make it `Clone` and see that every payload is; it is the one unknown of size here.
- `segments(…, seek, t)` becomes `segments(…, t, pick)`, which gives the place and not a share: two calls in
  `view/composer.blood` (accounts, reasoning). The kit's `stop_at` may go with it, whose test is in `view/place_tests.blood`.
- `prim.roving` goes: `list_keys` in `view/lists.blood` takes `prim.group`.
- A group is one Tab stop: `model_tests`, `copying_tests` and `hover_tests` say "each stop once" and learn groups.
- Enter goes to the window from a checkbox or a switch; Final draws neither outside the gallery.

### S6: `prim.root`, then tooltips (L, then S)

Waits for step 3 as merged. `view/lists.blood` says at `catcher` why Final does not draw `prim.root`: it closed one level
where a press outside must close the whole list. A layer there now has `esc` and `out` apart, which is that difference.

1. `App.layers` (`view/lists.blood`): `close` becomes `esc`, and `out` is `Msg.CloseModels`; the @ and / lists take
   `pass`, so a click in the transcript still lands. `prim.dismiss`'s call in `keys.blood` follows.
2. `prim.root` in `draw` (`view/window.blood`); then `catcher` goes.
3. The ring: `focus_box`, `clip_of` in `keys.blood`. The asking card's ring, tight on its row, has to be sayable by a mark
   first, else that part stays.
4. The pointer's shape and `focus_kind`: views leave `prim.reads`, `link`, `quiet`, `types`; then the cursor lines of
   `sync_views` in `main.blood` and `reads_at` in `context.blood` go. The dividers' and the sidebar handle's shape is the dock's.
5. The page keys `prim.root` adds (Space, Home, End, Page Up and Down) must not reach the transcript or the draft where
   `keys.blood` has them already: check each against `shortcuts` before step 2 ships.
6. Tooltips: `FrameOut.due` into `set_idle_wait_ms` in `main.blood`, then `tooltip` on the buttons that are a mark alone.

Proof: `model_tests`, `hover_tests`, `panels_tests` (its golden file), and `$HOME/.final/focus` of the same inject lines
before and after. S6 meets any branch that touches `App.layers`, `keys.blood` or `main.blood`: land it between merges.

Not tried yet: none of S4 to S6 was compiled; what is said of MarrowKit's branches was read from them on 28 December 2026.

## Not worth doing

- Turning the transcript onto the kit's Markdown, the sidebar onto a kit sidebar, native menus onto the
  kit's, or popovers onto `command_dialog`: much risk, nothing a person would notice, some of it worse.
- An `add` command, a registry of components, or the kit as a package: the kit's files name each other, so a
  component alone is no unit; Blood has no way to restyle a fetched package, and the copy is what makes the
  look Final's. `kit.sh`'s `diff` and `pull` are worth lifting into MarrowKit once a second app holds a copy.
- Turning `rx`'s signals, `route`'s paths or `snap` to use in Final because they are there.

## What Blood allows (0.0.24)

A package path outside the checkout, a workspace member outside it and a symbolic link in it are each refused,
and there is no override: hence `kit-src/`, a real worktree inside Final that `workspace.blood` names and
Git ignores. A member pattern that matches nothing is no error. A dependency by `.Git` while `kit-src/`
holds a member of the same name is refused: "unexpected path on workspace dep".
