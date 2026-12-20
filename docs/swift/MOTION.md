# Motion, confetti and haptics: web → native

Step 4 of the port. Every animation, transition, confetti burst and haptic in `index.html`, what it
looks like in the Studio look, and what the native app does instead.

Where the numbers live:

- Web: the Studio motion layer (`MOTION: page rise…` and `MOTION 7 · 8 · 13`, index.html ~58777–58960),
  the Studio hero intro (~57175), `CELEBRATE` (~56361–56490), `HAPTICS` (~18107–18163), the `UI_ANIM`
  table (~14320) and the CSS.
- Native: timings and curves in `native/Engine/Sources/AppCore/Motion.swift`, the confetti in
  `Confetti.swift` (with the rules for what earns it in `Celebration`), the haptic gate in
  `HapticGate.swift`; tests in `Tests/AppCoreTests/MotionTests.swift` (numbers checked against node).
  SwiftUI side: `native/App/MotionKit.swift`, `Celebrate.swift`, `Haptics.swift`.

How the list was made: a Playwright probe hooked `Element.animate`, `animationstart` and
`transitionstart` on every tab, sheet and the log sheet in Studio, and checked whether the moving
element could be seen. A lot of the CSS belongs to the old look (the header mark, the eyes, the glyph
header) and never shows in Studio: those rows are marked **Cut**.

Status: **Done** · **Part** (built, something differs) · **Not built** · **Cut** (dead in Studio, not
ported on purpose) · **System** (iOS does it the platform way).

## Rules that apply everywhere

| Web | Native |
|---|---|
| `prefers-reduced-motion: reduce` turns motion off (`reduced()`, the CSS media blocks) | `@Environment(\.accessibilityReduceMotion)`; every modifier in MotionKit checks it and jumps to the end state. Confetti does not fall with Reduce Motion. |
| Studio clamp: `Element.animate` replaces any cubic-bezier with y > 1 by `(.2,.7,.2,1)` and caps scale at 1.06 | Curves in `Motion` are the clamped ones; `drillPopScale` peaks at 1.06 |
| Curves `cubic-bezier(a,b,c,d)` | `CubicBezier` (browser solver) → `Animation.timingCurve` / `UnitCurve.bezier` |
| Screenshot clock (`?shot=`) holds time | `MotionShots.still` (PMScreen set): everything shows its end state, except the held confetti |

## 1 · Live Studio motion (what a tester sees)

| # | What | Web | Native | Status |
|---|---|---|---|---|
| 1 | Tab tone change | body background-color 320 ms ease | `Motion.toneChange` on the band colour | Done |
| 2 | Tab band sweep | new band slides in 340 ms (.3,.7,.2,1), feather .35, direction by tab order; body::before fades 240 ms | `BandSweepLayer`: new colour layer with a feathered mask over 340 ms, direction from `Motion.sweepDirection`; the status bar strip fades to the new colour with `Motion.bandFade` (240 ms ease-out) | Done |
| 3 | Rows rise on a tab change | 300 ms, 30 ms stagger, first 5 rows staggered, from 10 px, (.2,.8,.2,1) | `.rise(i)` | Done |
| 4 | Page rise on first show | 480 ms, 40 ms stagger, from 14 px | `.rise(i)` also plays `.launchIn(.row(i))` after the launch curtain (`LaunchMotion.rowUp`, 550 ms, 240 + 60·min(i,4) ms) | Done |
| 5 | Nav dot glides | #nvDot transform .32 s | one dot, `offset` animated with `navDot` | Done |
| 6 | Nav label colour | opacity/colour .14 s | `navLabel` | Done |
| 7 | Nav pop (tfPop) | .45 s scale pop on the picked tab | `NavPop` keyframes (`navPopFrame`, clamped) | Done |
| 8 | Panel fade (panelFadeIn) | .1 s | folded into the rise | Done |
| 9 | tfUp on panel children | .24 s rise | `.rise(i)` | Done |
| 10 | Hero intro | 260 ms, 20 ms stagger, from 6 px, opacity from .4 | `.heroIntro(i)` (also on chip/segment changes) | Done |
| 11 | Hero count-ups | 800 ms (Track 600 ms) ease-out-cubic, numbers in text counted (`countUp`) | `CountUp` with `Motion.countUp(text,k)` (same regex, same commas) | Done |
| 12 | Charge gauge fills | 50 ticks, `floor(n·e)` with the 800 ms count-up | `FreshTimeline` + `gaugeTicks` | Done |
| 13 | Bars grow | scaleY 560 ms, delay 200 + i·min(18, 400/n) | `.growBar(i, of:)` on week, Build and Track bars | Done |
| 14 | Track spark and trend line draw (tcDraw, tcBand) | 700 ms (.3,.7,.2,1); chart 900 ms, dots after | Track sparks draw with `sparkDraw` (`FreshTimeline` + trim); the metric page's chart with `chartDraw`, its last dot with `chartDots` | Done |
| 15 | Sheet scrim | in .24 s ease-out, out .18 s, rgba(12,13,11,.35) + 6 px blur | `SheetScrim` (.ultraThinMaterial + .35 dim), `.scrim` transition | Done |
| 16 | Sheet panel | spring in .44 s (z .78), out .2 s (.4,0,1,1) | `Animation.sheetIn` (interpolatingSpring k≈416, c≈31.8), `.sheet` transition | Done |
| 17 | Sheet title (moTi) | .3 s rise, .14 s delay | `.sheetTitleRise()` | Done |
| 18 | Log sheet open | same spring as sheets | overlay with the `.sheet` transition (the same spring) | Done |
| 19 | Panel slide (slidePanelIn) | ±18 px, 200 ms (.2,.9,.2,1) on segment changes | `.heroIntro` replay on the change | Part |
| 20 | Settings section slide | ±44 px, 340 ms | `.sectionSlide(depth:)` | Done |
| 21 | Settings title / back pop | scale from .3, 420 ms | `pageTitlePop` timing; uses the section slide | Part |
| 22 | Collapsibles | height 260 ms; chevron rotate .15 s | `withAnimation(Motion.collapse)` on More, Weeks, Fuel more, Track idle, Devices details | Done |
| 23 | Press: buttons, rows | scale .97, opacity .82, 140 ms | `StudioPress` (`.studio`) on every former `.plain` button | Done |
| 24 | Press: pills, chips, go | transform .12 s ease to .95 | `.studioPill` | Done |
| 25 | Press: nav | .92 | `.studioNav` | Done |
| 26 | Toast | opacity 100 ms steps(2), move 120 ms steps(3) from 22 px; 1.8 s (3 s long) | `ToastPill` stepped entry; 1.8 s / 3 s / 5 s with Undo | Done: starts at the tap (`TapTracker`, `Motion.toastOffset`) |
| 27 | Log set morph | 480 ms pill → ticks | `LogSetPill` + `logMorphFrame` | Done |
| 28 | Tick draws | 120 ms, 90 ms delay | `logTickDraw` | Done |
| 29 | Set row clip / sticks (s2-sticks) | height .28 s (.2,.7,.2,1) | `StickMark` | Done |
| 30 | Set circle fills | 320 ms | `rowTick` scale from 0 | Done |
| 31 | Drill row pop | 380 ms .82 → 1.06 @55% → 1 | `.popWhen` with `drillPopScale` | Done |
| 32 | Drill strike line | width 300 ms (.4,.9,.3,1) | `.popWhen` only | Part |
| 33 | Rest overlay | waits 320 ms, rises 24 px over 260 ms ease-out | inserted after `restWaitMs`, `restIn` | Done |
| 34 | Rest ring ticks | opacity .25 s per tick | `.animation(.easeInOut(0.25))` per tick | Done |
| 35 | Log timer dot (stTw) | 2.4 s breath | `BreathingDot` | Done |
| 36 | Lift summary (lf-sum) | slide .4 s; bars lfgrow .6 s; auto bar 4.5 s linear | `liftSummaryIn`, `grown` bars, auto bar | Done |
| 37 | Check-in streak card | 520 ms linear swell; number pops 520 ms after 200 ms; save after 950 ms | keyframes in `CheckInView`, `streakSaveMs` | Done |
| 38 | Session done page: slide 400 ms, h2 hop 1.7 s, rows rise 480 ms, PR shake 520 ms (prLineIn, psGrow), banner confetti | `SessionDoneView` | Done |
| 39 | Launch curtain and launch-in (tfWash, tfUp .55 s, nav .5 s, tfLines, tfShim) | the contour lines redrawn on the same beats, then the lockup leaves and the ink fades | **Differs on purpose**: "uptempo", below; then `.launchIn(.wash/.row/.nav/.lines)` as the web | Done |
| 40 | Mood marks on caps (stblink, stbob, stpop, stsleep) | small loops on `.cap::before` | — | Not built |
| 41 | Mind timer bar | width .5 s linear | bar follows the clock | Done |
| 42 | Flow bar (s2-flow) | width .25 s linear | — | Not built |
| 43 | Contours (stContourIn, stContourBreath, stDotBreath) | draw-in and breath | `ContourLayer`: draw-in per level (1100 ms, 55 ms stagger), breath, amp from Charge; `ContourScroll` moves the root layer at half a tab's scroll, a flick adding up to 60 pt that settles by 0.9 a frame (iOS 18+); the tab swipe drifts it 0.22 of the drag | Done |
| 44 | Overscroll bounce | main transform 480 ms (.2,1.4,.4,1) | ScrollView bounce | System |
| 45 | Pull to sync pill | opacity/translate by finger | system refresh control | System |
| 46 | Card in (cardIn) | .rec-card .3 s | `.rise(i)` | Done |
| 47 | Skeleton rows (shimmer, skeletonPulse) | loading shimmer | native loads before the screen draws | Cut |
| 48 | Disclaimer overlay | fade | first-run sheet uses the sheet motion | Done |
| 49 | Bar tap label | tooltip fade | `.barTip` (BarTip.swift): 150 ms fade, tick, gone after 2.6 s; Build hero, Fuel and Recover week bars | Done |

## 1a · The launch curtain, "uptempo" (the web plays the same beats, without the ticks, wipe or hold)

The beat quickening. Numbers in `LaunchMotion` and `CurtainClock` (AppCore, `LaunchMotionTests`);
drawn by `LaunchCurtain` (native/App). Frames and a film: `docs/swift/screens/curtain-sheet.png`,
`docs/swift/screens/curtain/launch.mp4` and `launch.gif` (CI job `curtain`, on `[curtain]` or `[shots]`,
holds a frame every 30 ms; `tools/curtain-sheet.py --film` makes the sheet and the film from them).

| ms | What |
|---|---|
| 0 | The launch image's picture: the contour mark over UPTEMPO, cream on ink, every line drawn, same size and place, so the hand-off from the system launch screen doesn't show (why the lines are redrawn rather than drawn in from nothing: LaunchMotion's header) |
| 140, 380, 560, 695 | The inner ring, the middle ring, the outer arc, the top arc, each redrawn: a gap 42 % of the line opens at its start, runs along it (0.45,0,0.55,1) and closes at its end, lasting until the next beat. Gaps 240, 180, 135, 100 ms: each ¾ of the last. A light impact on each, at 0.5, 0.62, 0.74, 0.87 intensity (Settings › Haptics) |
| 795 | The fifth beat (tick at 1.0): the lockup leaves 20° above the horizontal, 1.6 screen widths in 320 ms, ease-in (0.6,0,0.9,0.55), growing 12 %; the rightmost piece first, U 50 ms later (letters 10 ms behind, fading over the first 45 % of their move) |
| 865 | The ink opens over 400 ms (0.65,0,0.3,1): its edge leans 15°, a 14 pt volt band leading, behind the lockup. `launchToken` ticks: the band, the lines, the rows and the tab bar rise in (the launch-in) |
| 1275 | Gone |

- Slow launch: the curtain's clock counts a late frame as at most 50 ms, so a hitch pauses the beat
  instead of jumping it. The exit waits until 6 frames in a row came on time; until then the lines
  pulse in turn, inner to outer (35 % thicker, a 720 ms cycle) and the exit goes at a cycle's end, after 4 cycles at most.
  Gone after 8 s whatever happens. Nothing waits for it: the data and the import are underneath.
- It takes touches only while the lockup is on its beats: from the exit, after a skip and through the
  Reduce Motion fade every touch goes to the app, and once done it leaves the view tree.
- A touch skips it (160 ms fade). Reduce Motion: the picture holds 200 ms, then cross-fades over
  300 ms. It plays once per cold start (not when the app comes back from the background).
- Screenshots: `-PMScreen launch` holds frame 0 (the `launch` shot); add `-PMCurtainMs n` for frame n.

## 2 · CSS keyframes (50)

| Keyframes | Where | Status |
|---|---|---|
| tfPop | nav pick | Done (row 7) |
| tfUp | panel children, launch | Done as the rise (row 9); launch part not built |
| panelFadeIn | panels | Done (row 8) |
| moTi | sheet titles | Done (row 17) |
| lfgrow | lift summary bars | Done (row 36) |
| lfroll | set ticks roll | Done (row 29) |
| stTw | log timer dot, banner dots | Done (row 35) |
| cardIn | rec cards | Done (row 46) |
| rowFilled | filled set row | Done (row 30) |
| s2sfall | check-in streak confetti | Done as the confetti rain on streak milestones |
| tfWash, tfLines, tfShim | launch-in | Done (row 39) |
| prLineIn, psGrow, s2fall, s2ripple | Session done page and banner | Done (row 38) |
| tcBand, tcDraw | Track trend chart | Done (row 14) |
| stblink, stbob, stpop, stsleep | mood marks | Not built (row 40) |
| stContourIn, stContourBreath, stDotBreath, stLogoWave | contours, logo | Done (row 43) |
| weekScorePop, skgNear, staleBreath, blcTick, panelSnap | old week score, gauge, stale data, block tick, snap | Cut |
| shimmer, skeletonPulse | skeleton rows | Cut |
| glyphIrisA–E (5) | old glyph header | Cut |
| eyeZ, eyeZcorner, toastNod, toastShake | the eyes mark | Cut |
| headerScorePulse, colophonBlink, flashInvert | old header and colophon | Cut |
| fieldDriftL, fieldDriftR | old background field | Cut |
| bannerSlideIn | update banner | Cut (TestFlight updates natively) |
| s2sway | pins, piñata | Cut |

Count: 17 done, 6 part, 4 not built (mood marks, row 40), 23 cut.

## 3 · CSS transitions (87 declarations)

Grouped, since many repeat a rule for another selector:

| Group | Declarations | Status |
|---|---|---|
| Studio tone and band (body, ::before, --mark-shell) | 4 | Done (rows 1–2) |
| Sheets: scrim, panel in/out, lf-scrim, s3 sheets, disclaimer | 13 | Done (rows 15–17) |
| Presses (buttons, pills, subj dots, checkboxes, nav colour) | 9 | Done (rows 23–25) |
| Toast (+ reduced motion rule) | 2 | Done (row 26) |
| Log sheet: sticks, ticks, st-ok, phase keys, drill strike, set rows | 10 | Done, strike Part |
| Rest ring ticks, st-line ticks, st-dots | 3 | Done (row 34) |
| Lift summary, auto bar, undo bar | 3 | Done (row 36) |
| Mind bar, flow bar | 2 | 1 done, 1 not built |
| Chevrons and collapsibles | 4 | Done (row 22) |
| Overscroll main, pull pill, bar tip | 4 | System / not built |
| Eyes, header brand, header hairline, tab-seg underline, logFab hold, gauge-wrap, week lanes, ic img, ui-* table rows | 25 | Cut (old look) |
| `transition:none` resets and comments | 8 | n/a |

## 4 · The UI_ANIM table (57 rows)

`UI_ANIM` (index.html ~14320) is the old look's motion switchboard (ui-tabIndicator, ui-headerHairline,
ui-pressDepth and so on). In Studio the rows that still matter are the ones above (presses, sheets,
toast, rise); the rest drive elements Studio hides. None are ported as switches: native has one look.

## 5 · Confetti

| | Web | Native |
|---|---|---|
| Rain | `celebrate()`: 40 pieces (8–60), size 7 + r·8 px, every 3rd round, others 1.6× tall with 2 px corners | `Confetti.rain(count:seed:colours:)`, same maths |
| Colours | tone #FF5C8A, #FFC24D, ink (#111 White / #EFEDE8 Black), #FF3E9E, #C8F031 | `Confetti.colours(tone:ink:)` |
| Fall | 1300 + r·900 ms, delay r·380, drift ±45 px, spin ±(240 + r·420)°, keys at 0/.5/.85/1, opacity 0 at the end, cubic-bezier(.4,.1,.75,.9) | `Confetti.frame(piece, atMs:, height:)`, drawn by `ConfettiRain` (Canvas in a TimelineView), gone after `lastMs` |
| Seed | Park–Miller from `Date.now()` | `Confetti.Random`, seeded from the clock; tests match the web piece by piece |
| Reduce Motion | no rain | no rain |
| What earns it (`celebrateOnce`, stored as `celebrated:<key>`) | new best `pr:<day>:<lift>`, week done `week:<monday>`, fuel target `fuel:<day>`, streak milestones `streak:<n>` (7, 14, 30, 50, 100, 200, 365), green Charge `morning-green:<day>`, skill level, goal reached | all but skill level (no native skill advance yet); goal reached via `checkGoals` |
| Session done banner | 18 pieces, white/#151515/#FFC24D/#FF3E9E, seed 41, endless s2fall | `Confetti.bannerPieces` / `bannerFrame`, drawn on `SessionDoneView` |
| Tick bits (s2-bit, s3bit) | `display:none` in Studio | Cut |

Shots: `confetti` (600 ms in) and `confettilate` (1300 ms) on both runs.

## 6 · Haptics

The web's `haptic(kind)` goes through Capacitor Haptics. Native uses UIKit feedback generators, through
the same gate (`HapticGate`: a press within 120 ms of the last buzz is dropped; the same notice within
400 ms is dropped). Settings › Haptics off (`settings:haptics = "off"`) silences both.

| Kind | Capacitor | Native |
|---|---|---|
| tap | `impact({style: Light})` | `UIImpactFeedbackGenerator(.light)` |
| tick | `selectionChanged()` | `UISelectionFeedbackGenerator` |
| thud | `impact({style: Medium})` | `UIImpactFeedbackGenerator(.medium)` |
| success / warning / error | `notification({type})` | `UINotificationFeedbackGenerator` |

Call sites (24: 23 `haptic()` calls plus the one inside `showToast`):

| Where | Kind | Native | Status |
|---|---|---|---|
| Any button or clickable (global click handler, 2 calls) | tap | `StudioPress` buzzes on a completed press only (a tap gesture beside the press style) | Done |
| Checkbox, radio, switch, role=tab, select (global handler and change, 2 calls) | tick | `.studioTick` / `.studioNav` | Done |
| Every toast | success / error | `ToastPill` on appear | Done |
| `celebrate()` | success | `AppModel.celebrate` | Done |
| Session done page | success | `SessionDoneView` on appear | Done |
| Mind timer ends by itself | thud | `MindTimerView.finish` | Done |
| Bar tap label | tick | — | Not built |
| Hold to log (start hold), log strip hold | thud ×2 | no hold gesture natively | Not built |
| Confirm hold | thud | no hold confirm natively | Not built |
| Pull to sync | thud | system refresh | System |
| Week board hold, block editor grab, drag over a lane | thud ×2, tick | no drag board natively | Not built |
| Swipe between tabs: crossing, commit, tab via swipe | tick ×3 | `RootView.tabSwipe` (`TabSwipe`): tick at the line, on commit | Done |
| Wheel rows (two pickers) | tick ×2 | system pickers tick on their own | System |
| Disclaimer OK | tick | button press | Done |
| Contour redraw on a tab change | tick | `ContourLayer` on a seed change | Done |
| Haptics switched on | thud | Settings › Display › Appearance › Haptics | Done |

## Totals

| Kind | Done | Part | Not built | Cut / System |
|---|---|---|---|---|
| Live Studio motion (49 rows) | 41 | 3 | 2 | 2 system, 1 cut |
| Keyframes (50) | 19 | 4 | 4 | 23 cut |
| Haptic call sites (24) | 14 | 0 | 7 | 3 system |
| Confetti (rain, rules, banner) | rain, banner, 7 of 7 rules | | | tick bits cut |

What is left: mood marks and the flow bar (rows 40, 42), and the hold and drag gestures (hold to log, confirm hold, week board) with
their thuds.
