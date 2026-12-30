import Foundation

// MARK: - Exercise Library Matcher
// Maps a program/template exercise name to the closest library Exercise
// so users can see form images for any exercise in their plan.

@MainActor
enum ExerciseLibraryMatcher {

    private struct CacheEntry {
        let exercise: Exercise?
    }

    private static var matchCache: [String: CacheEntry] = [:]
    private static let matchCacheLimit = 512

    private static func cache(_ exercise: Exercise?, for key: String) {
        if matchCache.count >= matchCacheLimit {
            matchCache.removeAll(keepingCapacity: true)
        }
        matchCache[key] = CacheEntry(exercise: exercise)
    }

    /// Manual aliases for our template names → library-friendly search phrases.
    static let aliases: [String: String] = [
        "waiter walk": "overhead carry",
        "band pushdown": "resistance band pushdown",
        "band curl": "resistance band curl",
        "tibialis bar raise": "tibialis raise",
        "cable fly": "cable crossover",
        "barbell bench press": "barbell bench press - medium grip",
        "jump rope (or step-ups)": "rope jumping",
        "walking lunge": "bodyweight walking lunge",
        "machine chest press": "machine bench press",
        "hammer strength chest press": "leverage chest press",
        "machine incline press": "leverage incline chest press",
        "incline machine press": "leverage incline chest press",
        "decline machine press": "leverage decline chest press",
        "high cable crossover": "cable crossover",
        "butterfly machine": "butterfly",
        "push-up": "pushups",
        "push-up — weighted or deficit": "pushups",
        "weighted push-up": "pushups",
        "diamond push-up": "push-ups - close triceps position",
        "dips": "dips - triceps version",
        "chest dip": "dips - chest version",
        "triceps dip": "dips - triceps version",
        "weighted dip": "dips - chest version",
        "machine dip": "dip machine",
        "resistance band chest press": "bench press - with bands",
        "pull-up": "pullups",
        "weighted pull-up": "pullups",
        "negative pull-up": "pullups",
        "neutral-grip pull-up": "pullups",
        "barbell row": "bent over barbell row",
        "bent-over row": "bent over barbell row",
        "bent over row": "bent over barbell row",
        "t-bar row": "t-bar row with handle",
        "hammer strength row": "leverage iso row",
        "machine row": "leverage iso row",
        "seated row machine": "leverage iso row",
        "seated cable row": "seated cable rows",
        "single-arm cable row": "seated one-arm cable pulley rows",
        "trx row": "suspended row",
        "suspension row": "suspended row",
        "chest-supported row": "dumbbell incline row",
        "chest-supported dumbbell row": "dumbbell incline row",
        "neutral-grip pulldown": "v-bar pulldown",
        "reverse-grip lat pulldown": "underhand cable pulldowns",
        "close-grip lat pulldown": "close-grip front lat pulldown",
        "single-arm lat pulldown": "one arm lat pulldown",
        "dumbbell pullover": "straight-arm dumbbell pullover",
        "hyperextension": "hyperextensions (back extensions)",
        "barbell shrug": "barbell shrug",
        "smith machine shrug": "smith machine behind the back shrug",
        "rear delt / mid-back machine": "reverse machine flyes",
        "overhead barbell press": "standing military press",
        "seated barbell shoulder press": "seated barbell military press",
        "machine shoulder press": "machine shoulder (military) press",
        "db lateral raise": "side lateral raise",
        "dumbbell lateral raise": "side lateral raise",
        "band lateral raise": "lateral raise - with bands",
        "cable lateral raise": "cable seated lateral raise",
        "cable front raise": "front cable raise",
        "cable rope front raise": "front cable raise",
        "db front raise": "front dumbbell raise",
        "plate front raise": "front plate raise",
        "db arnold press": "arnold dumbbell press",
        "arnold press": "arnold dumbbell press",
        "upright row": "upright barbell row",
        "cable upright row": "upright cable row",
        "cable rope face pull": "face pull",
        "band face pull": "face pull",
        "trx face pull": "face pull",
        "landmine shoulder press": "landmine press",
        "band pull-apart": "band pull apart",
        "reverse pec deck": "reverse machine flyes",
        "rear delt fly": "reverse machine flyes",
        "bent-over dumbbell rear delt raise": "bent over dumbbell rear delt raise with head on bench",
        "db curl": "dumbbell bicep curl",
        "dumbbell curl": "dumbbell bicep curl",
        "hammer curl": "hammer curls",
        "cable curl": "standing biceps cable curl",
        "db preacher curl": "one arm dumbbell preacher curl",
        "concentration curl": "concentration curls",
        "reverse ez bar curl": "reverse barbell curl",
        "reverse curl": "reverse barbell curl",
        "ez bar skull crusher": "ez-bar skullcrusher",
        "skull crusher": "ez-bar skullcrusher",
        "dumbbell skull crusher": "lying dumbbell tricep extension",
        "overhead triceps extension": "standing dumbbell triceps extension",
        "overhead dumbbell triceps extension": "standing dumbbell triceps extension",
        "single-arm cable pushdown": "cable one arm tricep extension",
        "triceps kickback": "tricep dumbbell kickback",
        "close-grip bench press": "close-grip barbell bench press",
        "close-grip barbell bench press": "close-grip barbell bench press",
        "triceps pushdown": "triceps pushdown",
        "straight-bar pushdown": "triceps pushdown",
        "wrist curl": "seated palm-up barbell wrist curl",
        "reverse wrist curl": "seated palms-down barbell wrist curl",
        "behind-the-back wrist curl": "standing palms-up barbell behind the back wrist curl",
        "dead hang": "one handed hang",
        "farmer's carry": "farmer's walk",
        "hand gripper squeeze": "standing olympic plate hand squeeze",
        "barbell back squat": "barbell squat",
        "machine hack squat": "hack squat",
        "single-leg press": "leg press",
        "leg extension": "leg extensions",
        "forward lunge": "dumbbell lunges",
        "reverse lunge": "dumbbell rear lunge",
        "dumbbell lunge": "dumbbell lunges",
        "step-up": "dumbbell step ups",
        "sumo squat": "plie dumbbell squat",
        "lateral lunge": "lateral lunge",
        "bulgarian split squat": "bulgarian split squat",
        "single-leg rdl (bodyweight)": "kettlebell one-legged deadlift",
        "single-leg romanian deadlift": "kettlebell one-legged deadlift",
        "dumbbell romanian deadlift": "romanian deadlift",
        "stiff-leg deadlift": "stiff-legged barbell deadlift",
        "lying leg curl": "lying leg curls",
        "glute-ham raise": "glute ham raise",
        "glute bridge": "butt lift (bridge)",
        "hip thrust": "barbell hip thrust",
        "single-leg hip thrust": "single leg glute bridge",
        "cable kickback": "one-legged cable kickback",
        "glute kickback machine": "glute kickback",
        "donkey kick": "glute kickback",
        "hip abduction machine": "thigh abductor",
        "hip adduction machine": "thigh adductor",
        "cable hip abduction": "cable hip adduction",
        "lateral band walk": "banded lateral walk",
        "banded glute bridge": "hip lift with band",
        "standing calf raise": "standing calf raises",
        "leg press calf raise": "calf press on the leg press machine",
        "donkey calf raise": "donkey calf raises",
        "crunch": "crunches",
        "side plank": "side bridge",
        "ab wheel rollout": "ab roller",
        "hanging leg raise": "hanging leg raise",
        "captain's chair leg raise": "knee/hip raise on parallel bars",
        "bicycle crunch": "air bike",
        "cable woodchop": "standing cable wood chop",
        "woodchop": "standing cable wood chop",
        "wood chop": "standing cable wood chop",
        "weighted plank": "plank",
        "landmine rotation": "landmine 180's",
        "neck curl": "lying face up plate neck resistance",
        "neck flexion": "lying face up plate neck resistance",
        "neck extension": "lying face down plate neck resistance",
        "lateral neck flexion": "isometric neck exercise - sides",
        "neck harness": "seated head harness neck resistance",
        "sled pull": "sled drag - harness",
        "prowler push": "sled push",
        "yoke carry": "yoke walk",
        "battle ropes": "battling ropes",
        "treadmill incline walk": "walking, treadmill",
        "treadmill": "running, treadmill",
        "stationary bike": "bicycling, stationary",
        "spin bike": "bicycling, stationary",
        "cycling": "bicycling",
        "rowing machine": "rowing, stationary",
        "stair climber": "stairmaster",
        "trx push-up": "suspended push-up",
        "trx squat": "suspended split squat",
        "kettlebell front squat": "front squats with two kettlebells",
        "kettlebell goblet squat": "goblet squat",
        "goblet squat — heavy": "goblet squat",
        "goblet squat heavy": "goblet squat",
        "incline db press 30°": "incline dumbbell press",
        "seated db shoulder press — 30° back": "seated dumbbell press",
        "seated db shoulder press 30°": "seated dumbbell press",
        "lat pulldown — neutral grip": "lat pulldown",
        "lat pulldown neutral": "lat pulldown",
        "face pulls — rope": "face pull",
        "face pulls": "face pull",
        "cable fly — mid height": "cable fly",
        "cable fly mid": "cable crossover",
        "rope pushdown": "triceps pushdown rope",
        "triceps rope pushdown": "triceps pushdown rope",
        "overhead cable tricep extension": "cable overhead triceps extension",
        "overhead cable extension": "cable overhead triceps extension",
        "seated cable row — wide grip": "seated cable row",
        "seated cable row wide": "seated cable row",
        "hip thrust — barbell": "barbell hip thrust",
        "one-arm db row": "one-arm dumbbell row",
        "one-arm db row heavy": "one-arm dumbbell row",
        "ez bar curl": "ez-bar curl",
        "leg press heavy": "leg press",
        "hanging knee raise": "hanging knee raise",
        "seated calf raise": "seated calf raise",
        "romanian deadlift": "romanian deadlift",
        "seated leg curl": "seated leg curl",
        "plank": "plank",
        "45° back extension": "hyperextensions (back extensions)",
        "back extension": "hyperextensions (back extensions)",
        "ab wheel": "ab roller",
        "barbell ohp": "standing military press",
        "overhead press": "standing military press",
        "battle rope": "battling ropes",
        "battle rope (or fast punches)": "battling ropes",
        "db fly — flat": "dumbbell flyes",
        "flat db press": "dumbbell bench press",
        "deficit rdl": "romanian deadlift from deficit",
        "jump rope": "rope jumping",
        "kettlebell swing (or fast squats)": "one-arm kettlebell swings",
        "kettlebell swing": "one-arm kettlebell swings",
        "lat pull-down — wide grip": "lat pulldown",
        "meadows row": "bent over one-arm long bar row",
        "single-leg calf raise (bodyweight)": "calf raise on a dumbbell",
        "single-leg calf raise": "calf raise on a dumbbell",
    ]

    private static func normalize(_ s: String) -> [String] {
        let lowered = s.lowercased()
            .replacingOccurrences(of: "—", with: " ")
            .replacingOccurrences(of: "·", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        let stopwords: Set<String> = [
            "heavy", "light", "30°", "45°", "mid", "wide", "neutral",
            "grip", "back", "height", "or", "deficit", "the", "a"
        ]
        return lowered
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !stopwords.contains($0) }
            .map { $0 == "db" ? "dumbbell" : $0 }
    }

    /// Best library match for a program exercise name, or nil if nothing plausible.
    static func match(name: String) -> Exercise? {
        let db = ExerciseDatabase.shared
        guard db.isLoaded, !db.exercises.isEmpty else { return nil }
        // Dec 30: a removed duplicate's name (history, programs, swaps) opens the kept copy.
        if let keeper = ExerciseDuplicates.keeper(for: name), keeper.lowercased() != name.lowercased() {
            return match(name: keeper)
        }

        let cacheKey = name.lowercased()
        if let cached = matchCache[cacheKey] {
            return cached.exercise
        }

        // Verified free-exercise-db equivalents for exercises that otherwise
        // only exist photo-less in SupplementalExercises.
        if let override = ExerciseImageOverrides.exercise(for: name) {
            cache(override, for: cacheKey)
            return override
        }

        // Verified third-party photos (ExerciseImageSources): exact name match
        // takes precedence over fuzzy matching.
        if ExerciseImageSources.source(for: name) != nil,
           let exact = db.exercises.first(where: { $0.name.lowercased() == cacheKey }) {
            cache(exact, for: cacheKey)
            return exact
        }

        // Alias pass first
        let searchName = aliases[cacheKey] ?? name

        let queryTokens = Set(normalize(searchName))
        guard !queryTokens.isEmpty else {
            cache(nil, for: cacheKey)
            return nil
        }

        var best: (exercise: Exercise, score: Double)? = nil

        for exercise in db.exercises {
            let candidateTokens = Set(normalize(exercise.name))
            guard !candidateTokens.isEmpty else { continue }

            let overlap = queryTokens.intersection(candidateTokens).count
            guard overlap > 0 else { continue }

            // Jaccard-ish score, small boost for recommended entries
            var score = Double(overlap) / Double(queryTokens.union(candidateTokens).count)
            if exercise.isRecommended { score += 0.08 }
            // Strong boost for exact containment
            if exercise.name.lowercased().contains(searchName.lowercased()) { score += 0.3 }

            if score > (best?.score ?? 0) {
                best = (exercise, score)
            }
        }

        // Require a minimum plausibility to avoid nonsense matches
        guard let result = best, result.score >= 0.4 else {
            cache(nil, for: cacheKey)
            return nil
        }
        cache(result.exercise, for: cacheKey)
        return result.exercise
    }
}//
//  ExerciseLibraryMatcher.swift
//  Paya
//
//  Created by Emin Huseynzade on 13.07.26.
//

