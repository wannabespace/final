# Review of the toolkit move (421c271 against abd4a0c)

Independent review: nothing here is taken from the implementers' reports. Everything was run in
scratch exports of both commits; a window ran only with a scratch HOME, `FINAL_DEBUG=1` and
`FINAL_HIDE=1`. The logo font move (`e2.patch`) is not covered.

## Verdict

- **Must fix before the owner uses the app: none found.** The app at 421c271 behaves as abd4a0c
  did in every comparison made (below), with one tested, deliberate difference (S1).
- **Should fix before publishing: 9.** **Later: 7.**
- The toolkit is real and tested, but the app uses much less of it than the documents suggest:
  `prim.Root` (one call a frame) and `route.History` as a one-deep "which panel" value. `rx`,
  `snap`, `flow.Resource.due`, `prim.root`/`prim.over`, the root's toasts and tooltips and the
  new kit components are used by no view of the app (F.md says so; AGENTS.md and the root
  `package.blood` do not).

## What was run

| Check | Result |
| --- | --- |
| `blood test`, whole suite, 421c271 | 1294 passed, 0 failed, 2 min 05 s |
| `blood build`, both commits | ok |
| `sh pkg/check.sh` (packages alone, README programs, consumer from Git, rename) | ok, 3 min 09 s |
| `f_drive.sh` tour (154 steps), base and after, `f_compare.sh` | same: 110 focus lines, menus, opened, copied, no new frame fault |
| A second tour of my own (`review/tour2_steps.txt`: a panel over a panel, levels left open, Escape ladders, keyboard-opened lists, away and front with a panel open) | same but for S1 |
| Caret, live, without the frame log | blinks on the clock, restarts on typing, away while a range is selected |
| Frame cost, same tour, both binaries (FINAL_FRAMES) | median cycles a frame 11.4 Mc before, 12.0 Mc after; inside `Runner.next` 6.5 and 6.7; the loop's own passes 4.2 and 4.0. Within noise (the two ran side by side); no regression measurable |
| Slowest tests, idle machine | 9.3 s (worktree removal on a real playground), 6.0 to 6.8 s (store, migration, gallery walks), 5.7 s (pairing). The 21 s seen under load is about 3x |
| Adversarial tests: rx 5, route 12, prim.Root 6 (`review/*.txt`) | 18 pass, 5 fail (S2, S3, S4, L1, L2) |
| Mutation, 52 mutants in a scratch copy | 44 killed by the package's or the app's tests; survivors below and in S6 |

Mutation detail. rx 11: 8 killed; the three survivors are equivalent or redundant (a slot's revision is
bumped both at release and at reuse, either alone suffices; a string's length in a stamp). route 8 of 8. flow `Resource.due` 2
of 2. `prim.Focus` 7: 5 killed in pkg/prim, the other 2 only by the app's suite. `prim.Root` 7: 5
killed. probe 6: 4 killed. snap paths 6 of 6. `panels.blood` 5: 4 killed by `panels_tests.blood`,
the fifth is redundant with update.blood:331.

## Should fix before the toolkit is published

**S1. A worktree removal's result closes whatever panel is open, and leaves the keyboard behind.**
tidy.blood:219 (`take_cleared`, called from the window loop when the job ends) now calls
`set_panel(Panel.Tidy, true)`. Before, the review came up over an open panel and Escape closed
them in turn; now it replaces it: with the Phones sheet open the pairing is cancelled
(`App.left`, panels.blood:95), which `panels_tests.blood:571` asserts, so it is intended. What is
not: live, the review then comes up without taking the keyboard (the focus file has no move; at
abd4a0c it moved to the review and Escape gave it back), because both popovers share a root id
and `Focus.sync` sees neither a close nor an open. Reproduce: `phones`, `phonepair`, `wtfake said`.
Fix: in `take_cleared`, keep `said` and open the review only when no other panel is open (the
banner already shows), or give each popover its own layer root. Sure (seen live, both binaries).

**S2. rx: the equality cut-off is lost for a memo derived inside another memo's function.**
pkg/rx/rx.blood:184 hands the inner memo's own reads to the outer one, so the outer runs again
when the inner's result did not change. README and rx.blood:179 say "a result equal to the last
moves nothing that read it". Failing test: `review/rx_adv_tests.blood.txt`, "ADV nested memo"
(runs 3, expected 2). The shipped test (rx_tests.blood:151) uses changing values and cannot see
it. The hand-up is needed in a pull model, so fix the words: say the cut-off holds for a result
read as a signal and not for a nested `get`, and pin it with a test. Sure.

**S3. route: `History.replace` at the first entry replaces home.** pkg/route/history.blood:73;
README line 98 says "Home, the route it was made with, is never dropped, and `reset` goes there".
Failing test: `review/route_adv_tests.blood.txt:90`. Fix: keep home apart from the stack, or say
that `replace` at home changes it. Sure.

**S4. prim.Focus: two nested layers closed in one frame send the keyboard home, not to what opened
the outer one.** pkg/prim/focus.blood:210-216 keeps only the innermost closed scope, whose opener
is gone with the outer layer. Failing test: `review/prim_adv_tests.blood.txt:116`. Same code as
abd4a0c, so no regression, and the app opens one panel at a time; a stranger with a menu in a
dialog closed together hits it. Fix: when the opener of the scope closed is not drawn, try the
openers of the scopes closed with it, outermost last. Sure.

**S5. The root package depends on packages the app never names.** package.blood lists `rx` and
`snap` (no use outside pkg/), and `probe` as a dependency rather than a test dependency. Fix:
drop `rx` and `snap`, move `probe` to `test_deps`. Sure.

**S6. Tests that pass with the code broken.** In pkg/prim: a press no longer takes a keyboard
ring away (focus.blood:204), focus gone to nothing is not given home (focus.blood:248), the opener
inherited from a layer that closed as another opened (root.blood, step 3 of `Root.frame`), a tooltip behind another app
(root.blood, step 8): all four mutants pass pkg/prim; the first two are caught only by the app's suite,
which a consumer does not have. In pkg/probe: dropping the check of a ring behind another app, and
the final check of GivesBack (model.blood, `hold_press_ring` and `hold_gives_back`), fails no
test. Fix: one test each in the package. Sure.

**S7. Duplicates of our own.** `kit/motion.blood:26-29` `CARET_BLINK` and `caret_away` are
`prim.CARET_BLINK` and `prim.blink_away` (pkg/prim/root.blood:124-132), used now only by
debug.blood:876 and a kit test: delete and name prim's. `view/lists.blood:48` keeps the app's own
`catcher` beside `prim.root`, which does the same from the layers table (the F2c step dropped).
`App.where_at_chip` is still state by hand next to `Panel.Where`. `view/transcript.blood:73` `mix`
(23 uses) is the hand-written stamp `rx.Stamp` was made to replace. Sure.

**S8. The documents say more than the code does.** docs/toolkit/PLAN.md and the commit read as
"Final on the toolkit"; the app uses `prim.Root` and `route.History` (never deeper than one), and
nothing of rx, snap, `Resource.due`, `FrameOut.due`/`cursor`, the root's toasts and tooltips, or
the new kit components (gallery only: checkbox, switch, radio_group, menu, select, dialog, confirm,
toasts, tooltip, progress, badge, empty_state, rule, virtual_list). pkg/README.md is honest about
the packages; add one line there or in AGENTS.md saying what the app itself uses. Also: the README
is titled Bloodkit (PLAN.md notes the name is taken; the owner's last word was BloomKit), its
manifest has `OWNER`, and its `[kit](kit)` links resolve only after `split.sh`. Sure.

**S9. prim and probe read `ui` internals.** `describe_traversal` rewritten to `MARK_PRIM`,
`scene.slab.v.decl.marks`, `scene.eph`, `scene.routing.displayed.tabs`. The README's Known limits
says so; before publishing, gather them in one file a package (as `pkg/probe/scene.blood` begins
to) so a Blood upgrade breaks one place. Fairly sure.

## Later

- **L1.** route: a rest parameter does not round-trip an encoded slash (`/files/a%2Fb/c` fills as
  `/files/a/b/c`). README line 91 documents it. `review/route_adv_tests.blood.txt:50`.
- **L2.** rx: `Memo.as_signal` after a write, before the inner memo is derived, traps only if
  the memo itself is stale; a memo over a stale memo says fresh. Documented ("assert `fresh` on
  every memo"). `review/rx_adv_tests.blood.txt:16`.
- **L3.** probe `OneStop` compares a stop only with the one before it (model.blood:170); two
  stops sharing a box with one between are missed. A live control that is no Tab stop is listed in
  `Walked.unreached`, not as a fault: say so in the README's rules.
- **L4.** Test time. Nothing is near 30 s on an idle machine, but the gallery walks (6 to 7 s) are
  the ones that reached 21 s. Split the walk by gallery section, or give those tests their own limit.
- **L5.** lib/local_url.blood:31 parses an address by hand; `std.url.parse` gives host and port.
  Keep the allowlist (whole-host compare, no userinfo), take the parsing from std.
- **L6.** kit `toasts` and `dialog_width` compute a width from `v.width()` less edges with no floor;
  under about 40 points wide it is negative. No window is that small; clamp at 0.
- **L7.** `Root.frame` ignores `FrameOut.due` in the app (the loop wakes by its own timers), so a
  tooltip or a toast, once used, would not tick while the window idles. Wire it when they are used.

## Duplication with Blood 0.0.24

Verdict: **little true duplication; where Blood has the piece, ours mostly already wraps it.**

| Ours | Blood's | Suffices? | Do |
| --- | --- | --- | --- |
| route `Search`, `Location`, encoding | `std.url` (`next_param`, `push_query`, `decode_segment`, `parse`) | route is built on it | keep |
| route `Pattern`, `History`, `Guard` | `http.Router` (server, bytes, compiled table) | no: no typed fill, no history | keep |
| rx | none (`ui.Rev`, `col_rev` are the consumer of a stamp) | no | keep |
| rx `Stamp` | `std.hash` (`mix64`, FNV, `Hasher`) | Stamp is a thin fold over it | keep |
| flow `Jobs` | `ui.inbox` (background results to the UI thread) | not compared: not a dependency, no source here; `Jobs` must run without `ui` | keep, look once |
| flow `Resource.due`, backoff timers | `schedule` (retry and repeat with jitter, cron) | probably for `server/schedule.blood`'s cron and the limits' backoff | look; not compared in detail |
| flow `Kept` | `kv`, `cache` | no: a compare-and-write of one small file | keep |
| flow `Beats`, kit/motion | `motion` (springs, easing) | kit already uses `motion.Spring`; `Beats` is stepped | keep |
| prim `Focus` ring | `ui.Scene.focus_visible` | no: per window, rings a pointer-focused field, no blur by difference, no scopes | keep (AGENTS.md says "until ui has it") |
| prim caret blink | `ui.FieldBlink` (530 ms, `tick`) | same rule for `ui`'s own fields; ours also covers the editor and a range | wrap later: one constant, not two |
| prim tooltip, toast timing | `ui.kit.TooltipState`, `ToastQueue` | yes | already wraps |
| prim `window`, `Sizes`, kit `virtual_list` | `ui.View.list`, `ui.VList` (measured rows, `prepend`, `sticky`), `ui.Anchor` | likely yes for equal rows and for the transcript's windowing | **the one real candidate: try `ui.VList` before publishing `virtual_list`** |
| prim `ellipsize`, `place_at`, `Tiles`, `Selection`, `rove` | nothing found in `ui` or `std.text` | no | keep |
| prim `next_char`, `word_span` | `std.text.next_grapheme`, `next_word` (whitespace words), `ui.doc.boundary` | graphemes yes, words no (ours are a browser's) | keep; check `next_char` is std's |
| probe | `ui.FakeShell`, `OutlineText`, `ui.lint_layout`, `ui.lint_contrast` | probe is built on the first two; the lints check layout and contrast, not interaction | keep; call `ui.lint_contrast` in the kit's tests |
| snap | `html` (builder, escaping), `ui.web` (live) | snap writes through `html` | keep |
| kit checkbox, switch, radio_group, menu, select, dialog, toasts, tooltip, progress, badge, empty_state, rule | `ui.kit` has each | state: yes (kit uses `CheckState`, `MenuState`, `ToastQueue`); look: no, the kit is one pixel look | keep the drawing; say in kit/README.md that the state is `ui.kit`'s |
| lib/markdown, table, term, diagram, math_fence, sqlite | `md`, `csv`, `ansi`, `mermaid`, `math.tex`, `bsqlite` | each wraps Blood's | keep |
| lib/diff.blood (a fence as a diff sheet) | `diff` | not compared (no source here) | look |
| chat list and model search | `fuzzy` | not compared; ours is substring by design | keep unless ranking is wanted |
| lib/qr, sprite, asks, sentences, paths, kinds, commits, pr_link | none | | keep |

## API, for someone from Solid, TanStack Router or shadcn

- rx: the names table in its README is right and the limits are stated first. The surprise is that
  a memo's function is given at every `get`; nothing to do about it in Blood today.
- route: `Route` as a trait over an enum with `path` and `parse` reads naturally; `History.go` with
  a guard and `hold`/`land` map to `beforeLoad` redirects. Loaders are `flow.Resource`, said so.
- kit: copy-in, as shadcn; `kit/README.md`'s program is compiled by `check.sh`.
- prim: three places to connect is more than a web developer expects; the README says why.

## Good

route's encoding and guards, snap's path safety (all six path mutants killed), rx's released slots
and changing branches, `panels_tests.blood`'s table of every message against every panel, the
tour scripts, `check.sh` as a real consumer check.

## Not checked

- No screen was looked at (by instruction): how anything looks is unverified.
- Real agents, other machines, pairing with a phone, the Keychain, a live resize.
- Blood packages that are not dependencies (`fuzzy`, `diff`, `cache`, `schedule` in detail,
  `ui.inbox`, `ui.desktop`, `git`, `time`): compared by their one-line descriptions only.
- pkg/edit and pkg/examples/tasks were not read line by line (their tests and `check.sh` pass);
  designs A.md to E.md were not checked claim by claim.
- Kit components with awkward data: read, and the kit's own tests for long words, a 280 by 240
  window, empty and dead menus and ten thousand rows pass; no new adversarial kit test was written.
- The frame comparison is one tour on one machine with both windows running at once.
