# Final on MarrowKit: what comes next

How the two are tied (the packages by Git, `kit/` a copy with a lock, `kit.sh`) is AGENTS.md's MarrowKit
section and `kit.sh`'s header. This is what of it a person feels in Final, what is still to take, and what was weighed
and left. Read with MarrowKit's `docs/UI-SDK.md`. Final pins MarrowKit's `9253e9e`: UI SDK's steps 0 to 5, and
the components.

## UI SDK's behaviour in Final

MarrowKit's table of scenarios (`docs/UI-SDK.md`, section 5; `probe/scenarios.blood`) is run there on every
component. Here it is walked against what Final draws. Where the Mac and UI SDK differ, the Mac's way is Final's.

| Scenarios | In Final | |
| --- | --- | --- |
| `group-*`: one Tab stop, entered at the one chosen, arrows, Home and End inside, no ring for a press | **hold** in every list and panel, the @ and / lists, the sidebar's agents and its chats, a question card's choices, the model's reasoning levels and Claude's accounts, the title strip, the composer's row, a message's and a reply's actions | `place_tests`, `model_tests`. While a list hangs from a strip its buttons are a stop each (`strip_group`): `Root.regroup` puts a panel's stops inside the group of the button it hangs from, and Tab out of the panel would come back to that button, for MarrowKit to mend (after the group's last). The viewer's bar is the kit's and is not a group there yet. In the sidebar and the transcript Up and Down go on past the group to the rest of the area, as in a Mac's source list, and Home and End scroll |
| `group-rtl` | no | Final is in English and is not mirrored |
| `radio-arrow-picks`, `radio-enter-not` | **hold** in the segments. In the model tiles the arrows only light: a pick there can be a new chat on another CLI, so it is Enter's or a click's | `place_tests` |
| `check-*` | Space **holds** in the arrangement; the worktrees' review checks a row by Enter or Space, as each row of that list does its one thing | `place_tests`, `tidy_tests` |
| `button-*` | **hold** | `hover_tests`, `model_tests` |
| `menu-*`: opens on the press, letters, ends, held and let go on a row, Space, Tab, a press outside is swallowed | **hold** in the arrangement, Final's one menu; the menu bar and every secondary click are AppKit's own | `place_tests` |
| the same, in the lists at the chips, the gear and the title strip | they are popovers and not menus: they open on the click, their first or chosen row lit, arrows go round, rows that cannot be taken are passed over; a list with a find field takes letters into it, one without goes to a row by them (`prim.Typed`); Page keys go ten rows | `place_tests` |
| `menu-escape-all-levels`, `sub-*` | no submenu. A list's level (a machine's folders, a new worktree) is a page of the same panel, so Escape steps back one, as Back does | `panels_tests` |
| `pop-outside-through`, `menu-outside-down` | **hold**: every list and panel closes as the button goes down, and the press does what it does there | `place_tests` |
| `pop-tab-leaves` | **holds** in every list and panel | `place_tests` |
| `menu-hover-lights`, `menu-still-pointer` | **hold** | `lit_tests` |
| `layer-escape-top`, `layer-returns`, `layer-returns-pointer` | **hold**: opened by a key it gives the keyboard back to its control, by the pointer to the draft | `panels_tests`, `keys_tests` |
| `layer-escape-field-first`, `find-*`, `combo-escape` | Escape closes the list with what was typed in it, and does not empty the field first; the count found is said once typing rests; Page keys go ten rows | `lit_tests`, `place_tests` |
| `dialog-*`, `alert-safe-first` | the image viewer, Final's one modal layer, keeps Tab inside, and a press on its paper closes it, as Quick Look; confirmations are pages of their panel, their way back lit first | `viewer_tests` |
| `select-*`, `tip-*`, `toast-*`, `accordion-*`, `calendar-*` | Final draws none; its folds are buttons, on which arrows do not act | |
| `place-*` | **hold** | `place_tests`: every list at the least window |
| `slider-*` | **hold** in a sound's scrubber (`prim.Slider`) and in the dividers | `shown_tests`, `groups_tests` |
| `table-*` | **hold** in a table open large, the kit's `table` | `place_tests`: Space closes the viewer, as for all it shows but what plays |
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
| the find lists: Line, project and machines, model search, / and @ | `prim.Finder`, `command_dialog`, `combobox` | **no.** Weighed on the Line list first: its filter is one line over rows read afresh from the state each frame (`place_rows`), and its highlight is the one every list shares (`lit.blood`). A `Finder` would hold a second copy of the rows and of the highlight to keep in step, and beside its hits the rows that make something ("New branch “x”"), levels with a Back row, and rows still coming. What of it a person feels is taken without it: Page keys by ten, the count said. Left: accents folded, and the runs that answered in ink (`Row.found`), a change of look for the owner to ask for |
| no tooltips | `tooltip`, `tip_layer` | **take**: an icon button names itself under a resting pointer, as on a Mac. Needs `FrameOut.due` to reach `set_idle_wait_ms` |
| the transcript's Markdown (`lib/markdown.blood`, 703 lines) | `kit/markdown.blood` (936) | **no.** Final's comes a block at a time and fades from a byte (`fresh`), selects across replies (`prim.Selection` by tag), links paths it has checked, draws diffs, diagrams, formulas and shown files, leaves the question to the card, and is held by frame-fault and perf tests. The kit's would have to gain all of it first. Its names also collide with Final's, hence `out` |
| a sound's row, its scrubber | `audio_bar` over `prim.Slider` | **the kit's** |
| a table open large | `table` over `prim.Table` | **the kit's**; panning sideways and the order of cells that hold money or percents are Final's (`sort_cells`) |
| the sidebar (`view/sidebar.blood`) | `sidebar`, `sidebar_list` | **no.** The kit's rows are of one line and one height; Final's are of two, with a draft row, a status mark, a grip to drag a chat by, an agent's subagents under it and rename in place, and its edge gives way to the groups beside it |
| the folds: the Chats section, archived, a run of steps, a call | `collapsible`, `accordion` | **no.** Each is a row of its list with its own words, count and mark, and in the transcript opens with the growing the turn has |
| agents' faces | `avatar` | **no**: a pixel sprite drawn from a seed, not a picture or letters |
| the composer's and the panels' cards | `card` | **no**: they float on a dithered shadow, and Final has no plain card |
| the machines' levels | `breadcrumb` | **no**: a level of a narrow list says Back and the one place it goes to |
| no dates to pick, no long field but the composer | `calendar`, `date_picker`, `textarea`, `slider` | nothing to turn |
| context menus | `context_menu` | **no.** NSMenu is the Mac's |
| confirmations as a page of their popover, the key's native sheet | `dialog`, `confirm` | **no** |
| banners (the system's), "Copied" in its button | `toasts` | **no.** Final has no toast, on purpose |
| the composer | `edit`, `prim`'s editor view; `textarea` | **no**: it is those packages already |
| checkbox, switch, menu, select, progress, badge, page, virtual list | in the copy, in the gallery | nothing to turn; they are held by `model_tests` and wait for a use |

## The order

What a person asked for is Final on the kit's source with styles of its own over it, as shadcn/ui is used. S1 to S3
made the ground: the packages pinned, `kit/` a copy with a lock, the three places a look lies (AGENTS.md, MarrowKit).
Today every token is MarrowKit's too, so Final has no style of its own yet; the day it wants one, `kit/theme.blood`
becomes `own` and nothing else moves. What is left passes the whole gate and ships piece by piece.

### S4: the components (done)

Taken: `prim.Slider` in a sound's scrubber, `table` in a table open large, `prim.group` in the strips of buttons,
`prim.Typed` in the lists, `Root.say_later` in the searches. The rest was weighed above and stays Final's. A component
Final draws nowhere is `out` in `kit/kit.lock` and not in the copy, so it costs no gallery row, no lint and no
name (`avatar` and `sidebar` are Final's own); the day a view wants one, its `out` line goes and `sh kit.sh pull` brings it.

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
