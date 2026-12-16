# v340 exercise figures: review

Item 11: draw figures for the moves that still had none. Before drawing, extend the figure system so it can show twisting and side-on movement. Every figure below was rendered with Playwright at deviceScaleFactor 2 and looked at, in White and in Studio Black. Figures that could not be made to read correctly were left blank on purpose, because a wrong figure is worse than none.

## Counts (measured with `PM.idFor(name)` on the live page, before = v.339 HEAD)

| | before: has a figure | before: none | after: has a figure | after: none |
|---|---|---|---|---|
| EXERCISE_LIBRARY (254) | 145 | 109 | **230** | **24** |
| Mobility-routine names (142) | 94 | 48 | 123 | **19** |
| Conditioning movement names (23) | 13 | 10 | 22 | **1** |
| Every string literal in the app that resolves to a figure | 930 | | **1317** | |

85 library exercises gained a figure. Library ids with their own `MAP` entry went from 121 to 206.

## How twisting and side-on movement work: the R3 rig

The existing rigs (side `P`, floor `F`, front `FR`) are flat. Each one bends joints within a single plane, so none of them can show a trunk turning on planted feet, an arm rotating about its own length, or a body seen at three-quarters. R3 is a small 3D rig added next to them. It feeds the same silhouette and halftone pipeline, so it looks like the existing figures.

* **The body is built in 3D.** x is forward, y is up, z is the body's right. Hips, trunk (lower and upper), neck and head are chained from angles. Legs and arms are set either by angles or by IK targets (`ik3`), and the knee and elbow pole direction can be chosen. Feet stay planted through IK, so the trunk can turn over fixed feet.
* **Twist fields.**
  * `tw`: trunk rotation on the hips, about the spine. `tw2`: extra twist in the upper trunk.
  * `py`: pelvis yaw.
  * `lXr`: thigh rotation about its own length, for hip IR/ER, clamshells and 90/90.
  * `aXr`: upper-arm rotation, for shoulder ER/IR.
  * `tb`: trunk side-bend.
* **Whole-body orientation.** `gy` turns the whole body (yaw), `gp` tips it forward (90 = prone), `gr` rolls it onto its side. So the same rig draws standing, prone, supine, side-lying and inverted bodies.
* **View.** `v` rotates the finished body for the camera: 0 = side-on facing right, 90 = facing the viewer, values in between are three-quarter views. The body is then flattened to the usual 240x270 frame.
* **Grounding.** After rotating, the lowest point is set on the floor line (y 268), unless the pose sets `gnd:0` (hanging or supported) or `air` (jumping).
* **Near and far limbs.** A leg counts as far if its depth is behind the hips; an arm, if behind the shoulders. Far limbs go in a lighter halftone layer behind the body. That layer is clipped to its own outline and masked wherever the near body covers it, so a limb behind the torso never shows through it. The same layer works in White and Studio Black because it uses the card colour token.
* **Muscle zones.** R3 has its own `zone3`, placed on the 3D joints, so the red highlight follows the twist.

Smaller additions to the flat rigs and the equipment set:

* Floor rig: `sx/sy` anchors the shoulder and places the hips from it, for levers, planche, handstand and dragon flag. `lg` sets both legs straight at an angle.
* Side rig: `hb` moves the head back.
* `mix()` now only interpolates numbers, so passing strings or arrays through R3 is safe.
* New equipment drawings: sled, sled with harness, jump rope, battle ropes, hurdle, landmine, bands (overhead, side, foot, knee, ankle), cable to ankle, rower, ski erg, sandbag, rotating dumbbell, slider.

## Drawn (88 archetypes, 85 library exercises plus mobility and conditioning names)

* **Runs and conditioning:** sprint acceleration (and hill sprint), flying sprint, resisted sprint (harness sled), sled push, sled drag, sandbag/bear-hug carry, overhead carry (three-quarter view), heel walk, bounding, single-leg bound, lateral bound, lateral hop-and-stick, mountain climber, jump rope, battle ropes, rower, ski erg, shadow boxing (R3, trunk twists over planted feet).
* **Jumps and landings:** broad jump (and triple broad), depth jump, depth drop, single-leg drop landing, single-leg box jump, hurdle hop, incline plyo push-up.
* **Olympic lifts:** power snatch, hang power snatch, dumbbell snatch, kettlebell snatch.
* **Skills:** handstand push-up, planche, front lever, back lever, muscle-up, one-arm pull-up, L-sit, dragon flag, hollow body rock, bench dip, bodyweight skullcrusher, sliding leg curl.
* **Strength and isolation:** concentration curl, reverse hyper, weighted decline sit-up, cable kickback, hip abduction, hip adduction (machine, band, cable), lateral step-up, landmine rotation (R3), half-kneeling cable lift (R3), hip airplane (R3), tibialis raise (and weighted), donkey calf raise, single-leg decline squat, single-leg balance, multidirectional reach, seated knee lift, cable and standing hip flexion and fast march (knee lift), supine resisted march, lateral band walk, Sorensen hold, plate pinch (carry), hangboard hang (hang).
* **Neck:** lying neck extension, lying neck flexion, 4-way / gentle neck isometric (hand pressing on the forehead).
* **Rotation (R3):**
  * shoulder: band and cable external rotation, band internal rotation, 90/90 external rotation, side-lying external rotation;
  * hip: cable and seated hip IR/ER, supported 90/90 transitions, clamshell (and side-lying clamshell).
* **Mobility:** butterfly, pancake lift, standing hip CARs, hollow-body leg lower, wall calf stretch (straight and bent knee), terminal knee extension, thoracic rotation, band dislocates.
* **Band and forearm:** band pushdown, band curl, self-resisted curl, pronation/supination (resisted and dumbbell), eccentric wrist extension.

`NAME_FIX` entries were added so that mobility and conditioning names that already have a figure reach the right one: wall-sit, downward-dog heel walk, single-leg balance reach, split-squat descent, Cossack, wide-stance lateral rock, shoulder lift-off, serratus wall press, scapular shrug, wrist holds and loaded pike.

## Left out on purpose (no figure rather than a wrong one)

| Exercise(s) | Why |
|---|---|
| Change-of-direction sprint, Pro-agility shuttle (5-10-5) | Tried twice. The plant-and-cut reads as a fall or a lunge when it ping-pongs, and the direction change can't show in one place. |
| Step-behind rotational throw | The feet step across; a ping-pong animation turns that into a shuffle. |
| Side-lying adduction (and the mobility hold) | Tried. The bottom leg lifting looks the same as top-leg abduction at card size. |
| Ankle eversion/inversion family (band, cable, light band, resisted: 6 items) | The foot turns about the shin's long axis. In a side view nothing moves; in a front view the foot is 6 px wide. |
| Loaded / seated band dorsiflexion | Ankle-only movement too small to read. Tibialis raise covers the standing version. |
| Short-foot (and resisted), toe spread, towel toe curl | Intrinsic foot muscles. Nothing visible moves. |
| Chin tuck | About 6 px of head travel. It reads as a static stander. |
| Gentle neck extension isometric, gentle lateral neck isometric | The hand has to be behind or beside the head. The rig's arm can't get there without crossing the head, so it read as a plain standing figure. |
| Prone active hip internal rotation | The shin swing is only visible when looking along the body. |
| Cable serratus punch | The protraction is a few pixels at card size. |
| Bench throw, wrist roller, isometric towel curl | No pose drawn yet (bench-press release, rolling forearms, static towel hold); left for later. |
| Bike (conditioning) | Needs a bike drawing, and a pedal circle can't ping-pong. |
| Mobility: ankle circles, wrist circles, banded ankle distraction, supported knee flexion rock, figure-4, open book, foam roll chest, supine/loaded chest opener, prayer stretch, 90/90 / adductor / wrist lift-offs, bridge preparation, weighted extension hold, loaded shoulder flexion, slow ring fly | Circles can't ping-pong. Foam rolling and distraction are equipment-led. The others are holds or lift-offs of a few pixels. "Open book" is left blank because a half-turned figure on its side reads as a fall. |

## Caveats on drawn figures

* Neck nods are small but readable, with the red zone on the neck.
* In the handstand push-up the arms overlap the torso; that is how a handstand looks from the side.
* The hollow rock is drawn as a banana shape that rocks.
* The sandbag carry holds the bag at chest height, so it reads as a bear-hug carry.

## Regressions checked

Every string literal in the app was run through `idFor` before and after. No string lost its figure. Four changed to a better pose:

* a thoracic-rotation prose line now goes to `d_tspine_rot`;
* the two combination warm-ups ("band curls + arm circles", "band pushdowns + arm circles") now go to `curl_b` and `pushdown_b`;
* "overhead reach and thoracic rotation" now goes to the thoracic rotation.

Loose matches that would have been wrong are pinned in `NAME_FIX`: "wall-sit" contains "l-sit", "downward dog heel walk" would have hit the heel walk, "single-leg balance reach" would have hit the balance pose, "Jefferson curl / loaded pike", and "cat-cow and open book".

## Tests

`tools/engine-tests.mjs`, the v340 block. 295/295 pass.

* `figures.v340_new_figures_draw`: every new library id has a figure and renders.
* `figures.r3_renders_without_errors`: at least 25 R3 poses render with no NaN or undefined.
* `figures.r3_far_limbs_drawn_behind`
* `figures.r3_trunk_twists_on_planted_feet`: the shoulders rotate in depth while the feet stay fixed.
* `figures.r3_arm_rotates_about_its_length`: external rotation keeps the elbow fixed while the hand moves.
* `figures.r3_limbs_not_stretched`
* `figures.r3_nothing_below_the_floor`
* `figures.v340_names_map_to_their_pose`
* `figures.v340_still_no_figure_rather_than_wrong`

## Files

* `contact-sheet01.jpg` … `contact-sheet09.jpg`: White. Five frames (k = 0, .25, .5, .75, 1) per figure, captioned id · archetype · name. 01 = sprints, carries, bounds. 02 = conditioning and jumps. 03 = plyos, snatches, skills. 04 = skills and isolation. 05 = isolation and balance. 06 = hips, neck, shoulder rotation. 07 = hip rotation and mobility. 08 = mobility, band and forearm, aliases. 09 = library aliases that reuse a pose under their own name.
* `contact-sheetNN-black.jpg`: the same sheets in Studio Black.
* `phone-white.jpg`, `phone-black.jpg`: eight R3 and new figures at log-card size (the `.lf-hero` slot) at k = .7.

Note: sheets 01–08 still list a few ids that are deliberately blank (change of direction, pro-agility, side-lying adduction, chin tuck in the first renders). Their cells are empty, which is the intended result.
