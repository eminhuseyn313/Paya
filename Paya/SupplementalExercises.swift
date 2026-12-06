import Foundation

// MARK: - Supplemental Exercises
//
// free-exercise-db (the bundled 873-exercise dataset) was assembled years
// ago and is missing a handful of exercises that have since become
// standard, well-evidenced parts of modern strength programming — several
// of which this app's own program generator (ExercisePool.swift) already
// prescribes. Without an entry here, tapping "Form guide" on those
// exercises during a workout returned nothing: the library had no photo,
// no instructions, no muscle breakdown for something the app itself just
// told you to do.
//
// These entries have no bundled photos (this app doesn't have rights to
// source new exercise photography, and won't fabricate a URL) — the
// exercise library UI already degrades gracefully to a placeholder when
// `images` is empty, so instructions/muscles/equipment are still fully
// present, just without a photo.
enum SupplementalExercises {
    static let all: [Exercise] = [
        Exercise(
            id: "Paya_Nordic_Hamstring_Curl",
            name: "Nordic Hamstring Curl",
            force: "pull",
            level: "expert",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Kneel on a padded surface with a partner or a heavy, stable anchor firmly holding your ankles down. Keep your ankles and feet pressed down, with your torso upright.",
                "Squeeze your glutes so your hips stay extended, and keep a straight line from knees to head. Slowly lower your torso forward by resisting with your hamstrings for as long as you can. Do not fold at the hips.",
                "Catch yourself with your hands when you can no longer control the descent, then use your arms to push back up so the hamstrings only work on the way down.",
                "Start with a short range and 2-3 low-rep sets, and build range and volume over several weeks. It is very eccentrically demanding and causes heavy soreness if rushed.",
                "Who should avoid / regress: skip it with a current or recent hamstring strain, a hamstring tendon injury, or knee pain when kneeling. Regress to glute bridge walkouts, a slider leg curl or a band-assisted Nordic. Stop if you feel a sharp pull at the back of the thigh."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Bulgarian_Split_Squat",
            name: "Bulgarian Split Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings"],
            instructions: [
                "Stand about two feet in front of a bench, holding a dumbbell in each hand (or none to start).",
                "Place the top of one foot on the bench behind you, most of your weight on the front leg.",
                "Lower straight down by bending the front knee until the back knee nearly touches the floor, keeping your torso upright and the front knee tracking in line with your toes.",
                "Push through the front heel to return to the start. Complete all reps on one side before switching legs."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Chest_Supported_Row",
            name: "Chest-Supported Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["shoulders", "biceps"],
            instructions: [
                "Set an adjustable bench to a 30-45° incline and lie face-down on it, chest supported, feet on the floor or bench for stability.",
                "Hold a dumbbell in each hand, arms hanging straight down.",
                "Row both dumbbells toward your hips, squeezing your shoulder blades together at the top.",
                "Lower with control back to a full stretch. The chest support removes lower-back involvement, isolating the back muscles more than a standard bent-over row."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Copenhagen_Plank",
            name: "Copenhagen Plank",
            force: "static",
            level: "expert",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["adductors"],
            secondaryMuscles: ["abdominals"],
            instructions: [
                "Lie on your side with your top leg's knee (easier) or ankle (harder) resting on the top of a bench, your bottom leg hanging below the bench, and your bottom forearm on the floor with the elbow under your shoulder.",
                "Press the top leg into the bench and lift your hips until your body forms a straight line from head to hips. Keep the bottom leg lifted off the floor and held close under the bench.",
                "Hold for time with your hips level and not sagging or rotating. Start with the knee on the bench (shorter lever) for 10-20 seconds, then move to the ankle, and repeat on the other side.",
                "A Copenhagen adduction program lowered groin problems in male football players in a randomized trial (Harøy et al., 2019, Br J Sports Med). Build duration gradually.",
                "Who should avoid / regress: skip it with a current groin strain, adductor tendon pain or pubic bone pain. Regress to a side plank on the knees or a short-lever hold with the bottom leg resting on the floor. Stop if you feel sharp groin pain, and check shoulder comfort in the supporting arm."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Suitcase_Carry",
            name: "Suitcase Carry",
            force: "static",
            level: "beginner",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders", "forearms"],
            instructions: [
                "Stand holding a single heavy dumbbell or kettlebell at your side, like carrying a suitcase.",
                "Brace your core and stand tall, resisting the urge to lean toward the loaded side.",
                "Walk for a set distance or time with steady steps, keeping your shoulders level and your torso upright throughout. Choose a weight you can carry without leaning.",
                "Switch sides and repeat. The unilateral load trains anti-lateral-flexion core strength — resisting side-bend, not producing it."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pike_Push_Up",
            name: "Pike Push-Up",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["triceps", "chest"],
            instructions: [
                "Start in a downward-dog position: hips high, hands and feet on the floor, forming an inverted V.",
                "Bend your elbows to lower the crown of your head toward the floor between your hands, stopping before your head takes any weight.",
                "Press back up to the start position, keeping hips high throughout.",
                "Elevating your feet on a bench increases the shoulder-dominant loading and moves the movement closer to a vertical press."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Banded_Lateral_Walk",
            name: "Banded Lateral Walk",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["abductors"],
            instructions: [
                "Place a resistance band around your legs, just above the knees or around the ankles for more difficulty.",
                "Get into a quarter-squat position with knees slightly bent and feet hip-width apart, maintaining tension on the band.",
                "Step sideways with control, keeping the band taut and knees tracking over toes — don't let the knees cave inward.",
                "Take 8-12 steps in one direction, then repeat back the other way."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pec_Deck",
            name: "Pec Deck",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders"],
            instructions: [
                "Sit in the machine with your back flat against the pad and grip the handles (or press your forearms against the arm pads, depending on the machine).",
                "Keep a slight bend in your elbows and bring your arms together in front of your chest in a hugging motion.",
                "Squeeze your chest at the point of full contraction, then return with control to a full stretch — the fixed path means you don't need to stabilize the weight. Don't let your elbows travel behind the line of your torso, which loads the front of the shoulder.",
                "A good low-fatigue finisher after heavier pressing work. If the front of your shoulder hurts, shorten the range or swap to a different chest exercise."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Reverse_EZ_Bar_Curl",
            name: "Reverse-Grip EZ Bar Curl",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "barbell",
            primaryMuscles: ["forearms"],
            secondaryMuscles: ["biceps"],
            instructions: [
                "Grip an EZ curl bar with a pronated (palms-down, overhand) grip on the angled inner section of the bar.",
                "Stand tall with elbows tucked at your sides, arms extended.",
                "Curl the bar up toward your chest, keeping elbows fixed and wrists straight — don't let the wrists flex to compensate.",
                "Lower with control back to a full stretch. The reverse grip shifts emphasis onto the brachialis and forearms (similar to a hammer curl's effect) rather than the biceps directly — the EZ bar's angled grip is easier on the wrists in this position than a straight bar."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Clamshell",
            name: "Clamshell",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: [],
            instructions: [
                "Lie on your side with hips and knees bent about 45°, feet stacked together.",
                "Keeping your feet touching, lift your top knee open like a clamshell, rotating at the hip.",
                "Pause briefly at the top, then lower with control. Keep your pelvis still — the movement comes from hip rotation, not from rocking your torso back.",
                "Add a resistance band around the knees once bodyweight reps stop feeling challenging."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Seated_Row_Machine",
            name: "Seated Row Machine",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["lats", "biceps", "shoulders"],
            instructions: [
                "Sit at the machine with your chest against the pad, feet flat on the floor or foot plate.",
                "Grip the handles with a neutral or overhand grip, arms extended.",
                "Pull the handles toward your torso, squeezing your shoulder blades together at the end of the movement.",
                "Return with control to a full stretch. The chest pad removes lower-back involvement, making this a good option for isolating mid-back without spinal loading."
            ],
            category: "strength",
            // No exact "Seated Row Machine" in the bundled dataset, but
            // "Leverage Iso Row" is the same category — a plate-loaded,
            // fixed-path row machine, same target muscles. Closest
            // legitimate match rather than a pixel-perfect one.
            images: ["Leverage_Iso_Row/0.jpg", "Leverage_Iso_Row/1.jpg"]
        ),
        Exercise(
            id: "Paya_Machine_Shoulder_Press",
            name: "Machine Shoulder Press",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["triceps"],
            instructions: [
                "Sit with your back flat against the pad. Adjust the seat so the handles start at about ear height.",
                "Grip the handles and press upward until your arms are nearly fully extended — avoid locking out the elbows.",
                "Lower with control back to the start position. The fixed path lets you load the shoulders heavily without needing to stabilize the weight overhead.",
                "A slightly reclined pad angle may bring in more upper chest."
            ],
            category: "strength",
            // "Leverage Shoulder Press" in the bundled free-exercise-db
            // dataset is the same fixed-path machine press under a
            // different common name — same equipment, same movement, real
            // CC0-licensed photos already integrated elsewhere in this app
            // (see Exercise.imageBaseURL).
            images: ["Leverage_Shoulder_Press/0.jpg", "Leverage_Shoulder_Press/1.jpg"]
        ),
        Exercise(
            id: "Paya_Cable_Rope_Face_Pull",
            name: "Cable Rope Face Pull",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["middle back", "traps"],
            instructions: [
                "Set a cable pulley to upper-chest or face height and attach a rope handle.",
                "Grip the rope with a neutral grip, step back, and start with arms extended toward the pulley. Keep your ribs down and don't lean back.",
                "Pull the rope toward your face, splitting the ends apart as you pull — external rotation at the shoulder so your hands finish beside your ears.",
                "Squeeze rear delts and mid-traps at the peak, then return with control. A key exercise for shoulder health and posture — targets the rear delts and external rotators that pressing movements neglect."
            ],
            category: "strength",
            // Matches "Face Pull" in the bundled dataset exactly — same
            // cable/rope face pull movement, real licensed photos.
            images: ["Face_Pull/0.jpg", "Face_Pull/1.jpg"]
        ),
        Exercise(
            id: "Paya_Cable_Lateral_Raise",
            name: "Cable Lateral Raise",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: [],
            instructions: [
                "Stand beside a low cable pulley, holding the handle in the far hand (cable crosses in front of or behind your body).",
                "With a slight bend in the elbow, raise your arm out to the side until it's roughly parallel with the floor.",
                "Lower with control, then repeat and switch sides. The cable provides tension through the whole range, unlike a dumbbell, which is easiest at the bottom.",
                "Great for building the lateral (side) delt head for shoulder width and a V-taper appearance."
            ],
            category: "strength",
            // Bundled dataset has "Cable Seated Lateral Raise" — same
            // cable equipment and movement, seated vs standing (a stance
            // difference, not an equipment mismatch), real licensed photos.
            images: ["Cable_Seated_Lateral_Raise/0.jpg", "Cable_Seated_Lateral_Raise/1.jpg"]
        ),
        Exercise(
            id: "Paya_Machine_Lateral_Raise",
            name: "Machine Lateral Raise",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: [],
            instructions: [
                "Sit in the machine with the pads against the outsides of your upper arms, elbows at your sides.",
                "Drive your elbows outward and upward until your upper arms are roughly parallel with the floor.",
                "Lower with control back to the start. The fixed path removes the swinging/momentum that creeps into a dumbbell lateral raise, making it easier to isolate the side delt.",
                "Builds the lateral (side) delt head for shoulder width. Keep your shoulders down away from your ears."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cable_Upright_Row",
            name: "Cable Upright Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["traps", "biceps"],
            instructions: [
                "Stand facing a low cable pulley with a straight bar or rope attachment, feet shoulder width, ribs down.",
                "Grip the bar slightly wider than shoulder width, with wrists straight.",
                "Pull the bar up along your body, leading with the elbows, until your hands reach lower-chest height. Keep your elbows at or below shoulder height.",
                "Lower with control. Do not pull the bar up to your chin and do not shrug. Use a wider grip and lighter load to reduce shoulder stress.",
                "Who should avoid / regress: skip it with shoulder impingement, a rotator cuff or biceps tendon issue, or any pinching at the top. Swap to a Cable Lateral Raise, Face Pull or a wide-grip cable row to the lower chest. Stop the set at the first pinch."
            ],
            category: "strength",
            // Missed this the first pass — "Upright Cable Row" in the
            // bundled dataset is the same exercise, same cable equipment,
            // just word order flipped from this app's own naming.
            images: ["Upright_Cable_Row/0.jpg", "Upright_Cable_Row/1.jpg"]
        ),
        Exercise(
            id: "Paya_Mid_Back_Machine",
            name: "Rear Delt / Mid-Back Machine",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["middle back"],
            instructions: [
                "Sit facing the machine pad (the reverse of a pec deck). Adjust the handles so they start in front of you at chest height.",
                "With a slight bend in the elbows, push the handles apart in a reverse fly motion, squeezing your shoulder blades together.",
                "Return with control to the starting position. The fixed path isolates the rear delts and mid-back without requiring stabilization.",
                "Also called the reverse pec deck. It works the rear delts (the back of the shoulder) and upper back, similar to a face pull but with a fixed path."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Landmine_Press",
            name: "Landmine Press",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["chest", "triceps"],
            instructions: [
                "Wedge one end of a barbell into a corner or landmine attachment and hold the free end at shoulder height with one hand.",
                "Stand with a staggered stance, ribs down, and press the bar up and slightly forward until your arm is straight.",
                "Lower under control back to the shoulder.",
                "The angled path is often more comfortable on the shoulder than a straight overhead press. Complete all reps on one arm, then switch."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Belt_Squat",
            name: "Belt Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings"],
            instructions: [
                "Attach the belt around your hips and stand on the platforms so the load hangs between your legs.",
                "Sit down and back, keeping your chest tall, as deep as you can control comfortably.",
                "Drive through your whole foot to stand.",
                "The load hangs from the hips instead of resting on your back, so your legs work hard with little load on the spine."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Seal_Row",
            name: "Seal Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["middle back", "biceps"],
            instructions: [
                "Lie face-down on a high bench so your arms hang straight down, with a barbell or dumbbells below you.",
                "Row the weight toward your ribs, squeezing your shoulder blades together.",
                "Lower to a full stretch without letting the weight touch the floor.",
                "The bench removes momentum and lower-back strain so the back does all the work."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Band_Row",
            name: "Resistance Band Row",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "bands",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["lats", "biceps"],
            instructions: [
                "Anchor a band at chest height or loop it around a sturdy post and sit or stand facing it.",
                "Pull both ends to your ribs, driving your elbows back and squeezing your shoulder blades.",
                "Return slowly until your arms are straight.",
                "Keep your ribs down and avoid shrugging your shoulders."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Prone_Y_Raise",
            name: "Prone Y-Raise",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["traps"],
            secondaryMuscles: ["shoulders", "middle back"],
            instructions: [
                "Lie face-down with your arms extended overhead in a Y shape, thumbs pointing up.",
                "Lift your arms off the floor by squeezing your shoulder blades down and back, keeping your neck long and not arching your lower back.",
                "Hold for a second, then lower with control.",
                "Use very light or no weight; the lower trapezius is a small muscle."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Jumping_Jacks",
            name: "Jumping Jacks",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["calves", "shoulders"],
            instructions: [
                "Stand tall with your feet together and arms at your sides.",
                "Jump your feet out wide while raising your arms overhead.",
                "Jump back to the start and repeat at a steady rhythm.",
                "Land softly on the balls of your feet. To go low-impact, step one foot out at a time instead of jumping."
            ],
            category: "cardio",
            images: nil
        ),
        Exercise(
            id: "Paya_Bird_Dog",
            name: "Bird Dog",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["lower back"],
            secondaryMuscles: ["glutes", "abdominals"],
            instructions: [
                "Start on hands and knees with hands under shoulders and knees under hips.",
                "Extend one arm forward and the opposite leg back until both are in line with your torso.",
                "Reach long rather than high: stop when your arm and leg are level with your torso, with no twisting or arching in your lower back. Hold a moment, then return and switch sides (the bird-dog is one of the low-back stability exercises described by McGill).",
                "Move slowly and keep your spine neutral."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Hollow_Body_Hold",
            name: "Hollow Body Hold",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["quadriceps"],
            instructions: [
                "Lie on your back and press your lower back into the floor.",
                "Lift your shoulders and straighten your legs a few inches off the floor, arms overhead.",
                "Hold with your lower back pinned down.",
                "If your lower back lifts, bend your knees or raise your legs higher."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Single_Leg_RDL",
            name: "Single-Leg Romanian Deadlift",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes", "lower back"],
            instructions: [
                "Stand on one leg holding a dumbbell in the opposite hand.",
                "Hinge at the hips with a soft bend in the standing knee, sending your free leg straight back as the weight lowers toward the floor.",
                "Keep your hips square and back flat; stop when your torso is near parallel.",
                "Drive through the standing heel to return upright. Complete all reps on one leg, then switch."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Burpee",
            name: "Burpee",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["chest", "shoulders", "triceps"],
            instructions: [
                "From standing, squat down and place your hands on the floor.",
                "Jump or step your feet back to a plank (keep your hips from sagging), lower your chest to the floor, and push up. Step instead of jumping if you are new to this.",
                "Jump your feet back to your hands and explode upward into a small jump.",
                "Keep a steady pace and a braced core throughout."
            ],
            category: "cardio",
            images: nil
        ),
        Exercise(
            id: "Paya_Wall_Sit",
            name: "Wall Sit",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "calves"],
            instructions: [
                "Lean your back flat against a wall and slide down until your thighs are parallel to the floor (or higher if your knees complain).",
                "Keep your knees over your ankles and your back against the wall.",
                "Hold for the target time, breathing steadily.",
                "Rise slowly to avoid dizziness."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pendlay_Row",
            name: "Pendlay Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["lats", "biceps", "lower back"],
            instructions: [
                "Stand over a loaded barbell with feet hip-width, hinge until your torso is parallel to the floor, and grip the bar just outside your knees.",
                "Keep your back flat and brace your core; the bar starts every rep dead on the floor.",
                "Explosively row the bar to your lower chest or upper abdomen without lifting your torso.",
                "Lower the bar to the floor under control and reset your back before the next rep. Common mistake: rising up with the torso to cheat the bar up."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Chest_Supported_T_Bar_Row",
            name: "Chest-Supported T-Bar Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["lats", "biceps", "shoulders"],
            instructions: [
                "Set the pad so your chest rests firmly against it and your feet are planted on the platform.",
                "Grip the handles with arms extended and shoulder blades relaxed forward.",
                "Drive your elbows back and squeeze your shoulder blades together at the top.",
                "Lower slowly to a full stretch. Common mistake: lifting your chest off the pad and using momentum."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Kroc_Row",
            name: "Kroc Row",
            force: "pull",
            level: "expert",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["middle back", "biceps", "forearms"],
            instructions: [
                "Place one hand and knee on a bench, holding a heavy dumbbell in the other hand with a straight arm.",
                "Keep your back flat and head neutral.",
                "Row the dumbbell to your hip for high reps, allowing only a small amount of body movement while your back stays flat.",
                "Lower to a full stretch and repeat. Use straps only if grip limits the set; keep the torso mostly still."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Landmine_Row",
            name: "Landmine Row",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["lats", "biceps", "lower back"],
            instructions: [
                "Wedge one end of a barbell into a corner or landmine attachment and straddle the bar, holding the loaded end with a V-handle.",
                "Hinge at the hips with a flat back and the bar hanging in front of you.",
                "Row the handle toward your lower chest, squeezing your shoulder blades.",
                "Lower under control to full arm extension. Common mistake: rounding the lower back or standing too upright."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Neutral_Grip_Pull_Up",
            name: "Neutral-Grip Pull-Up",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["biceps", "middle back", "forearms"],
            instructions: [
                "Grab parallel handles with palms facing each other and hang with arms straight.",
                "Pull your shoulder blades down, then drive your elbows toward your ribs until your chin clears the handles.",
                "Lower with control to a full hang.",
                "Easier on the shoulders and elbows than a wide pronated grip. Common mistake: swinging or kipping."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Assisted_Pull_Up_Machine",
            name: "Assisted Pull-Up Machine",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["biceps", "middle back"],
            instructions: [
                "Select an assistance weight, kneel or stand on the platform, and grip the handles.",
                "Pull your chest toward the bar by driving your elbows down.",
                "Lower under control to a full stretch.",
                "Reduce the assistance over time as you get stronger."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pullover_Machine",
            name: "Pullover Machine",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["chest", "triceps"],
            instructions: [
                "Adjust the seat so your shoulders line up with the machine's pivot and set the belt or pad.",
                "Grip the handles or place elbows on the pads and pull the bar down and in toward your hips.",
                "Squeeze your lats at the bottom.",
                "Return slowly to a stretch overhead, going only as far as feels comfortable in the shoulder, without letting the weight stack crash."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Dead_Hang",
            name: "Dead Hang",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["forearms"],
            secondaryMuscles: ["lats", "shoulders"],
            instructions: [
                "Grip a pull-up bar slightly wider than shoulder width with an overhand grip.",
                "Let your body hang with arms straight, shoulders packed down and away from your ears.",
                "Hold for time, breathing steadily.",
                "Builds grip endurance. Step down when your grip fails, and skip it if hanging causes sharp shoulder pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Leaning_Cable_Lateral_Raise",
            name: "Leaning Cable Lateral Raise",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: [],
            instructions: [
                "Stand sideways to a low pulley and hold the upright with the hand nearest the stack, leaning your body away from it.",
                "Hold the handle in the hand farthest from the stack, with the cable passing across the front of your body and a slight bend in the elbow.",
                "Raise your arm out and slightly forward (thumb side leading) to about shoulder height, without shrugging.",
                "Lower slowly. The lean puts tension on the side delt at the bottom of the range, where dumbbells are easiest. Keep your torso still.",
                "Who should avoid / regress: use a lighter weight and stop at shoulder height if you have shoulder impingement. Stop if you feel pinching at the top of the shoulder."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Bayesian_Curl",
            name: "Bayesian Curl",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["biceps"],
            secondaryMuscles: ["forearms"],
            instructions: [
                "Set a cable low and face away from the stack, holding the handle behind you with arm extended.",
                "Keep your elbow behind your torso and upper arm still.",
                "Curl the handle up to your shoulder.",
                "Lower with control to a full stretch. Common mistake: letting the elbow drift forward. Do all reps on one arm, then switch."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Resistance_Band_Curl",
            name: "Resistance Band Curl",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["biceps"],
            secondaryMuscles: ["forearms"],
            instructions: [
                "Stand on the middle of a band holding the ends with palms forward.",
                "Keep elbows pinned at your sides.",
                "Curl your hands to shoulder height.",
                "Lower slowly, resisting the band."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Resistance_Band_Pushdown",
            name: "Resistance Band Pushdown",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["triceps"],
            secondaryMuscles: [],
            instructions: [
                "Anchor a band overhead and hold the ends at chest height, elbows at your sides.",
                "Press your hands straight down until your arms are fully straight.",
                "Squeeze the triceps for a beat.",
                "Return slowly without letting the elbows drift forward."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_One_Arm_Rope_Pushdown",
            name: "One-Arm Rope Triceps Pushdown",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["triceps"],
            secondaryMuscles: [],
            instructions: [
                "Attach a rope to a high cable pulley and hold one end with a neutral grip, elbow tucked at your side.",
                "Press the rope straight down until your arm is fully straight.",
                "Squeeze the triceps and turn the wrist slightly outward at the bottom.",
                "Return slowly until your forearm is just past parallel, then repeat and switch arms."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Resistance_Band_Chest_Press",
            name: "Resistance Band Chest Press",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "bands",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders", "triceps"],
            instructions: [
                "Anchor a band behind you at chest height and hold the ends, standing in a split stance.",
                "Start with hands beside your chest.",
                "Press forward until your arms are straight.",
                "Return slowly under tension. Keep your core braced."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Banded_Glute_Bridge",
            name: "Banded Glute Bridge",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "abductors"],
            instructions: [
                "Lie on your back with knees bent and a band just above your knees.",
                "Press your knees out against the band.",
                "Drive through your heels and lift your hips until your body is a straight line.",
                "Squeeze your glutes at the top without arching your lower back, then lower slowly."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Hand_Gripper_Squeeze",
            name: "Hand Gripper Squeeze",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["forearms"],
            secondaryMuscles: [],
            instructions: [
                "Hold a hand gripper in your palm with fingers wrapped around one handle.",
                "Squeeze until the handles touch.",
                "Hold for a second.",
                "Release slowly and complete all reps before switching hands."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pendulum_Squat",
            name: "Pendulum Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Step onto the platform and set your shoulders under the pads with feet shoulder-width apart.",
                "Unlock the machine and bend your knees, letting the arc carry your knees forward over your toes.",
                "Descend as deep as you can while keeping your heels down and your knees pain-free.",
                "Drive through your whole foot to stand. Great quad-focused stretch under load."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Safety_Bar_Squat",
            name: "Safety Bar Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings", "lower back"],
            instructions: [
                "Set the safety squat bar on your upper back with the handles in front.",
                "Unrack and step back with feet shoulder-width.",
                "Squat as deep as you can control (parallel or below if your hips and ankles allow) with an upright torso.",
                "Drive up. The cambered bar is kinder on shoulders and wrists than a straight bar."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Lateral_Lunge",
            name: "Lateral Lunge",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["adductors"],
            secondaryMuscles: ["glutes", "quadriceps", "hamstrings"],
            instructions: [
                "Stand tall with feet together, optionally holding a dumbbell at your chest.",
                "Step wide to one side and sit your hips back, keeping the other leg straight.",
                "Keep your chest up, the stepping foot flat, and its knee pointing the same way as your toes.",
                "Push off that foot to return. Alternate sides."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Curtsy_Lunge",
            name: "Curtsy Lunge",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["quadriceps", "adductors"],
            instructions: [
                "Stand holding a dumbbell at your chest.",
                "Step one leg behind and across the other, as in a curtsy.",
                "Lower until your front thigh is near parallel, keeping the front knee pointing over your toes.",
                "Drive through the front heel to stand and repeat on the other side."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pause_Squat",
            name: "Pause Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings", "lower back"],
            instructions: [
                "Set up as for a back squat with the bar on your upper back.",
                "Descend under control to the bottom.",
                "Hold the bottom for 2 to 3 seconds, staying braced.",
                "Drive up out of the hole. Builds strength out of the bottom."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Landmine_Squat",
            name: "Landmine Squat",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "shoulders"],
            instructions: [
                "Anchor a barbell in a landmine and hold the free end against your chest with both hands.",
                "Stand with feet shoulder-width.",
                "Squat down, letting the bar counterbalance you.",
                "Stand up and repeat. A beginner-friendly squat pattern."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Reverse_Nordic_Curl",
            name: "Reverse Nordic Curl",
            force: "push",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: [],
            instructions: [
                "Kneel on a thick pad with your shins and tops of your feet on the floor and your body tall. You can hold a rack or pole at first for balance. No ankle anchor is needed.",
                "Squeeze your glutes so your hips stay forward, and lean back slowly in a straight line from knees to head. Do not sit back onto your heels.",
                "Go only as far as you can control. Use your quads to pull yourself back upright.",
                "Start with a very short range and 1-2 easy sets, adding range over weeks.",
                "Who should avoid / regress: this loads the quads and the patellar tendon heavily. Skip it with current patellar tendon pain, acute knee pain, painful kneeling or early post-surgery rehab unless a clinician has cleared it. Regress to a leg extension or a partial-range version while holding a rack. Stop if you feel pain at the front of the knee."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Slider_Leg_Curl",
            name: "Slider Leg Curl",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Lie on your back with heels on sliders or towels and hips lifted.",
                "Slide your heels away until your legs are nearly straight.",
                "Keep your hips high.",
                "Pull your heels back in using your hamstrings."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Donkey_Kick",
            name: "Donkey Kick",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings"],
            instructions: [
                "Start on hands and knees with a neutral spine.",
                "Keeping the knee bent at 90 degrees, press one foot toward the ceiling.",
                "Squeeze your glute at the top without arching your back.",
                "Lower slowly and finish all reps before switching legs."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Fire_Hydrant",
            name: "Fire Hydrant",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["abductors"],
            instructions: [
                "Start on hands and knees.",
                "Keep the knee bent and lift one leg out to the side.",
                "Stop when your thigh is parallel to the floor without twisting your hips.",
                "Lower slowly and repeat."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Frog_Pump",
            name: "Frog Pump",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["adductors"],
            instructions: [
                "Lie on your back with the soles of your feet together and knees dropped open.",
                "Pull your heels toward your hips.",
                "Press through the feet to lift your hips.",
                "Squeeze your glutes hard at the top and lower. Do high reps."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Machine_Hip_Thrust",
            name: "Machine Hip Thrust",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "quadriceps"],
            instructions: [
                "Sit on the machine with your upper back against the pad and the belt across your hips.",
                "Plant your feet and set your chin slightly tucked.",
                "Drive your hips up until your torso is level.",
                "Squeeze at the top and lower under control."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Single_Leg_Hip_Thrust",
            name: "Single-Leg Hip Thrust",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings"],
            instructions: [
                "Rest your upper back on a bench with one foot planted and the other leg extended.",
                "Drive through the planted heel to lift your hips level.",
                "Keep your hips square.",
                "Lower slowly. Complete all reps then switch."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Side_Lying_Hip_Abduction",
            name: "Side-Lying Hip Abduction",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abductors"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Lie on your side with legs straight and hips stacked.",
                "Lift the top leg toward the ceiling, toes forward.",
                "Stop before your pelvis rolls back.",
                "Lower slowly and repeat before switching sides."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Tibialis_Raise",
            name: "Tibialis Raise",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["calves"],
            secondaryMuscles: [],
            instructions: [
                "Stand with your back and hips against a wall and your feet about 30-45 cm (one to two feet) in front, legs straight.",
                "Keeping your heels on the floor, lift your toes and forefoot toward your shins as high as possible.",
                "Pause at the top for a second, then lower slowly. Do 15-25 controlled reps.",
                "This trains the tibialis anterior, the muscle at the front of the shin (labeled under calves in this app's muscle list because it is the closest lower-leg group, not because it is a calf muscle). It can also be done with a tibialis bar.",
                "Who should avoid / regress: if you have active shin splints or sharp shin pain, reduce range and reps, or start seated. Stop if the pain is sharp or in the bone."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Captains_Chair_Leg_Raise",
            name: "Captain's Chair Leg Raise",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["quadriceps"],
            instructions: [
                "Rest your forearms on the pads with your back against the support.",
                "Brace and lift your knees or straight legs toward your chest.",
                "Curl your pelvis up at the top.",
                "Lower slowly without swinging."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Bicycle_Crunch",
            name: "Bicycle Crunch",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: [],
            instructions: [
                "Lie on your back with hands lightly behind your head and legs lifted.",
                "Bring one knee toward your chest while rotating the opposite elbow toward it.",
                "Switch sides in a smooth pedaling motion.",
                "Keep your lower back pressed down and avoid pulling on your neck."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_V_Up",
            name: "V-Up",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["quadriceps"],
            instructions: [
                "Lie on your back with arms overhead and legs straight.",
                "Simultaneously lift your legs and torso, reaching your hands toward your toes.",
                "Touch at the top in a V shape.",
                "Lower with control rather than dropping. Bend your knees if needed."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Toes_to_Bar",
            name: "Toes to Bar",
            force: "pull",
            level: "expert",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["forearms", "lats"],
            instructions: [
                "Hang from a pull-up bar with an overhand grip slightly wider than your shoulders, shoulders pulled down away from your ears.",
                "Brace your core and tilt your pelvis slightly forward, then lift your straight legs until your toes touch the bar. A small controlled swing is for experienced lifters only.",
                "Lower your legs with control without letting them drop. Limit the swing and do not use a hard kip until you are strong and comfortable with strict reps.",
                "Build up with hanging knee raises, then straight-leg raises.",
                "Who should avoid / regress: skip it with shoulder pain or instability, a labral or rotator cuff injury, lumbar disc problems or weak grip. Regress to hanging knee raises or the Captain's Chair Leg Raise. Stop if your shoulders pinch or your lower back arches."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Dragon_Flag",
            name: "Dragon Flag",
            force: "pull",
            level: "expert",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["lower back"],
            instructions: [
                "Lie on your back on a bench and grip the bench edge or a post behind your head with both hands. Pull your shoulder blades down and back so your weight rests on the upper back and shoulders, not the neck.",
                "Squeeze your glutes and lift your hips and legs up until your body is a straight line over your shoulders. Keep your ribs down and your lower back from arching.",
                "Lower your body slowly as one rigid plank, keeping the lower back flat against the line. Stop before the hips touch the bench and reverse.",
                "Progress in order: hollow body hold, tuck dragon flag (knees bent), one-leg-extended, then full.",
                "Who should avoid / regress: skip it with lumbar disc problems, spondylolysis or spondylolisthesis, neck pain or shoulder instability. Never let your neck bear weight. Regress to the Hollow Body Hold or a lying leg raise. Stop if your lower back arches or you feel back or neck pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Landmine_Rotation",
            name: "Landmine Rotation",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "barbell",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders", "lower back"],
            instructions: [
                "Anchor a barbell in a landmine and hold the free end at chest height with both hands.",
                "Stand with feet wide.",
                "Rotate the bar in an arc from one hip to the other, pivoting your feet.",
                "Keep your arms mostly straight and turn through your hips and ribs rather than forcing a twist from your lower back. Control the movement with your core and repeat."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Overhead_Carry",
            name: "Overhead Carry",
            force: "static",
            level: "intermediate",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["abdominals", "forearms", "traps"],
            instructions: [
                "Press a dumbbell or kettlebell overhead with one or both hands.",
                "Keep your ribs down and your arm straight and vertical. Use a lighter weight if you can't keep it there, and skip this if overhead positions hurt your shoulder.",
                "Walk slowly with a steady stride.",
                "Switch sides. Also known as the waiter walk."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Sandbag_Carry",
            name: "Sandbag Carry",
            force: "static",
            level: "beginner",
            mechanic: "compound",
            equipment: "other",
            primaryMuscles: ["forearms"],
            secondaryMuscles: ["abdominals", "quadriceps", "lower back"],
            instructions: [
                "Lift a sandbag to your chest in a bear hug.",
                "Stand tall with your core braced.",
                "Walk for the set distance with short steps.",
                "Set it down with a flat back."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Trap_Bar_Shrug",
            name: "Trap Bar Shrug",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "barbell",
            primaryMuscles: ["traps"],
            secondaryMuscles: ["forearms"],
            instructions: [
                "Stand inside a loaded trap bar and grip the handles.",
                "Keep arms straight.",
                "Shrug your shoulders straight up toward your ears without rolling them.",
                "Lower slowly."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Ski_Erg",
            name: "Ski Erg",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["abdominals", "triceps", "quadriceps"],
            instructions: [
                "Stand facing the machine and grab both handles overhead.",
                "Pull the handles down toward your hips with straight arms, hinging at the hips.",
                "Return overhead with control.",
                "Keep a steady rhythm."
            ],
            category: "cardio",
            images: nil
        ),
        Exercise(
            id: "Paya_Assault_Bike",
            name: "Assault Bike",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["shoulders", "hamstrings"],
            instructions: [
                "Adjust the seat so your knee is slightly bent at the bottom.",
                "Grip the handles and pedal while pushing and pulling the arms.",
                "Settle into a steady pace or intervals.",
                "Keep your posture tall."
            ],
            category: "cardio",
            images: nil
        ),
        Exercise(
            id: "Paya_High_Knees",
            name: "High Knees",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["calves", "abdominals"],
            instructions: [
                "Stand tall with feet hip-width.",
                "Run in place driving your knees to hip height.",
                "Pump your arms.",
                "Stay light on the balls of your feet."
            ],
            category: "cardio",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Pike",
            name: "TRX Pike",
            force: "push",
            level: "expert",
            mechanic: "compound",
            equipment: "other",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders"],
            instructions: [
                "Place both feet in the straps with your hands on the floor under your shoulders in a plank, body in a straight line, glutes and abs braced.",
                "Keeping your legs straight, lift your hips straight up toward the ceiling, shifting your shoulders slightly back over your hands. The motion comes from the hips, not by bending the knees.",
                "Pause at the top, then lower back to plank without letting your lower back sag.",
                "Make sure the straps are anchored securely and your feet are snug so they cannot slip out.",
                "Who should avoid / regress: skip it with wrist, shoulder or lower back pain. Regress to a TRX Plank hold or a TRX knee tuck. Stop if your lower back sags or your shoulders feel pinched."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Hamstring_Curl",
            name: "TRX Hamstring Curl",
            force: "pull",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes", "abdominals"],
            instructions: [
                "Lie on your back with heels in the straps and hips lifted.",
                "Curl your heels toward your glutes.",
                "Keep your hips high.",
                "Extend slowly."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Chest_Fly",
            name: "TRX Chest Fly",
            force: "push",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders"],
            instructions: [
                "Face away from the anchor with handles in hand and lean forward.",
                "Start with arms wide and a slight bend in your elbows, keeping your hands in front of your shoulders.",
                "Bring your hands together in front of your chest.",
                "Return to the start with control."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Face_Pull",
            name: "TRX Face Pull",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["middle back"],
            instructions: [
                "Face the anchor holding the handles at chest height.",
                "Lean back slightly with arms extended.",
                "Pull the handles toward your face with elbows high.",
                "Return under control."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Biceps_Curl",
            name: "TRX Biceps Curl",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["biceps"],
            secondaryMuscles: [],
            instructions: [
                "Face the anchor, lean back, and hold the handles with palms up.",
                "Keep your elbows high and in front.",
                "Curl your hands toward your forehead.",
                "Lower slowly."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_TRX_Triceps_Extension",
            name: "TRX Triceps Extension",
            force: "push",
            level: "intermediate",
            mechanic: "isolation",
            equipment: "other",
            primaryMuscles: ["triceps"],
            secondaryMuscles: ["shoulders"],
            instructions: [
                "Face away from the anchor with arms extended at chest height and lean forward.",
                "Bend your elbows to lower your head between your hands.",
                "Extend your arms, keeping your elbows pointing forward.",
                "Keep your body in a straight line."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Kettlebell_Swing",
            name: "Kettlebell Swing",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "kettlebells",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "lower back"],
            instructions: [
                "Stand with feet slightly wider than shoulders with a kettlebell on the floor about a foot in front of you. Hinge at the hips, push your hips back, and grip the handle with both hands.",
                "Hike the bell back between your thighs, then drive your hips forward powerfully so the bell floats to about chest height. The arms guide it; the hips create the movement.",
                "Stand tall at the top with glutes squeezed and ribs down, then let the bell fall and hinge back so it swings between your thighs. Keep a flat back and do not squat the movement.",
                "Learn the Kettlebell Deadlift first. Who should avoid / regress: skip it with an acute lower back injury or disc flare-up; regress to the Kettlebell Deadlift or a Hip Hinge Wall Drill. Stop if your lower back rounds or aches."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Kettlebell_Halo",
            name: "Kettlebell Halo",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "kettlebells",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["triceps", "abdominals"],
            instructions: [
                "Stand tall holding a kettlebell upside down by the horns at chest height, elbows close to your body.",
                "Keeping your ribs down and glutes lightly squeezed, circle the bell around your head slowly, passing close to your face and the back of your neck.",
                "Reverse direction after a few reps. Keep the movement small and controlled with no leaning back.",
                "Use a light weight. Who should avoid / regress: use a smaller range or lighter weight with shoulder pain, and skip it with an unstable shoulder."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Kettlebell_Deadlift",
            name: "Kettlebell Deadlift",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "kettlebells",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes", "lower back"],
            instructions: [
                "Stand with feet about hip to shoulder width apart with a kettlebell between your feet, or slightly in front of you.",
                "Push your hips back with a slight knee bend, keep your back flat, and grip the handle with both hands.",
                "Drive through your feet and squeeze your glutes to stand tall, keeping the bell close to your body.",
                "Lower by pushing your hips back and let the bell touch the floor under control. A good first hinge pattern before swings. Who should avoid / regress: use a raised bell (on a block) if you cannot reach the floor with a flat back."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Dumbbell_Romanian_Deadlift",
            name: "Dumbbell Romanian Deadlift",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "dumbbell",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes", "lower back"],
            instructions: [
                "Stand tall holding a dumbbell in each hand in front of your thighs, palms facing you, feet hip width apart with soft knees.",
                "Push your hips straight back, sliding the dumbbells down close to your legs, keeping your back flat and your chest proud.",
                "Lower until you feel a strong hamstring stretch, usually around mid-shin, without rounding your back.",
                "Drive your hips forward to stand tall and squeeze your glutes. Who should avoid / regress: with back pain use lighter weights and a shorter range, or try the Hip Hinge Wall Drill first."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Hip_Hinge_Wall_Drill",
            name: "Hip Hinge Wall Drill",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["hamstrings"],
            secondaryMuscles: ["glutes", "lower back"],
            instructions: [
                "Stand about a foot in front of a wall with your back to it, feet hip width apart, knees slightly bent.",
                "Push your hips straight back to touch the wall behind you while keeping your back flat and your chest proud.",
                "Return to standing by driving your hips forward and squeezing your glutes.",
                "Move farther from the wall as the pattern improves. A safe way to learn the hinge for deadlifts, swings and back-friendly lifting."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Wall_Push_Up",
            name: "Wall Push-Up",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["triceps", "shoulders"],
            instructions: [
                "Stand an arm's length from a wall and place your hands on it at chest height, slightly wider than shoulder width.",
                "Keep your body in a straight line from head to heels and bend your elbows to bring your chest toward the wall.",
                "Press back to the start without locking your elbows hard.",
                "A joint-friendly starting point for beginners or people with wrist, shoulder or arthritis limitations. Progress to a Knee Push-Up or Incline Push-Up. Stop if you feel sharp joint pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Knee_Push_Up",
            name: "Knee Push-Up",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["triceps", "shoulders", "abdominals"],
            instructions: [
                "Start on your hands and knees with your hands slightly wider than shoulders and your body in a straight line from head to knees.",
                "Brace your core and lower your chest toward the floor with elbows about 45 degrees from your body.",
                "Press back up to the start without letting your hips sag.",
                "Progress to a full Pushups when you can complete 3 sets of 10-12 clean reps. Use a pad if your knees are sensitive."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Eccentric_Pull_Up",
            name: "Eccentric Pull-Up",
            force: "pull",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["biceps", "middle back", "forearms"],
            instructions: [
                "Use a box or jump to start at the top with your chin over the bar, shoulders pulled down and back.",
                "Lower yourself slowly over 3-5 seconds until your arms are straight, keeping your core braced.",
                "Step back up and repeat. Do not drop or let go into the bottom.",
                "A progression toward the first full Pullups. Who should avoid / regress: with shoulder pain or elbow tendon pain, use a band-assisted pull-up or the Assisted Pull-Up Machine."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Assisted_Pistol_Squat",
            name: "Assisted Pistol Squat",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings"],
            instructions: [
                "Hold onto a suspension trainer, door frame or a sturdy pole at about chest height, standing on one leg with the other leg extended in front.",
                "Lower into a single-leg squat as deep as you can control with your heel down and knee tracking over your toes, using your hands for just enough help.",
                "Push through your whole foot to stand, reducing the help from your arms over time.",
                "Who should avoid / regress: with knee pain, limit your depth or use a Box Squat to a bench first. Stop if you feel sharp knee pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Terminal_Knee_Extension",
            name: "Terminal Knee Extension",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: [],
            instructions: [
                "Loop a resistance band around a sturdy anchor at knee height and step into it so the band sits behind your knee.",
                "Stand with your knee slightly bent, facing the anchor, and straighten your knee fully by squeezing your quad.",
                "Hold the end position for a second, then bend the knee a little with control.",
                "A gentle knee-rehab option used to rebuild quad control. Use light tension and stop if you feel sharp knee pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Straight_Leg_Raise",
            name: "Straight Leg Raise",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["abdominals"],
            instructions: [
                "Lie on your back with one knee bent and foot flat, and the other leg straight.",
                "Tighten the thigh of the straight leg to lock the knee, then lift the leg to the height of the bent knee.",
                "Hold for a second, then lower slowly.",
                "A low-load knee and hip rehab exercise. Who should avoid / regress: if your lower back arches or you feel hip flexor strain, keep the leg lower and brace your core. Stop if you feel sharp pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Spanish_Squat",
            name: "Spanish Squat",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "bands",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Loop a heavy resistance band around a sturdy post at knee height and step into it so the band sits behind both knees, then walk back until the band is taut.",
                "Sit back into a squat with your torso upright and shins vertical so the band supports your weight.",
                "Hold for 20-45 seconds, or do slow reps, keeping your heels down.",
                "Clinicians use it to load the quads with less knee shear. Evidence for patellar tendon pain is limited and mixed (uncertain). Stop if you feel sharp knee pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Lateral_Step_Down",
            name: "Lateral Step-Down",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes"],
            instructions: [
                "Stand on a low step or stair on one leg with the other foot hanging off the edge, hands on your hips or lightly holding a rail.",
                "Bend your standing knee to lower the other heel toward the floor, keeping your knee in line with your second toe and your pelvis level.",
                "Tap the heel lightly and push through the standing foot back up.",
                "A common knee-control exercise. Stop if the knee caves inward or you feel sharp pain; use a lower step."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Wall_Slide",
            name: "Wall Slide",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["traps"],
            instructions: [
                "Stand with your back and forearms against a wall, elbows bent at 90 degrees at shoulder height.",
                "Keeping your forearms and wrists against the wall, slide your arms upward as far as you can without shrugging or arching your back.",
                "Slowly slide back down with your shoulder blades staying down and back.",
                "A shoulder-friendly scapular control drill. Stop if you feel pinching or tingling."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Prone_T_Raise",
            name: "Prone T-Raise",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["shoulders", "traps"],
            instructions: [
                "Lie face down on the floor or an incline bench with your arms out to the sides at shoulder height, thumbs pointing to the ceiling.",
                "Squeeze your shoulder blades together and lift your arms off the floor without lifting your chest or arching your lower back.",
                "Pause for a second and lower slowly.",
                "Use no weight at first. Stop if you feel neck strain or lower back discomfort."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Pendulum_Shoulder_Swing",
            name: "Pendulum Shoulder Swing",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: [],
            instructions: [
                "Stand beside a table, resting one hand on it, and lean forward slightly so your other arm hangs down relaxed.",
                "Gently sway your body so your hanging arm swings in small circles, front to back and side to side, with no muscular effort.",
                "Do 30-60 seconds in each direction, then switch arms.",
                "A gentle mobility drill used in shoulder rehab. Who should avoid / regress: not a strengthening exercise; stop if you feel sharp pain."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Scapular_Push_Up",
            name: "Scapular Push-Up",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders", "abdominals"],
            instructions: [
                "Start in a high plank (or on your knees) with straight arms and hands under your shoulders.",
                "Without bending your elbows, let your chest sink between your shoulder blades, then push the floor away to spread them apart.",
                "Move only through the shoulder blades. Keep your body straight.",
                "Trains the serratus anterior, which helps keep the shoulder stable. Stop if you feel sharp shoulder or wrist pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Glute_Bridge_March",
            name: "Glute Bridge March",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "abdominals"],
            instructions: [
                "Lie on your back with your knees bent and feet flat, and raise your hips into a bridge.",
                "Without letting your hips drop or rotate, lift one foot a few centimeters and lower it, then the other.",
                "Keep your glutes squeezed and ribs down throughout.",
                "Who should avoid / regress: if your lower back arches or your hamstrings cramp, use a smaller bridge or skip the march and do a standard bridge."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Plank_Shoulder_Tap",
            name: "Plank Shoulder Tap",
            force: "static",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders", "chest"],
            instructions: [
                "Start in a high plank with your feet wider than hip width for stability, hands under your shoulders.",
                "Brace your core and lift one hand to tap the opposite shoulder, keeping your hips from rocking side to side.",
                "Return the hand and alternate.",
                "A core anti-rotation exercise. Regress to a Knee Push-Up position or an incline plank. Stop if you feel wrist pain or your lower back sags."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Half_Kneeling_Pallof_Press",
            name: "Half-Kneeling Pallof Press",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders"],
            instructions: [
                "Set a cable or band at chest height. Kneel on the knee farthest from the anchor with the other foot forward, side-on to the anchor.",
                "Hold the handle at your chest with both hands, then press it straight out in front of you without letting your torso rotate toward the anchor.",
                "Hold for a second, bring it back to your chest and repeat before switching sides.",
                "A core anti-rotation exercise. Keep your ribs down and hips square. Use a pad under your knee if it is uncomfortable."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Single_Leg_Calf_Raise",
            name: "Single-Leg Calf Raise",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["calves"],
            secondaryMuscles: [],
            instructions: [
                "Stand on the edge of a step on one foot, holding a rail or wall for balance, heel hanging off the edge.",
                "Lower your heel below the step for a gentle stretch, then rise as high as you can onto your toes.",
                "Pause at the top and lower slowly. Repeat on the other leg.",
                "Add a dumbbell when it gets easy. Who should avoid / regress: with Achilles pain, reduce range and speed and use two legs. Stop if you feel sharp pain in the heel or Achilles."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Bodyweight_Reverse_Lunge",
            name: "Bodyweight Reverse Lunge",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "hamstrings"],
            instructions: [
                "Stand tall with your hands on your hips or holding a support.",
                "Step one foot back and lower until both knees are about 90 degrees, with your front shin vertical and torso upright.",
                "Push through the front heel to return to standing. Alternate sides.",
                "Usually easier on the knees than a forward lunge because the shin stays vertical. Use a smaller step or a hand support if balance is limited."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Eccentric_Wrist_Extension",
            name: "Eccentric Wrist Extension",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "dumbbell",
            primaryMuscles: ["forearms"],
            secondaryMuscles: [],
            instructions: [
                "Sit with your forearm resting on a table, palm facing down, wrist hanging off the edge, holding a very light dumbbell.",
                "Use your other hand to lift the wrist up, then let the working wrist lower slowly over about 3-4 seconds.",
                "Repeat for 10-15 slow reps, then switch arms.",
                "Often used for tennis elbow rehab. Evidence is mixed (uncertain). Stop if you feel sharp elbow pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Chin_Tuck",
            name: "Chin Tuck",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["neck"],
            secondaryMuscles: [],
            instructions: [
                "Sit or stand tall, looking straight ahead, or lie on your back with a small towel under your head.",
                "Gently glide your chin straight back, as if making a double chin, without tilting your head up or down.",
                "Hold for 5 seconds and relax. Repeat for 10 reps.",
                "A very gentle neck-safe exercise for deep neck flexors. Stop if you feel dizziness, tingling or pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cat_Cow",
            name: "Cat Cow",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["lower back"],
            secondaryMuscles: ["abdominals"],
            instructions: [
                "Start on your hands and knees with your hands under your shoulders and knees under your hips.",
                "Inhale as you let your belly drop and look slightly forward (cow). Exhale as you round your spine and tuck your chin (cat).",
                "Move slowly through a comfortable range for 8-12 breaths.",
                "A gentle spinal mobility drill, often comfortable with back stiffness. Stop if you feel sharp pain or numbness."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Thoracic_Rotation_Open_Book",
            name: "Thoracic Rotation (Open Book)",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["middle back"],
            secondaryMuscles: ["shoulders", "abdominals"],
            instructions: [
                "Lie on your side with your knees bent at 90 degrees and stacked, arms out in front with palms together.",
                "Keeping your knees together, lift the top arm and rotate it open toward the floor behind you, following it with your eyes.",
                "Pause, then return. Do 8-10 reps per side.",
                "Mobilizes the upper back and shoulders. Stop if you feel pinching in the shoulder or lower back."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Thread_the_Needle",
            name: "Thread the Needle",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["middle back"],
            instructions: [
                "Start on all fours with your hands under your shoulders and knees under your hips.",
                "Slide one arm along the floor under your chest toward the opposite side, letting your shoulder and ear lower toward the floor.",
                "Hold for a few breaths, then return and reach that arm toward the ceiling. Switch sides.",
                "A gentle shoulder and thoracic mobility stretch. Use a pillow under your shoulder if the position is uncomfortable."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_90_90_Hip_Switch",
            name: "90/90 Hip Switch",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["adductors"],
            instructions: [
                "Sit on the floor with your knees bent at 90 degrees and both knees dropped to the same side, front shin in front of you and back shin to the side.",
                "Sit tall, then rotate your knees to the other side without using your hands to push if possible.",
                "Move slowly and keep your chest tall. Do 6-10 slow switches.",
                "A hip rotation mobility drill. Who should avoid / regress: with knee or hip pain, reduce the range, sit on a cushion or skip the transition. Stop if you feel pinching at the hip."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Deep_Squat_Hold",
            name: "Deep Squat Hold",
            force: "static",
            level: "beginner",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["glutes", "adductors"],
            instructions: [
                "Stand with your feet slightly wider than shoulder width and toes turned out slightly.",
                "Sit down into a deep squat, keeping your heels on the floor and your chest up, holding a doorframe or pole for support if needed.",
                "Push your elbows against your knees to open your hips, and hold for 20-60 seconds.",
                "If your heels lift, put a small plate or folded towel under them. Who should avoid / regress: with knee pain, use a shallow range. Stop if you feel sharp knee pain."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Ankle_Knee_to_Wall_Mobilization",
            name: "Ankle Knee-to-Wall Mobilization",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["calves"],
            secondaryMuscles: [],
            instructions: [
                "Stand facing a wall with one foot a few centimeters from it, the other foot behind you.",
                "Keeping your heel on the floor, bend the knee forward to touch the wall, in line with your second toe.",
                "Move the foot back a little at a time to find your limit. Do 10 slow reps per ankle.",
                "Used to improve ankle dorsiflexion for squatting. Stop if you feel pinching at the front of the ankle."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Resistance_Band_Face_Pull",
            name: "Resistance Band Face Pull",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "bands",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["middle back", "traps"],
            instructions: [
                "Anchor a band at about face height and hold the ends with both hands, arms straight, stepping back for tension.",
                "Pull the ends toward your face, with your elbows high and wide, rotating your hands outward at the end.",
                "Squeeze your shoulder blades together and return slowly.",
                "A shoulder-friendly rear-delt exercise. Keep your ribs down and don't lean back."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_McGill_Curl_Up",
            name: "McGill Curl-Up",
            force: "static",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: [],
            instructions: [
                "Lie on your back with one knee bent and the other leg straight, hands under the curve of your lower back to keep a neutral spine.",
                "Brace your abs gently and lift your head and shoulders slightly off the floor, keeping your neck in line with your spine.",
                "Hold for 7-10 seconds, breathing normally, then lower. Switch the bent leg after each set.",
                "A back-friendly core exercise popularized by Stuart McGill; it limits spinal flexion. Stop if you feel back pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Prone_Press_Up",
            name: "Prone Press-Up",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["lower back"],
            secondaryMuscles: ["abdominals"],
            instructions: [
                "Lie face down with your hands under your shoulders and legs relaxed.",
                "Press through your hands to lift your upper body while your hips stay on the floor, relaxing your back.",
                "Hold for 1-2 seconds, then lower slowly. Repeat 8-10 times.",
                "Who should avoid / regress: do this only if it eases or centralizes your symptoms, and skip it if it causes leg pain, numbness or worse back pain. Stop if symptoms increase. Check with a clinician if unsure."
            ],
            category: "stretching",
            images: nil
        ),
        Exercise(
            id: "Paya_Seated_Marching",
            name: "Seated Marching",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "body only",
            primaryMuscles: ["quadriceps"],
            secondaryMuscles: ["abdominals"],
            instructions: [
                "Sit tall on the edge of a sturdy chair with your feet flat and hands on the seat or armrests.",
                "Lift one knee toward your chest, pause for a second, then lower it with control.",
                "Alternate legs for 20-30 total reps.",
                "A low-impact hip flexor and balance exercise suitable for arthritis or limited-mobility users. Stop if you feel sharp hip or knee pain."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Bear_Crawl",
            name: "Bear Crawl",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "body only",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders", "quadriceps", "chest"],
            instructions: [
                "Start on your hands and toes with your knees hovering about 5 cm above the floor, back flat, hands under shoulders.",
                "Move opposite hand and foot forward together, keeping your hips low and level and your core braced.",
                "Crawl forward 5-10 steps, then backward. Keep your steps small.",
                "Who should avoid / regress: with wrist, shoulder or knee pain, shorten the distance or use a Bird Dog. Stop if your lower back sags."
            ],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Hip_Abduction_Machine",
            name: "Hip Abduction Machine (Glute Abductor)",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["abductors"],
            secondaryMuscles: ["glutes"],
            instructions: ["Sit with your back against the pad and set the pads against the outside of your knees.", "Press your knees apart in a smooth motion, keeping your hips on the seat.", "Pause briefly at the widest point.", "Return slowly without letting the weight stack touch down."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Hip_Adduction_Machine",
            name: "Hip Adduction Machine",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["adductors"],
            secondaryMuscles: [],
            instructions: ["Sit with your back against the pad and place your legs against the inside pads, set to a comfortable start width.", "Squeeze your knees together smoothly.", "Pause briefly at the end.", "Return slowly under control."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cable_Glute_Kickback",
            name: "Cable Glute Kickback",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings"],
            instructions: ["Attach an ankle cuff to a low cable and face the machine, holding the frame.", "Keep your core braced and kick the working leg straight back, leading with the heel.", "Squeeze the glute at the top without arching your lower back.", "Return slowly and repeat, then switch legs."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Standing_Cable_Hip_Abduction",
            name: "Standing Cable Hip Abduction",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["abductors"],
            secondaryMuscles: ["glutes"],
            instructions: ["Attach an ankle cuff to a low cable and stand side-on to the machine, holding the frame.", "Lift the outside leg out to the side without leaning.", "Pause at the top.", "Lower slowly and repeat, then switch legs."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Chest_Press_Machine",
            name: "Chest Press Machine",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["triceps", "shoulders"],
            instructions: ["Adjust the seat so the handles line up with the middle of your chest.", "Press the handles forward until your arms are almost straight.", "Keep your shoulder blades back and down.", "Return slowly until you feel a stretch across the chest."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Incline_Chest_Press_Machine",
            name: "Incline Chest Press Machine",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders", "triceps"],
            instructions: ["Set the seat so the handles start at upper-chest height.", "Press up and forward until your arms are almost straight.", "Keep your back against the pad.", "Lower slowly under control."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Shoulder_Press_Machine",
            name: "Shoulder Press Machine",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["shoulders"],
            secondaryMuscles: ["triceps"],
            instructions: ["Set the seat so the handles start at about ear height.", "Press overhead until your arms are almost straight.", "Keep your ribs down and back against the pad.", "Lower slowly to the start."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Back_Extension_Machine",
            name: "Back Extension Machine",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "machine",
            primaryMuscles: ["lower back"],
            secondaryMuscles: ["glutes", "hamstrings"],
            instructions: ["Set the pad so it sits just below your hip bones.", "Lower your torso under control with a flat back.", "Raise until your body forms a straight line, without over-arching.", "Pause briefly and repeat."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Low_Cable_Fly",
            name: "Low Cable Fly",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["chest"],
            secondaryMuscles: ["shoulders"],
            instructions: ["Set both pulleys low and stand in the middle holding the handles, with a slight bend in your elbows.", "Raise your arms in an arc up to chest height.", "Squeeze your chest at the top.", "Lower slowly along the same arc."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Triceps_Dip_Machine",
            name: "Triceps Dip Machine",
            force: "push",
            level: "beginner",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["triceps"],
            secondaryMuscles: ["chest", "shoulders"],
            instructions: ["Sit upright and grip the handles beside your hips.", "Press down until your arms are straight.", "Keep your shoulders down.", "Return slowly under control."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Overhead_Cable_Triceps_Extension",
            name: "Overhead Cable Triceps Extension",
            force: "push",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["triceps"],
            secondaryMuscles: [],
            instructions: ["Attach a rope to a low or mid cable and face away from the machine, holding it behind your head.", "Keep your upper arms close to your ears and extend your elbows forward and up.", "Squeeze the triceps at full extension.", "Return slowly until you feel a stretch."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Smith_Machine_Hip_Thrust",
            name: "Smith Machine Hip Thrust",
            force: "push",
            level: "intermediate",
            mechanic: "compound",
            equipment: "machine",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "quadriceps"],
            instructions: ["Sit with your upper back against a bench and the bar over your hips, using a pad.", "Drive through your heels and lift your hips until your torso is level.", "Squeeze the glutes at the top without over-arching.", "Lower under control."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cable_Pull_Through",
            name: "Cable Pull-Through",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["glutes"],
            secondaryMuscles: ["hamstrings", "lower back"],
            instructions: ["Face away from a low cable with a rope between your legs.", "Push your hips back with a flat spine and soft knees.", "Drive your hips forward and squeeze the glutes at the top.", "Keep your arms long throughout."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cable_Pullover",
            name: "Cable Pullover",
            force: "pull",
            level: "beginner",
            mechanic: "isolation",
            equipment: "cable",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["triceps"],
            instructions: ["Stand facing a high cable with a straight bar, arms extended, slight forward lean.", "Pull the bar down in an arc to your thighs, keeping your arms almost straight.", "Squeeze your lats.", "Return slowly until you feel a stretch."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Cable_Woodchop",
            name: "Cable Woodchop",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["abdominals"],
            secondaryMuscles: ["shoulders"],
            instructions: ["Set a cable high and stand side-on, holding the handle with both hands.", "Rotate your torso and pull the handle diagonally down across your body.", "Pivot your back foot and keep your arms long.", "Return slowly and repeat on both sides."],
            category: "strength",
            images: nil
        ),
        Exercise(
            id: "Paya_Neutral_Grip_Lat_Pulldown",
            name: "Neutral-Grip Lat Pulldown",
            force: "pull",
            level: "beginner",
            mechanic: "compound",
            equipment: "cable",
            primaryMuscles: ["lats"],
            secondaryMuscles: ["biceps", "middle back"],
            instructions: ["Attach a neutral-grip handle and sit with your thighs under the pads.", "Pull the handle to your upper chest with your elbows close to your sides.", "Squeeze your lats at the bottom.", "Return slowly to full arm extension."],
            category: "strength",
            images: nil
        )
    ]
}
