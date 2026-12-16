# Exercise figure review (v337)

Every figure the app can draw was rendered at the start, middle and end of its motion and checked against how the movement is really done. The checks covered body position, which joints move, range of motion, one leg or two, implement path, view and the red working muscle. A second pass measured the rig itself. It flagged limbs stretched past their length, feet that slid or floated when they should stay planted, and poses that did not move.

- `contact-sheet01..09.jpg`: every figure after the fixes. Each cell shows the library id, the pose it uses, the name and area, and the start, middle and end frames.
- `before-sheet01..08.jpg`: the same figures before the fixes.
- `fixes-1..3.jpg`: five-frame strips of the main fixes.
- `fixes-4.jpg`: part 4, the moves that had been left with no figure, now drawn. Each row shows the figure before the review (since removed) beside the new pose, at the start, middle and end.

## Counts

| | |
|---|---|
| Library exercises checked (all 254) | 254 |
| Library exercises with a figure | 136 before, 134 after the review, 144 after part 4 |
| Drill and stretch poses (`d_` figures) checked | 53 before, 62 after the review (9 new), 82 after part 4 (20 more) |
| Drill, warm-up and plan names in the app that resolve to a figure | 843 checked, 812 after the review; part 4 adds 72 names (a scan of every name in the app: 738 with a figure before, 810 after) |
| Library exercises given a different figure (new or corrected pose) | 18, and 1 in part 4 (Side Plank, on the forearm: its hand used to go through the floor) |
| Library exercises with the figure removed | 2 in the review (Seated Box Jump, Short-lever side plank), both restored in part 4 |
| Drill or warm-up names given a different figure | 118 |
| Drill or warm-up names with the figure removed | 45 in the review; part 4 draws all but a few of them (see below) |
| Existing poses fixed for motion quality (static, sliding feet, stretched limbs) | 29 |
| Library exercises still without a figure | 120 after the review, 110 after part 4 |

The 110 exercises still without a figure are mainly calisthenics skills (planche, levers, muscle-up, handstand push-up), sprints and bounds, the step-behind rotational throw, and ankle, foot and neck isometrics. Clamshells, hip rotations and side-lying adduction are also in this group (wrist curls, crunches, the woodchop and the rotational throw now have figures). The rig cannot draw them truthfully from one side or the front, so they still show no figure. The rule is unchanged: better no figure than a wrong one.

## How figures were assigned, and where it went wrong

`idFor(name)` first asked the library's loose name match (`guessTagsFromLibrary`, which picks the longest alias contained in the name). Only if that failed did it try the drill rules. Most of the wrong figures came from that loose match. "Jefferson curl" contains "curl" and was drawn as a barbell curl. "Active straight-leg raise" contains "leg raise" and was drawn hanging from a bar. "seated weighted calf raise" was drawn standing. A gymnastic "Bridge" was drawn as a glute bridge.

A `NAME_FIX` table is now checked first. It maps a name pattern to the right figure, or to `null` (no figure) where the rig cannot draw the move truthfully.

## Changes

| Exercise / name | Problem | Fix |
|---|---|---|
| Walking lunge, split squats, lunge drills | Rear foot started in mid-air and slid about 57px to the floor as the figure lowered | New planted-foot IK for the second leg (`rax/ray`). The rear foot stays put and the hip drops mostly straight down |
| Bulgarian split squat | Drawn as a floor lunge | New `bss` pose: rear foot on a bench, toe pointing back |
| Box squat | No box | New `sq_box` pose: the hips land on a box |
| Step-up | One leg only, so it read as a squat on the box | Trailing foot starts on the floor and comes up beside |
| Power clean, hang clean | Drawn as a high pull (no catch) | New `clean` and `hclean` poses: pull from the floor or the hang into a front-rack quarter squat |
| Push press, push jerk | Drawn as a strict press | New `push_press` pose: dip and drive into lockout |
| Tuck jump | Plain jump, no tuck | New `tuck` pose: knees drive up in the air |
| Medicine ball overhead throw (soccer throw) | Drawn as a backward scoop toss from a squat | New `ohthrow` pose: ball from behind the head, released forward |
| Single-leg calf raise | Both feet down | New `calf_1` pose: free leg bent behind |
| Bent-knee calf raise / heel drop | Straight knees | New `calf_bent` pose |
| Pogos | Deep squat jump | New `pogo` pose: stiff-legged ankle hops. `pogo1` is the single-leg version |
| Spanish squat | A wall was drawn (it is a band move) | New `spanish` pose, no wall |
| Cossack squat | Shared the lateral lunge pose | New `cossack` pose: deeper, to one side |
| Lateral lunge | Static: the start pose had no stance, so every frame was the end pose | Wide stance with both feet planted; the hip shifts and drops over one knee |
| Superman | Drawn as a prone press-up (cobra) | New `superman` pose: arms and legs lift off the floor |
| Push-up plus, scapular push-up | Drawn as a full push-up | New `scap_push` pose: arms stay straight and the shoulder blades move |
| Pike push-up | Drawn as a downward dog with calves in red | New `pike_push` pose: head lowers between the hands, shoulders and triceps in red |
| Lying / prone leg curl | Drawn as the seated machine | New `prone_curl` pose: face down on a bench, the shin swings about the knee |
| Scapular pull-up | Full pull-up | Uses the dead-hang pose (small lift, arms straight) |
| Active straight-leg raise | Hanging leg raise | Supine leg raise (`ham_sup`) |
| Seated weighted calf raise | Standing calf raise | Seated calf raise |
| Overhead extension (no "cable") | Lying skull crusher | Overhead dumbbell extension |
| Med ball slam | Scoop throw | Overhead slam |
| Band reverse fly | Bent-over dumbbell fly | Band pull-apart |
| Overhead press (dumbbell) | Barbell | Dumbbell shoulder press |
| RDL / single-leg RDL, "bodyweight" or "pattern" | Barbell or dumbbell drawn | Bodyweight hinge drills |
| Walking lunge with twist, reach or rotation, FIFA 11+ lunge, lunge stretch | Dumbbells drawn | Bodyweight lunge |
| Single-leg bridge, bridge march | Two-leg bridge | Single-leg bridge |
| Overhead reach, arm circles (drill) | Static: the start had no hand point, so the arm stayed overhead | Arm now raises from the side to overhead |
| Dip | Feet touched the floor at the bottom (read as kneeling) | Raised. Legs hang clear, slightly bent |
| Hanging leg raise | Body dropped away from the bar (arms stretched about 50px) | Shoulders stay under the bar as the legs rise |
| Hip thrust | Arms stretched to reach the bar | Hands on the bar at the hips |
| Nordic curl | Arms stretched to the floor | Hands reach toward the floor |
| Knee-to-wall, doorway pec stretch | Arm stretched to the wall | Hand on the wall at reachable height |
| Child's pose / adductor rock-back | Feet slid, hands slid forward, knee dipped below the floor mid-rock | Hip now swings about a fixed knee (`ta`). Knees, feet and hands stay put |
| Wrist rock | Feet slid | Feet planted |
| Inchworm | Feet slid back 70px. Stood on its toes at the start | Feet stay; hands walk out. Flat feet at the start |
| Cat-cow | Arms stretched | Shoulders stay over the hands; the head and neck lead |
| Leg extension, leg curl (seated), seated knee extension | Foot travelled on a straight line, so the knee shifted mid-rep | Shin swings about a fixed knee (`sa`) |
| Squat jump, box jump, press, overhead extension, pullover, slam, ball throw | Forearm stretched 5 to 15px at full reach | Reach brought within arm length |

## Part 4: the moves left with no figure, now drawn

The review had removed these figures because the rig could not draw them truthfully. Part 4 adds to the rig and draws each one. Every pose was rendered at the start, middle and end and checked against the real movement (`fixes-4.jpg`).

| Exercise / name | Was | Now (pose) |
|---|---|---|
| Step-down (drill), weighted step-down | Stood beside the box, then no figure | `stepdown`, `stepdown_w`: the standing foot stays planted on the box while the knee bends; the free foot lowers in front of the box to tap the floor and comes back up |
| Jefferson curl (bodyweight / progression) | Barbell curl, then no figure | `jcurl`, `jcurl_w` (light plate): standing on a box, legs straight, the spine rolls down in two halves (lower then upper back), head last, hips shift back |
| McGill curl-up | Barbell curl, then no figure | `mcgill`: lying, one knee bent, hands under the lower back; only the head and shoulders lift a little |
| Wrist curl, reverse wrist curl (library) | No figure | `wrist_curl`, `rev_wrist`: seated, forearm on the thigh, the hand flexes (or extends) at the wrist with a dumbbell |
| Full-ROM assisted curl | Barbell curl, then no figure | The Nordic curl (it is a step of the Nordic progression) |
| Bridge (gymnastic), floor bridge, backbend | Glute bridge, then no figure | `backbend`: from lying with the hands by the ears, the hips and then the chest press up into an arch; hands and feet stay planted |
| Crab walk to bridge, crab position | Glute bridge, then no figure | `crab`: hands behind, feet in front, the hips press up to a table top |
| World's greatest stretch, Spiderman lunge | Dumbbell lunge, then no figure | `wgs`: low lunge, rear leg long; the near arm reaches down inside the foot, the elbow drops, then the arm reaches to the ceiling |
| Woodchop (library `cable_woodchop`), low-to-high woodchop | Hip hinge, then no figure | `chop` / `chop_up`, front view: both hands on one cable handle travel diagonally across the body from the high (or low) pulley; feet planted |
| Foam roll glutes, hip flexors, quads | Half-kneeling stretch, then no figure | `roll_glute` (sitting on the roller, ankle over knee, hands behind), `roll_hip` and `roll_quad` (face down on the forearms, roller under the hip or the thigh) |
| Lateral leg swings | Front-to-back swing, then no figure | `lat_swing`, front view: one hand on a support, the free leg swings out to the side and across the standing leg |
| Standing side-bend stretch | Arm raise, then no figure | `side_str`, front view: one arm overhead, the trunk bends to the side |
| Wall push-up plus, incline push-up plus | Floor push-up, then no figure | `wall_plus`, `incl_plus`: hands on the wall or bench, arms straight; the upper back rounds as the shoulder blades protract |
| Short-lever / bent-knee side plank (library `ref_short_lever_side_plank`, restored) | Full side plank, then no figure | `short_plank`: on the forearm with the knees bent; the hips lift from the floor; knee and elbow stay put |
| Side plank with the top leg on a bench, Copenhagen plank / adduction | Full side plank, then no figure | `copen` (library `ref_copenhagen_adduction`): top leg on a bench, on the forearm; the hips lift and the bottom leg rises to the bench |
| Side Plank (library) | Straight arm; the hand went through the floor as the hips moved | On the forearm, hips lift from a sag; the elbow stays on the floor |
| Seated box jump (library, restored) | Started standing, then no figure | `seat_bjump`: seated on a low box, jumps and lands on a box in front (start, flight and landing as three keys) |
| Reverse pec deck | Bent-over dumbbell fly, then no figure | `pec_rev`, front view, seated: the arms start forward (seen end on) and sweep out to the sides at shoulder height |
| Rotational medicine-ball throw (library) | Wrong plane, then no figure | `rot_throw`, front view: the ball goes from the back hip across the body and out at chest height; feet planted |
| Muscle snatch | High pull, then no figure | `msnatch`: from the hang, a high pull with high elbows, then the bar turns over to lockout with no re-bend of the knees |
| Dumbbell push press | Barbell push press, then no figure | `pp_db`: dumbbells at the shoulders, dip, drive to lockout |
| Couch stretch | Half-kneeling stretch / no figure | `couch`: rear knee down at the wall, shin up the wall; the hip swings forward about the planted knee while the torso comes upright |
| Crunch, weighted crunch, reverse crunch, cable crunch (library, easy wins) | No figure | `crunch`, `crunch_w`, `rcrunch`, `ccrunch` |

Still no figure, on purpose: the step-behind rotational throw (the feet step), crab bridge reach, upper-trap side-bend (a neck stretch), the short-lever Copenhagen (knee on the bench), foam rolling the adductors, chest or other parts, a forward pec deck, plain wall or incline push-ups, supported bridge, bridge preparation, standing-to-bridge, toe and fist curls. Clamshells, side-lying adduction and hip rotations happen out of the plane of a side or front view, so they stay blank too.

### Rig additions in part 4

- `u2` (floor rig): the torso in two halves, so the spine can round (Jefferson curl, crunch, push-up plus) or arch (bridge).
- `ag/ar` (floor rig): the hand placed by angle and distance from the shoulder, so a reach sweeps on an arc.
- `wa` (floor rig): the hand as its own short segment (wrist curl).
- `tvx/tvy`, `t2`: the foot pointed a given way (up a wall), and the second foot styled on its own (toes down behind a lunge).
- `m`: an optional middle key, so a move can change course (jump onto a box, pull then lock out, elbow drop then reach).
- Front rig: `tx/ty` (both hands on one handle or ball, elbows by IK), `sw` (narrower shoulders for a turned trunk), `laL/laR` (a straight leg swung out or across), `seat`, `kb` (knees bent out of the picture), `af`/`fR` (arms or the right forearm seen end on), `ebR`, `dy` (lift the whole figure onto a bench).
- Several boxes per pose, and `fb` to keep the boxes in frame. Equipment `hpair` (two handles) and `railL` (a support at the left hand).

## Rig additions (all inside the figure code)

- `rax/ray` (side rig): a second foot planted at a point, with its knee found by IK. `rtb` points that foot back, for a bench.
- `tp` (side rig): the toe points down as the ankle extends (pogo).
- `sa` (floor rig): the shin swings about a fixed knee.
- `ta` (floor rig): the hip swings about a fixed knee.
- `NAME_FIX`: name overrides checked before the library's loose match.
- `PM.joints(id,k)` and `PM.arcOf(id)`: read-only helpers for tests.

## Guarded by tests

`tools/engine-tests.mjs` (`figures.*`) checks:

- the mapping for tricky names, and that the no-figure names stay blank
- part 4: each newly drawn name maps to its pose, the restored library entries draw, the step-down's standing foot stays on the box while the free foot reaches the floor in front of it, planted feet and hands stay put, and no arm or leg is stretched past its length
- the split-squat rear foot stays planted
- the lateral lunge moves while its feet stay planted
- arms are not stretched on the fixed poses
- every figure draws

## Left as is (judged acceptable)

- Generic "Leg Curl" uses the seated machine.
- Carries are drawn standing still.
- The cable lateral raise has no cable drawn.
- The pallof press has no cable drawn.
- Arm circles use the overhead reach.
- Walking lunges with a twist show the legs only; the twist is not drawn.
- The barbell row hero is drawn in a deep knee bend.
- The ab wheel uses deliberately long arms.
- Warm-up lists where only some drills have a figure still hide all of them. That is existing styling, not a mapping issue.
