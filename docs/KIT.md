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

Each step passes Final's whole gate and ships alone. S about a day, M two or three, L four or five.

| Step | Size | Waits for |
| --- | --- | --- |
| `prim.Finder` under the Line list, then the others if it paid | M each | `components` on MarrowKit's `main` |
| Pull after UI-SDK steps 1 and 2: one Tab stop a group, Enter never toggles | S to M | those steps in MarrowKit |
| `prim.root` in `draw`, Final's catcher, ring and pointer code out; then tooltips | L, then S | UI-SDK step 3 |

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
