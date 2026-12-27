# Rex: what makes it feel as it does

Subject: Rex for Mac by Superlogical. The bundle at /Applications/Rex.app says version 1.0.2; its server and
command line say 1.0.1 (api revision 31). Read on 27 Dec 2026.

Every claim below carries its kind:

- **documented**: the makers say it (site, docs, changelog, the app's own settings text, action names, a
  readable resource in the bundle).
- **named**: a name of a type or a setting readable in the bundle (`strings` output only; nothing was
  decompiled or disassembled, and no code, art, font or sound was copied). A name proves that a thing
  exists and has its own tuning; what it does is my reading of the name, so it is **inferred**.
- **inferred**: reasoned from the above, or said by third parties who did not measure.
- **measured**: timed by me from frames. **There is none.** See the next section.

## What could not be observed, and why

Nothing in Rex was measured. The owner works in the running app, and I was running inside one of its
panes. Within the limits given:

- A session of my own named qa-motion would have added a row to the sidebar the owner is looking at.
- A capture needs a window holding only my session; `client.window.new` brings a window to the front and
  takes the focus.
- A second copy of Rex under a scratch HOME shares the preferences daemon with the first, would install
  its own server, and still could not be captured while hidden.
- The makers' videos exist on their site; fetching them is a download, which needs the owner's own yes.

So no Rex session was made, no window captured, no setting read beyond a handful of scalar layout keys,
and **every duration, spring and curve of Rex's interface is unknown**. The only numbers found anywhere are
the terminal cursor trail's shader constants (below), which say nothing about panes, tabs or lists.
Every number in MOTION.md is therefore Final's own choice, taken from Blood's `motion` tokens and checked
against the motion skills' ranges, never Rex's.

To close the gap later, with the owner's yes: the owner records the screen while splitting, closing,
zooming and dragging in a spare window (or allows the makers' videos to be fetched), and the frames are
counted. Rex also has a debug switch that slows its animations (named: `slowsAnimations`,
`animationTimeScaleOverride`), which would make counting exact; it is a setting, so it is the owner's to turn.

## The ten things that matter most

1. **Structure moves, content does not.** Opening a split, closing a pane, balancing and zooming move the
   panes themselves: the old pane shrinks while the new one grows into the room, a closed pane shrinks away
   as its neighbour takes its place. Tab content is not crossfaded. (documented: "splits, tabs and
   transitions animate smoothly"; named: `structuralMotionDuration`, `paneArrivalDuration`,
   `paneMoveDuration`, `removalDuration`, `zoomTransitionDuration`, `StructuralGrowth`; the description of
   what shrinks and grows is inferred, from a third party's unmeasured account.)
2. **One style switch for all of it: Snappy, Natural, Off.** The app's own words: Snappy settles quickly
   without bouncing, Natural springs with a slight overshoot, Off moves panes and the sidebar at once. It
   governs pane motion, the active border and the sidebar. (documented)
3. **Reduce Motion is honoured, completely and visibly.** The style is forced Off while the system option is
   on, and the setting says so in place. (documented)
4. **A change in mid-flight turns round from where it is.** No queue, no snap back to the start; switching
   to Off mid-motion cuts to the end. (inferred, third party; consistent with named `MotionPlan`,
   `MotionTargetDeferral`, `pinnedDuringMotion`.)
5. **Dragging is direct and says where the thing will land.** A dragged pane becomes a small chip with its
   icon and title; a placeholder holds the gap where it will go, and the gap is held until the pane arrives;
   holding over a tab switches to it; the tab bar and sidebar scroll at their edges; dropping between tabs
   makes a tab; a tab torn off becomes a window through a morph. Divider drags are 1:1 with nothing after
   the release. (documented for the chip, spring loading, edge scroll and new-tab lane in the changelog;
   named: `PaneDragChip`, `paneDropPlaceholder`, `holdsPaneDropGapForArrival`, `PaneDragTabSpringLoader`,
   `springLoadingPulseLayer`, `InsertionIndicatorView`, `TabTearOffLayerMorph`, `dragImageScale`,
   `liftOutset`; 1:1 dividers inferred.)
6. **Focus is shown by light that travels.** The active pane's edge highlight either crossfades to the
   newly focused pane or glides there (Fade, Move, Off), inactive panes and inactive windows dim, and the
   window dims the moment another app comes forward. (documented; named: `focusIndicatorMotionDuration`,
   `departingGlow`, `SuperSplitFocusGlowLayer`.)
7. **Status is always moving a little, never a lot.** Working dots, progress pies, a needs-attention dot;
   a blocked tab bounces its icon and scrolls its message, with a repeat delay, and the badge shows even
   with that animation off. Sounds per status are optional. (documented; named: `attentionSpringAmount`,
   `attentionDuration`, `attentionRepeatDelay`, `attentionUsesReducedMotion`, `ProgressPieView`.)
8. **Small confirmations where the act was.** A shine across the selection confirms a copy; key hints and
   the toolbar are revealed briefly and go by themselves; notices come in one of six corners and edges.
   (documented; named: `SelectionPulse`, `selectionPulseSheen`, `shortcutRevealDuration`,
   `toolbarRevealShift`, `FloatingNoticeInputs`.)
9. **Nothing pops at launch and nothing flickers.** The first frame already has the sidebar, the selected
   tab and the attention dots; scrollers do not flash on output bursts; the toolbar does not flicker when it
   returns; switching tab layout repeatedly does not lag; the launch animation plays whole only once.
   (documented, changelog: each of these was a fix.)
10. **Input never waits.** Keystrokes register at once however much output streams; text reflows on the
    frame a pane changes size instead of waiting for the server; smooth cursor and smooth scrolling are
    options, off under Reduce Motion. (documented)

## By element

| Element | What Rex does | Kind | Source |
|---|---|---|---|
| Split opens | The existing pane shrinks while the new one grows into the room; text reflows on each frame | documented that it animates and reflows; the shape inferred | launch post; settings "Smooth terminal resizing"; names `paneArrivalDuration`, `SuperSplitPaneArrival`, `RewrapTransition` |
| Pane closes | It shrinks away while the neighbour grows; Undo Close for a set time | shape inferred; undo documented | names `removalDuration`, `removalFraction`; settings |
| Balance, autobalance | Dividers move to even; dragged dividers are left as they are | documented | settings "Autobalance splits" |
| Zoom a pane | The focused pane grows to the whole tab and back; also by a two-finger spread and pinch | documented; that the others shrink out is inferred | actions; names `zoomTransitionDuration`, `zoomMotionCurve`, `PanePinchZoom` |
| Float, minimise | A pane floats as a window; minimised it flies to a capsule in a corner taskbar and stays there | documented; the flight named | actions; names `FloatingWindowMorph`, `pendingCapsuleFlight`, `FloatingTaskbarSnap`, `floatingTaskbar.spring.` |
| Move pane, swap | Panes swap with a neighbour; may crossfade | documented action; crossfade named | names `BlockGroupSwapAnimation`, `crossfadeSwaps` |
| Divider drag | 1:1, nothing after release; resize by keys in steps of 5% of the split | step documented; 1:1 inferred | actions; third party |
| Tabs | Reorder by drag and by action; tear off to a window; tabs may fill the bar; a hover card after a rest; hover suppressed while dragging | documented, named | actions; changelog; names `BlockGroupReorderAnimationConfiguration`, `HoverCard`, `TabDragHoverSuppression` |
| Tab selection | The highlight travels between tabs; content does not crossfade | inferred | third party |
| Drag of a pane or tab | Chip with icon and title, lift, placeholder gap, insertion mark, spring loading, edge scroll, a ten-minute limit on a stale drag | documented and named | changelog; names in item 5; the app's string about a drag older than ten minutes |
| Sidebar | Shows and hides on a curve of its own, by key, action or swipe; the window width may be preserved; rows animate insertion with a delay fraction | documented; row animation named | settings; names `sidebarFoldCurve`, `SidebarRowAnimator`, `ListRowAnimator`, `animatesInsertion`, `insertionDelayFraction`, `ListFadeAnimator` |
| Sessions in the sidebar | Collapse and expand; a lifted row while dragged | documented action; lift named | actions; `SessionDragLiftView`, `liftedRow` |
| Active pane | Edge highlight in a colour and opacity, crossfading or gliding; inactive content and surface opacity | documented | settings |
| Window not key | Dims at once; in-flight motion finishes, no new decorative motion starts; tabs at half opacity on Windows | dim documented; the rest inferred | changelog; third party |
| Command palette | A panel over a dimmed window; a short fade at most | named; fade inferred | names `CommandPalette*`, `SpotlightDimView`; third party |
| Toolbar, pane header | Always, on hover, or hidden; revealed briefly by an action, shifting in | documented | settings; names `toolbarRevealShift`, `ToolbarHoverTracker` |
| Key hints | Shown for a moment by an action, as a toast | documented | actions; changelog |
| Notices | Six positions; dismissed by an action; time scale of their own | documented, named | settings; `noticeAnimationTimeScale`, `noticeReduceMotionOverride` |
| Tab activity | Working dots, progress pie, attention dot, message capsule that fades and scrolls, icon bounce | documented | settings; `activity-message-fade` |
| Connection state | A terminal connecting, reconnecting or failed dims and says why, with Retry; delays before a state is shown | documented; delays named | changelog; `connectingDelay`, `placeholderDelay`, `checkingRevealDelay`, `successDisplayDuration` |
| Copy | A shine across the selection | documented | settings "Play animation on copy" |
| Cursor | Glides between cells; optional trail shaders | documented | settings |
| Cursor trail numbers | Durations 0.2, 0.25, 0.3, 0.32 and 0.5 s; a spring of damping 0.9 and stiffness 9.0; ease-out families | documented (a readable shader text in the bundle); the cursor only | `Shaders.msl` |
| Scrolling | Pixel or line; scrollers appear on scroll and resize, never flash | documented | settings; changelog |
| Titles | A title that changes morphs or reveals | named | `AnimatedTitleView`, `TitleTransitionSettings`, `animatesMorph` |
| Settings | Rows disclose and stacks reveal | named | `SettingsRowDisclosureTransition`, `SettingsStackReveal` |
| Launch | A reveal overlay, whole only on first launch; the first frame is complete | documented | changelog; `LaunchRevealOverlayView`, `playsLaunchReveal` |
| Glass | Glass or Classic chrome, specular light at edges | documented | settings |
| Haptics | Patterns by region on the trackpad | named | `HapticEngine`, `HapticPattern`, `HapticRegionTracker` |
| Sound | Optional per status: blocked, error, done | documented | settings |
| Reduce Motion | Style forced Off; smooth cursor off; attention animation has a reduced form | documented | settings; `attentionUsesReducedMotion` |
| Slow motion for its makers | A time scale and a slow switch | named | `DebugAnimationSettings`, `animationTimeScaleOverride` |

## What Rex teaches, in one paragraph

Its feel is not a set of durations. It is four habits: structure is animated and content is not; one
spring family with one bounce switch drives everything structural; anything in flight is retargeted from
where it is; and every piece of motion has an Off that is honoured by the system's own preference. Around
that, the first frame is always whole, input is never queued behind motion, and status marks keep time
quietly. Final already has the last three habits (its frame log and fault files are stricter than most
apps'). What it lacks is the first: its groups, tabs, drop shade, lists and surfaces change place in one
frame. MOTION.md adds that, and only that.
