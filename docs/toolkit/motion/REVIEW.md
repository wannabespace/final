# Motion review: Final and its kit (toolkit-motion, c3de5f4)

Reviewed with review-animations (form and standards), emil-design-eng, improve-animations (audit method),
animate, remove-animations (as a question) and apple-design, carried over to Blood's `ui`.
Read only: worktree `/Users/letstri/Projects/Own/final.worktrees/toolkit-motion`. Nothing there was changed.

## How it was looked at

- A copy of c3de5f4 built in this folder (`src/`), run as hidden windows on scratch HOMEs with a stand-in
  Claude Code, `FINAL_FRAMES=shots`, driven by inject lines. Dark, light, and `FINAL_MOTION=still`.
  Figures below are read from the frames (1x shots, the frame log's times) unless marked otherwise.
- The kit's dialog, toast, tooltip, switch, progress and segments are used nowhere in the app (only the
  gallery and `pkg/examples/tasks`), and the gallery is stateless. They were watched two ways: on a
  controlled clock in a headless scene (exact alpha and place a 16 ms frame), and in a copy of the gallery
  whose states I drove (my copy only), in dark, light and still.
- Where Blood has no counterpart: there is no cubic-bezier, only springs, so "ease-out" means a
  critically damped spring from rest, which always starts soft; there is no scale transform in use, so
  "scale from 0.95 at the trigger" becomes the 4 pt rise from the trigger's side; `will-change` and
  compositor-only properties become "paint-only frames versus relayout (`spring_size`) frames"; ui
  blends in linear light, so a fade does not read the same for light-on-dark and dark-on-light.

## Findings

| # | Before (what is seen, measured) | After (exact change) | Why (principle, skill) |
|---|---|---|---|
| 1 | **Every list closing by pointer, Escape or a pick fades out as a see-through ghost in two stages.** App popovers (model list, Where, Line, settings, arrangement): `view/lists.blood:71,94,136` and kit `panel` `kit/panel.blood:19`, through `comes` `kit/motion.blood:41-43`. Frame 1 after Escape: the dithered shadow, the field's caret, the chevron and the dotted rule are gone while the panel is still at alpha 1 (dark and light; plainest in light). Then the surface goes 0.71 at 38 ms, 0.41 at 71, 0.18 at 105, 0 at 155; white text in dark lingers 0.59 at 71, 0.30 at 121, 0.09 at 188, last trace at 255 ms, with the transcript readable through it. Exit as seen (about 190 to 250 ms in dark) outlasts the entry (about 130 to 150 ms). Clicking another chip starts the old list's fade on press-down and the new one opens on release, so two lists cross-dissolve. Inside the model list, picking the Opus tile leaves "Not adjustable" fading on top of the new High segment for about 130 ms (`view/composer.blood:564-572`). | Lists, menus, selects and the popover leave **at once**: no `fade_exit` for them. Split `comes`: keep it for what may fade out (dialog), add a fade-in-only form for surfaces (or a flag) and use it in `kit/panel.blood:19` and `view/lists.blood:94`. Check whether a node removed inside a `fade_exit` box is what leaves the "Not adjustable" ghost; if so this removes it too. Layer: kit (`kit/motion.blood`), one line each in panel and the app's popover. | Exits must be shorter and quieter than entries, never longer (review-animations STANDARDS, emil-design-eng); a thing dismissed 100 times a day should not animate out (frequency table); no two-stage disappearance, no abrupt change mid-motion (apple-design); the ghost also carries the implementer's first ui limit (the shadow pops), which going at once avoids entirely. **Fault.** |
| 2 | **The 4 pt rise takes 560 ms; the fade is over by 150.** Same code: `comes` sets `enter_dy` with no curve, so the rise runs on ui's default layout spring. Controlled clock: dy -4.00 at 0, -2.94 at 64, -1.61 at 128, -1.14 at 160, -0.54 at 224, -0.24 at 288, rest at 560 ms; alpha 0.60 at 64, 0.91 at 128, 1.0 by 240. In the window: the panel is opaque and still about 2 px low at +152 ms, whole-pixel steps land at +69, +119 and +186 ms, the tile's bitmap mark and the text stay soft (on sub-pixels) until about +450 to 550 ms, and frames are asked for until +552 ms (about 35 paint frames). The settings list from the gear shows the same tail (frame differs from rest until +544 ms). The first toast's rise has it too (592 ms; `kit/toast.blood:16`), while a later toast's rise is on SWIFT (304 ms): two clocks for one move. | Put the rise on the fade's clock: in `comes` add `transition: .Curve(TICK.enter)` when not still (the layer box is Fill by Fill and never changes place, so FLIP has nothing to glide; the tooltip already does this and measured 0.92 alpha at 80 ms). That brings fade and rise to about 100 ms together and ends the frames there. If a curve on that box has a side effect, the other correct answer is no rise at all (`opens` returns 0): 4 pt is too little to carry origin by itself. Give the toast stack box the same curve as its cards. Layer: kit. | Paired properties move on one curve and one duration (review-animations); UI under 300 ms and popovers 150 to 250 (STANDARDS); text and pixels crisp at rest and at once, strongly so in a pixel style (final-ui; emil "invisible details"); frames only while something visibly moves (animation cost). **Fault.** |
| 3 | **The message just sent jumps down 46 pt in one frame when the "Starting with ..." line arrives.** Not in the diff; `view/transcript.blood:469` (`Kind.Start`, `view/started.blood`), an item put before the turn's first slot so `view/grow.blood` does not ease it. New chat, dark, light and still: the message's top is at y 65 from +37 ms, then 111 from one frame to the next at +104 ms (stand-in; a real CLI says its first line later, so the jump comes a second or more after the send, under the eye). | Keep the line's room from the send: draw the start line's row (empty or its "Starting ..." words) with the message's first frame, so nothing moves when the record lands. No motion needed. Layer: app (view). | Nothing moves that the person did not move (the project's own "nothing jumps"; apple-design spatial consistency); a layout shift under a just-finished action reads as a glitch (emil). **Fault**, older than this branch. |
| 4 | **Toasts double-expose.** `kit/toast.blood:16-17`. A new toast fades in at its final place while the older one is still leaving that place: two cards' words overlap for about 4 frames (to +60 to 100 ms), in dark and light. A toast removed from the middle: frame 1 its dot and its close mark vanish while its words stay, then the neighbour slides (46 pt, 384 ms) over the fading words; overlap seen at +118 and +197 ms. Under Reduce Motion the neighbour jumps onto the ghost at once, so the overlap is worse. Interruption itself is good: a burst of 4 at 48 ms keeps velocity, no jumps. | A new toast enters from below by its own height plus the gap on the cards' spring (it then moves in step with the room being made, never through a neighbour); a toast that others close up on leaves at once (no `fade_exit` on a card unless it is the only one). One spring (SWIFT) for the stack and the cards. Layer: kit. | Toast enters from its edge by its own size (STANDARDS: translateY(100%)); never two things in one place at once (choreography); Reduce Motion keeps fades but must not create overlap. **Fault** (kit only; the app shows no toasts). |
| 5 | **A clicked list is readable two to three frames after a key-opened one.** The fade is ui's 0.2 s spring from rest: alpha 0 on the release frame, 0.09 at 16 ms, 0.27 at 32, 0.44 at 48, 0.60 at 64. In the window the first frame with anything visible is about +19 ms at 0.18 and words read at about +36 to 52 ms. | Solved by finding 2's `.Curve(TICK.enter)` (0.20 at 16, 0.50 at 32, 0.72 at 48, 0.92 at 80). Nothing else. Layer: kit. | Nothing starts slow; an entry should show most of itself in its first frames (emil easing rules). Blood has no ease-out curve, so the shorter spring is the counterpart. **Fault, small.** |
| 6 | **The kit dialog's scrim is solid.** `kit/dialog.blood:18`: `bg: t.shadow` is opaque (pixel 000000 in dark, c1c1ba in light), so a confirmation fades the whole window to a flat colour in about 130 to 190 ms and back. Card and scrim share one curve (0.60 at 64, 0.91 at 128), no travel, frames until 336 ms both ways. | Make the scrim show the window: the kit's dither over it (the style's own way of dimming), not a solid fill. Keep the fade both ways here (nothing appears under a leaving dialog, so its ghost is harmless), on the curve of finding 2. Layer: kit. | A modal dims, it does not blank; no abrupt full-window brightness change (apple-design); context stays visible (emil). **Fault** in the kit's look more than its motion. |
| 7 | **Banners leave in two stages.** Foot banner `view/tidy.blood:33`, `kit/notice.blood:48`: in, about 100 to 170 ms, fine. Out: frame 1 the chevron and the close mark vanish, the words fade to about +250 ms. | Leave at once (same fade-in-only form as finding 1), or keep the fade only once ui fades a box's canvas marks with it. Layer: kit and one line in view. | Same as 1; rare, so small. **Fault, small.** |
| 8 | **Tokens say what the surfaces do not do.** `kit/motion.blood:22` documents SWIFT as the surfaces' enter and exit; popovers and the dialog use ui's fixed 0.2 s fade both ways and the default spring for the rise; `glides` (`:56`) always takes `tok.enter`, so no `exit` of any token is used. | After 1 and 2: say in the comments which token each helper really uses, and drop `exit` from the wording until something uses it (PANE's will, in step 1). Layer: kit. | One vocabulary, true to the code (cohesion, review-animations; improve-animations audit: tokens that lie get copied). **Fault, in the words only.** |
| 9 | **Relayout frames where paint would do.** Segments `kit/tile.blood:48,58`: segment widths differ by a point (62 against 63), which forces `spring_size` on the fill; progress `kit/form.blood:45,48` springs a width and, as the implementer said, asks for frames about 170 ms after it has arrived within half a point (160 pt: 158.4 at 200 ms, frames until about 370). Gallery frames while these move are layout and paint of 1719 nodes at about 6.5 Mc against 2.4 Mc paint-only. Nobody can feel it. | Segments: equal segment widths (the last takes the remainder as padding), then the fill only changes place and needs no `spring_size`. Progress: leave as it is unless a bar is ever shown many at once; if so, a full-width fill moved under the track's clip. Layer: kit. | Animate place, not size, where the look allows (review-animations performance tier). **Not a fault; a cheap saving.** |
| 10 | **The working line changes its words as it closes.** Seen once at a turn's end (dark): "Writing... 2s", then one frame of "Working... 0s", then gone. `view/grow.blood:116-121` draws the leaving line from the chat's state after the turn. | Draw the closing line with the words it last had, or empty. Layer: app. | An exit must not change content (apple-design). **Fault, one frame; seen once, so confirm first.** |
| 11 | **At a turn's end the folded "Ran N commands" line moves up about 22 pt** over about 80 ms as the Copy row under the earlier mid-turn text goes while the reply fades in. | Taste: keep that row's room until the turn's footer lands, or leave it. Layer: app. | Fewer things moving at once (choreography). **Taste.** |
| 12 | **Keyboard-started set pieces.** New chat's dawn: the composer travels to the middle in about 200 ms with frames until +494 ms, also on ⌘N. The first typed character of a draft opens a row in the sidebar over about 130 to 200 ms, frames until about +480 ms. | Question for the owner, not a change: on ⌘N the field about to be typed in could be in place at once and only the sun rise. Layer: app. | Keyboard actions do not animate (emil frequency table, remove-animations). The owner's standing choice; said because the principle argues against it. **Taste.** |

## Verdict

**Feel-breaking regressions.** Findings 1 and 2 are new with this branch and are on the app's most used
surfaces: before it, a list was there and gone in one frame; now it leaves as a ghost with its shadow popped
off first, and it arrives with words that sharpen half a second late. Both are a few lines in
`kit/motion.blood`. Finding 3 is older and is the largest single movement nobody asked for.

**Missed simplifications.** One fade-in-only helper replaces every exit fade but the dialog's and removes
the shadow limit, the cross-dissolve, the "Not adjustable" ghost and the banner's two stages in one go.
The rise can simply ride the fade's curve.

**Performance.** Opening a list by the pointer costs two rebuild frames (12.3 and 11.7 Mc) against one for
a key (7.6 to 12.9 Mc): a few milliseconds, not feelable. What a person can feel is finding 5 (the fade's
soft start) and what the machine pays is finding 2's 35 paint frames after the list has arrived. The two
reported ui limits: the shadow one shows (finding 1, plainly in light; not on the dialog, whose scrim hides
it); the width one does not show (finding 9).

**Interruptibility and timing.** Right throughout: five clicks 200 ms apart each answered, a press removes a
fading ghost at once; the switch (12 pt, 0.92 of the way at 64 ms, rest at 200) turns round where it is
when flipped five times 48 ms apart; segments (133 pt, rest at 248 ms; in the model list about 110 to 170 ms
as drawn, the press lighting on pointer-down) and toasts keep their velocity. Reversal closer than 190 ms
was only seen on the controlled clock, since the inject file is polled every 190 ms.

**Origin, physicality, cohesion.** Lists rise from the side of their chip and open below or above
correctly. Entry and exit do not agree (the exit has no travel and a different look), which is one more
reason for the exit to be nothing. Tooltips: 496 ms delay, TICK fade, gone in a frame, the next one within
600 ms at once and whole: exactly the rule.

**Accessibility.** `FINAL_MOTION=still`: the rise is dropped, fades are kept, the knob and fills jump, the
turn draws whole: right, and what the skills ask (keep opacity, drop movement). Only the toast's ghost
overlap gets worse there (finding 4).

**Block** on findings 1 and 2 (and 4 before the kit's toast is used anywhere); 3 should ride along.
**Approve** step 0 and step 5 as they are.

## Right, and not to be touched

- Key-opened lists there on their first frame and gone on their frame, both ways.
- Tooltip timing (delay, TICK, warm at once, leaves at once).
- Switch knob, segments' fill, progress: curve, length, interruption; label inks and track colour changing
  at once while the piece slides.
- The turn's slots (`GROW_NS` 140 ms, no overshoot), the section folding to its line in one frame and the
  rows under it easing, reply blocks coming whole and staggered, the queue card's drawer over the composer
  (about 150 to 200 ms), the question card's slide (one overlapped frame at +38 ms, in place by about
  +130 ms), the message's landing, the dock of the composer on the first send.
- The stepped marks and spinner: they are the style's medium and cost 3 to 8 Mc a frame only while a turn
  works. No principle argues strongly against them; a stepped mark is not "linear motion", it is a bitmap.
- Reduce Motion's rule and the guards in `design_tests`.
- The banner's slot that never moves; fade-in on the banner and on suspense fallbacks.

## Motion to remove

- The fade-out of lists, menus, selects and the app's popover (finding 1), of banners (7) and of a toast
  that neighbours close up on (4).
- The rise as it stands; either on the fade's clock or gone (2).
- For the owner to decide: the composer's travel on ⌘N (12).

## Motion missing and worth adding

- None that is motion. The one thing missing is room: the start line's row kept from the send (3).
- A toast's entry from below by its own height replaces its fade-in-place (4); that is a change, not an
  addition. Do not add press scales, hovers or list staggers: the one-cell press drop is at once and enough.

## Corrections to the plan's unbuilt steps

**Step 1, groups.**
- Present whole points. Finding 2 shows what a spring's tail does to bitmap marks and text; a
  `SprungRect` gives fractional rects for the whole glide and a long tail. Round the presented rect to
  whole points and land once within half a point of the target, so frames stop when the eye says it arrived.
- Do not lay a new group out as a zero-wide strip: its chat would wrap one word a line for the first
  frames. Lay its content out at the target width and clip it (as step 4 already says for the sidebar).
- PANE at 0.28 s reflows a transcript every frame. On Split Right from the key (⌘D) the plan's own rule
  (key-opened surfaces at once) and the frequency rule both argue for less: SWIFT (0.20) at most, and
  measure a long chat's frame cost before choosing; if a frame runs past the budget, land.
- A closed group gone at once with neighbours gliding: right, keep.

**Step 2, dragging.**
- The shade and the ghost must not `fade_exit` "while the new group grows through it": that is finding
  1 and 4 again (a see-through ghost over something arriving), and the shade is dither, a canvas mark, so
  its first exit frame pops. On a drop or Escape they go at once.
- The shade between zones is feedback under a moving pointer: TICK, not SWIFT, or it trails the hand.
  First shown, fade-in only, on the curve of finding 2.
- Tabs closing up by FLIP: not when the close came from the key (⌘W repeated is the high-frequency case).

**Step 4, sidebar.**
- The toggle is mostly a key. By the plan's own choice in its section 11 it should be at once from the key
  and move only from the button, or not move at all; 0.28 s of transcript reflow each toggle is the most
  expensive motion in the plan for the least meaning.
- Rows gliding when the server reorders: only while the pointer is not over the list, so a row never slides
  out from under a click. SWIFT is right.
- Section fold on ROOM with the drawer: fine; it is a size spring, so expect the frames-after-arrival tail
  and land within half a point.

**Step 6, viewer.**
- Leave it unbuilt. The viewer opening at once is a standing rule; a shared-element flight would show the
  thumbnail's pixels enlarged and then swap to the decoded ones mid-air. If it is ever built: pointer only,
  SWIFT at most, at once from Space and Enter, and closing at once.

## What I could not see

- Dialog, toast, tooltip, switch and progress in a real flow: the app uses none of them; they were seen in
  a driven copy of the gallery and on a controlled clock.
- A reversal closer than 190 ms in the window (inject polling); Retina rendering (shots are 1x); true frame
  pacing (the Mac was under load from other work, so wall times between frames are noisy; cycles and
  time-stamped states were used).
- The question card under Reduce Motion, the first launch's `replay hello`, the archive row, the suspense
  fallback's fade as pictures (`hold pending` was sent, its frames not read).
- Whether `fade_exit` rides a box's curve, and why "Not adjustable" lingers: stated as likely, not shown.
- Steps 1, 2, 4 and 6: unbuilt; judged from the plan and from what the built steps show.
- Finding 10 was seen once.
