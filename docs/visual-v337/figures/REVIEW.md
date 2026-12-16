# Exercise figure review (v337)

Every figure the app can draw was rendered at the start, middle and end of its motion and checked against how the movement is really done. The checks covered body position, which joints move, range of motion, one leg or two, implement path, view and the red working muscle. A second pass measured the rig itself. It flagged limbs stretched past their length, feet that slid or floated when they should stay planted, and poses that did not move.

- `contact-sheet01..09.jpg`: every figure after the fixes. Each cell shows the library id, the pose it uses, the name and area, and the start, middle and end frames.
- `before-sheet01..08.jpg`: the same figures before the fixes.
- `fixes-1..3.jpg`: five-frame strips of the main fixes.

## Counts

| | |
|---|---|
| Library exercises checked (all 254) | 254 |
| Library exercises with a figure | 136 before, 134 after |
| Drill and stretch poses (`d_` figures) checked | 53 before, 62 after (9 new) |
| Drill, warm-up and plan names in the app that resolve to a figure | 843 checked, 812 after |
| Library exercises given a different figure (new or corrected pose) | 18 |
| Library exercises with the figure removed | 2 (Seated Box Jump, Short-lever side plank) |
| Drill or warm-up names given a different figure | 118 |
| Drill or warm-up names with the figure removed | 45 |
| Existing poses fixed for motion quality (static, sliding feet, stretched limbs) | 29 |
| Library exercises still without a figure | 120 |

The 120 exercises still without a figure are mainly calisthenics skills (planche, levers, muscle-up, handstand push-up), sprints and bounds, rotational throws, and ankle, foot and neck isometrics. Clamshells, hip rotations, wrist work, crunches and side-lying adduction are also in this group. The rig cannot draw them truthfully from one side or the front, so they still show no figure. The rule is unchanged: better no figure than a wrong one.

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
| Step-down (drill) | One leg only, nothing lowered | Free foot lowers in front of the box |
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
| Jefferson curl, McGill curl-up, wrist curl, assisted curl | Barbell curl | No figure |
| Bridge (gymnastic), crab bridge, backbend | Glute bridge | No figure |
| World's greatest stretch, Spiderman lunge | Dumbbell lunge | No figure |
| Woodchop | Hip hinge | No figure |
| Foam roll glutes / hip flexors | Half-kneeling stretch | No figure (foam rolling the hamstrings, calves or upper back keeps its roller figure) |
| Lateral leg swings | Front-to-back swing | No figure |
| Standing side-bend stretch | Arm raise | No figure |
| Wall push-up plus, incline push-up plus | Floor push-up | No figure |
| Bent-knee / short-lever side plank, side plank with top leg on a bench | Full side plank | No figure (library `ref_short_lever_side_plank` removed from the map) |
| Seated box jump | Starts standing | No figure (removed from the map) |
| Reverse pec deck | Bent-over dumbbell fly | No figure |
| Rotational medicine-ball throw, muscle snatch, dumbbell push press | Wrong plane or wrong finish | No figure |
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
- the split-squat rear foot stays planted
- the lateral lunge moves while its feet stay planted
- arms are not stretched on the fixed poses
- every figure draws

## Left as is (judged acceptable)

- Generic "Leg Curl" uses the seated machine.
- Carries are drawn standing still.
- The cable lateral raise has no cable drawn.
- The pallof press has no cable drawn.
- The couch stretch uses the half-kneeling hip-flexor pose.
- Arm circles use the overhead reach.
- Walking lunges with a twist show the legs only; the twist is not drawn.
- The barbell row hero is drawn in a deep knee bend.
- The ab wheel uses deliberately long arms.
- Warm-up lists where only some drills have a figure still hide all of them. That is existing styling, not a mapping issue.
