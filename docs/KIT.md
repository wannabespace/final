# Final on MarrowKit: what comes next

How the two are tied (the packages by Git, `kit/` a copy with a lock, `kit.sh`) is AGENTS.md's MarrowKit
section and `kit.sh`'s header. This is what of it a person feels in Final, what is still to take, and what was weighed
and left. Read with MarrowKit's `docs/UI-SDK.md`. Final pins MarrowKit's `617491c`: UI SDK's steps 0 to 5.

## UI SDK's behaviour in Final

MarrowKit's table of scenarios (`docs/UI-SDK.md`, section 5; `probe/scenarios.blood`) is run there on every
component. Here it is walked against what Final draws. Where the Mac and UI SDK differ, the Mac's way is Final's.

| Scenarios | In Final | |
| --- | --- | --- |
| `group-*`: one Tab stop, entered at the one chosen, arrows, Home and End inside, no ring for a press | **hold** in every list and panel, the @ and / lists, the sidebar's agents and its chats, a question card's choices, the model's reasoning levels and Claude's accounts | `place_tests`, `model_tests`. Not in a strip of buttons (the title strip, the composer's chips, the viewer's bar, a reply's row): each is a stop, MarrowKit's step 8. In the sidebar and the transcript Up and Down go on past the group to the rest of the area, as in a Mac's source list, and Home and End scroll |
| `group-rtl` | no | Final is in English and is not mirrored |
| `radio-arrow-picks`, `radio-enter-not` | **hold** in the segments. In the model tiles the arrows only light: a pick there can be a new chat on another CLI, so it is Enter's or a click's | `place_tests` |
| `check-*` | Space **holds** in the arrangement; the worktrees' review checks a row by Enter or Space, as each row of that list does its one thing | `place_tests`, `tidy_tests` |
| `button-*` | **hold** | `hover_tests`, `model_tests` |
| `menu-*`: opens on the press, letters, ends, held and let go on a row, Space, Tab, a press outside is swallowed | **hold** in the arrangement, Final's one menu; the menu bar and every secondary click are AppKit's own | `place_tests` |
| the same, in the lists at the chips, the gear and the title strip | they are popovers and not menus: they open on the click, their first or chosen row lit, arrows go round, rows that cannot be taken are passed over; a list with a find field takes letters into it, one without takes none | the letters wait for a list of the kit that has them |
| `menu-escape-all-levels`, `sub-*` | no submenu. A list's level (a machine's folders, a new worktree) is a page of the same panel, so Escape steps back one, as Back does | `panels_tests` |
| `pop-outside-through`, `menu-outside-down` | **hold**: every list and panel closes as the button goes down, and the press does what it does there | `place_tests` |
| `pop-tab-leaves` | **holds** in every list and panel | `place_tests` |
| `menu-hover-lights`, `menu-still-pointer` | **hold** | `lit_tests` |
| `layer-escape-top`, `layer-returns`, `layer-returns-pointer` | **hold**: opened by a key it gives the keyboard back to its control, by the pointer to the draft | `panels_tests`, `keys_tests` |
| `layer-escape-field-first`, `find-*`, `combo-escape` | Escape closes the list with what was typed in it, and does not empty the field first; no count is said; Page keys do nothing | S4 |
| `dialog-*`, `alert-safe-first` | the image viewer, Final's one modal layer, keeps Tab inside, and a press on its paper closes it, as Quick Look; confirmations are pages of their panel, their way back lit first | `viewer_tests` |
| `select-*`, `tip-*`, `toast-*`, `accordion-*`, `calendar-*` | Final draws none; its folds are buttons, on which arrows do not act | |
| `place-*` | **hold** | `place_tests`: every list at the least window |
| `slider-*` | dividers **hold**; a sound's scrubber has the pointer alone, no keys | step 7 there |
| `list-shift-range`, `virtual-end` | no list of Final's chooses several; the chat list builds every row | |
| `still` | **holds** | `view_tests` |

## Final's views against the kit

What a person should feel: the keyboard of UI-SDK.md inside every control, and a Mac around it. Its
section 2 is the contract and Final keeps each exception there: a press leaves no focus on a button, a
modal is not closed by a stray click, disabled rows are skipped, text is edited by the system's keys.
Beyond it Final stays native where the Mac has the thing: context menus (`menu.m`, NSMenu), the menu
bar, the Open panel, the key's sheet, banners.

| Final's | The kit's | Verdict |
| --- | --- | --- |
| image viewer, dock, fields, title edit, segments, tiles, rows, alerts, notices, the asking card, suspense, file chips, the table sheet | the same files | already the kit's; they follow by `pull` |
| the find lists: Line, project and machines, model search, / and @ (`found_by`, `slash_fit`, `Msg.MenuTo`, `round_step`) | `prim.Finder` (`components`): accents folded, fuzzy, Page keys by ten, the runs that answered in ink (`Row.found`), "3 results" said | **take the model, keep the dress**: `Finder` under Final's own popover and rows, one list at a time, the Line list first. Not `command_dialog`: Final's lists open from their chips, have levels with a Back row, asides, rows that create, and lists that are still coming |
| no tooltips | `tooltip`, `tip_layer` | **take**: an icon button names itself under a resting pointer, as on a Mac. Needs `FrameOut.due` to reach `set_idle_wait_ms` |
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
becomes `own` and nothing else moves. What is left passes the whole gate and ships piece by piece.

### S4: the find lists on `prim.Finder` (M for the first, then S to M each)

Waits for `components` in MarrowKit's `main`, which has `Finder`.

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

### S5: the rest of `prim.root` (M, then S)

`prim.root` is drawn and holds the layers. Still Final's own, and each can go by itself:

1. The ring: `focus_box`, `clip_of` in `keys.blood`. The asking card's ring, tight on its row, has to be sayable by a
   mark first, else that part stays.
2. The pointer's shape and `focus_kind`: views leave `prim.reads`, `link`, `quiet`, `types`; then the cursor lines of
   `sync_views` in `main.blood` and `reads_at` in `context.blood` go.
3. Tooltips: `FrameOut.due` into `set_idle_wait_ms` in `main.blood`, then `tooltip` on the buttons that are a mark alone.

Proof: `model_tests`, `hover_tests`, `panels_tests` (its golden file), and `$HOME/.final/focus` of the same inject lines
before and after.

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
