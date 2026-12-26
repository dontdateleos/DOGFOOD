import Foundation
import Engine

/* How to do a warm-up or cool-down move: one or two plain sentences, shown when its card is opened.
   The warm-up moves (the planner's WARMUP_LIBRARY) have their words here, keyed by the start of the
   name in lower case; a cool-down stretch takes the stretch library's own cue (MOBILITY_CUES). A
   move with neither shows nothing. Words only say how: no promise about what a move does for you. */
public enum DrillWords {
    public static func how(_ text: String, content: EngineContent) -> String? {
        let t = clean(text)
        if let k = words.keys.filter({ t.hasPrefix($0) }).max(by: { $0.count < $1.count }) { return words[k] }
        let cues = content.planLibraries["MOBILITY_CUES"]
        if let k = cues.keys.filter({ t.hasPrefix(clean($0)) }).max(by: { $0.count < $1.count }) {
            let c = cues[k].text
            return c.isEmpty ? nil : c.prefix(1).uppercased() + c.dropFirst() + (c.hasSuffix(".") ? "" : ".")
        }
        return nil
    }
    static func clean(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2014}", with: "-").trimmingCharacters(in: .whitespaces)
    }

    static let words: [String: String] = [
        // hips
        "90/90 switches": "Sit with both knees bent to one side. Keep your feet where they are and turn both knees over to the other side.",
        "banded hip distraction": "Loop a band high around one thigh and anchor it behind you. Step into a half-kneel and rock the hip gently forward and back.",
        "deep squat rocking": "Sit into a deep squat with your heels down. Shift your weight slowly from one foot to the other.",
        "band monster walks": "Band around your knees or ankles, knees soft. Walk forward with wide steps and keep the band tight.",
        "frog rocks": "On hands and knees with your knees wide and feet turned out. Rock your hips back toward your heels, then forward.",
        "banded lateral walks": "Band around your knees or ankles, slight squat. Step sideways without letting your feet come together.",
        "hip cars": "Stand tall and hold something. Lift one knee, take it out to the side, turn it back and lower: the biggest slow circle your hip can draw.",
        "fire hydrants": "On hands and knees. Lift one bent knee out to the side without tipping your hips, then lower.",
        "lateral leg swings": "Hold a wall. Swing one straight leg across your body and out to the side, loose and easy.",
        "cook hip lift": "On your back, hug one knee to your chest. Push through the other heel and lift your hips.",
        // hamstrings
        "leg swings": "Hold a wall. Swing one straight leg forward and back, a little higher each time.",
        "banded hamstring floss": "On your back with a band around one foot. Straighten and bend the knee with the leg in the air.",
        "light rdl pattern": "Stand with knees soft. Push your hips back and let your hands slide down your thighs, back flat, then stand.",
        "standing hamstring sweep": "Step one heel forward, toes up. Push your hips back and sweep both hands down past the foot, then step on.",
        "foam roll hamstrings": "Sit with the roller under the back of one thigh. Roll slowly from above the knee to below the hip.",
        "banded good mornings": "Stand on a band with it over your shoulders. Push your hips back with a flat back, then stand tall.",
        "active straight-leg raise": "On your back, one leg flat. Lift the other leg straight as high as it goes without bending either knee, then lower.",
        "toy-soldier walks": "Walk forward kicking one straight leg up to meet the opposite hand each step.",
        "repeated knee flexion-extension": "Standing or lying, bend the knee fully and straighten it fully, at an easy pace.",
        "single-leg rdl pattern": "Stand on one leg, knee soft. Tip forward from the hip with the free leg going back, then stand.",
        // quads and knees
        "cossack squats": "Stand wide. Sit down over one leg with the other leg straight and its toes up, then shift across.",
        "banded terminal knee extensions": "Band behind one knee, anchored in front. Let the knee bend, then straighten it fully against the band.",
        "bodyweight squat holds": "Sit into the bottom of a squat with your heels down and chest up, and stay there.",
        "foam roll quads": "Face down with the roller under one thigh. Roll slowly from above the knee to the hip.",
        "reverse nordic": "Kneel tall. Lean back a little from the knees with your hips forward and body straight, then come up.",
        "banded squat to stand": "Band around your knees. Fold and hold your toes, drop your hips into a squat with your chest up, then stand.",
        "wall-sit": "Back against a wall, thighs level with the floor, knees over ankles. Hold.",
        "knee cars": "Sit or stand with one thigh held still. Bend the knee and turn the shin in and out through its full range, slowly.",
        "fifa 11+ walking lunge": "Walk forward in long lunges. Keep the front knee over the foot and your body upright.",
        "spanish squat hold": "Band behind both knees, anchored in front. Sit back into a squat with your shins upright, and hold.",
        // calves and ankles
        "calf raises": "Stand tall. Rise onto the balls of your feet, pause, and lower slowly.",
        "banded ankle plantarflexion": "Sit with a band around the ball of one foot. Point the foot against the band, then let it come back.",
        "ankle mobility circles": "Lift one foot and draw slow circles with your toes, both ways.",
        "foam roll calves": "Sit with the roller under one calf. Roll slowly from ankle to below the knee.",
        "pogo hops": "Small quick hops on the balls of your feet with your knees almost straight. Stay light.",
        "banded calf raise": "Stand on a band with it held at your shoulders. Rise onto the balls of your feet and lower slowly.",
        "single-leg calf raise": "Stand on one foot, a hand on the wall. Rise onto the ball of the foot, pause, lower slowly.",
        "eccentric heel drop": "Stand on a step on the balls of your feet. Rise on two feet, then lower slowly on one.",
        "band ankle dorsiflexion drives": "Band low around the front of one ankle, anchored behind. Half-kneel and drive the knee forward over the toes, heel down.",
        "weighted ankle rocks": "Half-kneel with a weight resting on the front knee. Rock the knee forward over the toes with the heel down.",
        "heel-elevated squat rocks": "Heels on a plate or wedge. Sit into a deep squat and rock gently from side to side.",
        "banded ankle eversion/inversion": "Sit with a band around one forefoot. Turn the sole out against the band, then in, slowly.",
        "single-leg balance": "Stand on one foot with the knee soft. Stay tall and still.",
        "knee-to-wall ankle rock": "Foot a hand's width from a wall. Drive the knee to touch the wall and keep the heel down.",
        "toe yoga": "Standing, lift only your big toe and keep the others down. Then swap: big toe down, the others up.",
        // shoulders
        "arm circles": "Arms straight out to the sides. Draw circles that grow from small to large, then reverse.",
        "band pull-aparts, overhead": "Hold a band overhead with straight arms. Pull it apart and down behind your head to your shoulders, then back up.",
        "band pull-aparts": "Hold a band in front at chest height with straight arms. Pull it apart to your chest by squeezing your shoulder blades.",
        "scap push-ups": "In a push-up position with straight arms. Let your chest sink between your shoulders, then push the floor away.",
        "prone y-t-w raises": "Face down. Lift your arms off the floor in a Y, then a T, then a W, thumbs up.",
        "wall slides": "Back and forearms against a wall. Slide your arms up overhead and down, keeping them on the wall.",
        "band dislocates": "Hold a band wide with straight arms. Take it up, over your head and down behind you, then back.",
        "shoulder cars": "Stand tall. Draw the biggest slow circle you can with one straight arm, without your body turning.",
        "banded external rotation": "Elbow tucked at your side and bent to a right angle. Turn your forearm out against the band, then back.",
        "band external rotations": "Elbow tucked at your side and bent to a right angle. Turn your forearm out against the band, then back.",
        "prone swimmers": "Face down, arms overhead and off the floor. Sweep them round to your lower back and return.",
        "bear crawl shoulder taps": "On hands and toes with knees just off the floor. Tap one shoulder with the opposite hand without your hips shifting.",
        // chest
        "push-up variations": "Easy push-ups from your knees or with hands raised. Smooth and well short of tired.",
        "band chest opener": "Hold a band behind your back with both hands. Open your arms wide and lift your chest.",
        "foam roll upper back": "Lie with the roller across your upper back, hands behind your head. Let your chest open over it.",
        "doorway pec stretch": "Forearm on a door frame, elbow at shoulder height. Step through until the front of the shoulder is under gentle tension.",
        "banded push-up plus": "Band across your upper back, ends under your hands. At the top of a push-up, push the floor further away.",
        "floor angels": "On your back, arms on the floor in a goalpost. Slide them overhead and down, keeping them on the floor.",
        "push-up plus": "At the top of a push-up, push the floor further away so your upper back rounds a little, then relax.",
        // arms
        "light band curls": "Stand on a band. Curl both hands to your shoulders with elbows still, lots of easy reps.",
        "wrist/forearm rotations": "Elbows at your sides, bent. Turn your palms up and down through the full range.",
        "supinated wall stretch": "Palm flat on a wall, fingers pointing down, arm straight. Turn your body away gently.",
        "band pushdowns": "Band anchored high. Elbows at your sides, press your hands down until your arms are straight.",
        "light bodyweight dips": "On bars or a bench. Lower only part of the way and press up.",
        "overhead band reach": "Hold a band overhead with one hand, the other end low behind you. Reach tall and let the elbow bend behind your head.",
        "wrist circles": "Clasp your hands or make loose fists. Roll your wrists in slow circles, both ways.",
        "kneeling wrist rock": "On hands and knees, fingers forward. Rock your shoulders forward over your hands and back.",
        "tabletop wrist rock": "On hands and knees. Rock gently forward, back and around over your hands.",
        "fingertip push-back": "With one hand, press the fingers of the other gently back, arm straight.",
        "prayer stretch": "Palms together in front of your chest. Lower your hands, keeping the palms together.",
        "reverse prayer stretch": "Backs of your hands together in front of your chest. Lift your hands gently, keeping them together.",
        // upper back
        "cat-cow": "On hands and knees. Round your whole back to the ceiling, then let it sink and lift your chest.",
        "thread the needle": "On hands and knees. Slide one arm under your body along the floor, then open it up to the ceiling.",
        "open book": "On your side with knees bent, arms out in front. Open the top arm over to the floor behind you and follow it with your eyes.",
        "bench t-spine extension": "Kneel with your elbows on a bench. Sink your chest toward the floor, back long.",
        "quadruped reach-throughs": "On hands and knees. Reach one arm under and across, then back out to the side.",
        "banded thoracic rotations": "Half-kneel side-on to a band. Hold it with both hands and turn your chest away, hips still.",
        "foam roll thoracic extensions": "Roller across your upper back, hands behind your head. Lean back over it, then curl up.",
        "prone press-up": "Face down, hands under your shoulders. Press your chest up and leave your hips on the floor.",
        "seated rotations": "Sit tall with your arms crossed. Turn your chest to one side, then the other.",
        "side-lying windmill": "On your side with knees bent. Sweep the top arm in a big circle over your head and round behind you.",
        "wall angels": "Back against a wall, arms in a goalpost. Slide them up and down and keep them touching the wall.",
        // lower back and trunk
        "band pull-throughs": "Face away from a low band, holding it between your legs. Push your hips back, then stand tall.",
        "bird dog": "On hands and knees. Reach one arm forward and the opposite leg back, hold a moment, and swap.",
        "glute bridges": "On your back, knees bent, feet flat. Push through your heels and lift your hips, then lower.",
        "dead bugs": "On your back, arms up, knees over hips. Lower one arm and the opposite leg and keep your lower back on the floor.",
        "banded dead bugs": "As a dead bug, holding a band anchored behind your head with straight arms. Lower one leg at a time.",
        "hip hinge pattern drill": "Stand with a stick along your back. Push your hips back and keep the stick touching head, upper back and tailbone.",
        "mcgill curl-up": "On your back, one knee bent, hands under your lower back. Lift your head and shoulders a little and hold.",
        "side plank": "On one forearm and the side of your feet, body in a straight line. Hold.",
        // whole body
        "light general activation": "A few easy minutes that get you warm: brisk walking or a bike, then big loose movements.",
        "band circuit": "One round with a light band: pull-aparts, monster walks, good mornings.",
        "world's greatest stretch": "Step into a long lunge. Drop the inside elbow toward the floor, then turn and reach that arm to the ceiling.",
        "inchworm walkouts": "Fold forward and walk your hands out to a plank, then walk your feet up to your hands.",
        "easy row or bike": "A few minutes at a pace you could talk at.",
        "fifa 11+ running series": "Easy jogging with changes: straight ahead, knee out to the side, knee in across, and circling.",
        "skipping with arm circles": "Skip forward and swing both arms in big circles.",
        // inner thigh
        "adductor rock-back": "On hands and knees with one leg straight out to the side. Rock your hips back toward your heel.",
        "copenhagen plank": "Side plank with your top knee resting on a bench and the bottom leg free. Hold.",
        "lateral lunge to stand": "Step wide to one side and sit back over that leg, the other straight. Push back to standing.",
    ]
}
