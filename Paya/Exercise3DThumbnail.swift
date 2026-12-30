import SwiftUI
import UIKit
import Paya3D

// MARK: - Dec 25: exercise pictures in the library ("broad view")
//
// Emin: "Find a way to provide visual (3d or something) for the exercises missing visual and some
// 3d existing visual are not visible in broad view". See docs/EXERCISE-VISUALS-25DEC.md.
//
// 1. PayaIllustrationAssets: a "Paya_" id only counts as a drawing when Assets really has it.
// 2. Exercise3DExtraNames: 109 hand-checked 3D clips for exercises that had no picture at all.
// 3. Exercise3DThumbnail: the list shows a still picture of the 3D model. It is rendered once,
//    one exercise at a time, then kept in memory and on disk. Live 3D stays on the detail page,
//    so scrolling never runs more than one 3D view.

// MARK: 1. Bundled drawing check

/// Is there an image set with this name in Assets.xcassets? Answer kept, so each name is checked once.
nonisolated enum PayaIllustrationAssets {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: Bool] = [:]

    static func exists(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let hit = known[name] { return hit }
        let found = UIImage(named: name) != nil
        known[name] = found
        return found
    }
}

// MARK: 2. More 3D clips (hand-checked against the 3D catalog, Dec 25)

/// Paya exercise name -> 3D catalog id. Read by Exercise3DStore.exercise(for:).
enum Exercise3DExtraNames {
    static let map: [String: String] = [
        // Same movement.
        // Dec 30: kept copies of removed duplicates get the removed copy's 3D clip (ExerciseDuplicates).
        "Machine Bench Press": "machine-chest-press",
        "Thigh Adductor": "machine-hip-adduction",
        "45-Degree Hip Extension": "machine-45-degree-back-extension", // Machine 45 Degree Back Extension
        "90/90 Hip Switch": "90-90-hip-switches", // 90/90 Hip Switches
        "Assisted Pull-Up Machine": "machine-assisted-pull-up", // Machine Assisted Pull Up
        "Back Extension Machine": "machine-back-extension", // Machine Back Extension
        "Bicycle Crunch": "bicycle-crunches", // Bicycle Crunches
        "Cable Glute Kickback": "cable-kickback", // Cable Kickback
        "Cable Pullover": "cable-rope-pullover", // Cable Rope Pullover
        "Cable Woodchop": "cable-wood-chopper", // Cable Wood Chopper
        "Cat Cow": "cat-camel", // Cat Camel
        "Chest Press Machine": "machine-chest-press", // Machine Chest Press
        "Chin Tuck": "seated-chin-tuck-neck-retraction", // Seated Chin Tuck Neck Retraction
        "Deficit Reverse Lunge": "bodyweight-deficit-reverse-lunge", // Bodyweight Deficit Reverse Lunge
        "Double Unders": "jump-rope", // Jump Rope
        "Dragon Flag": "bench-dragon-flag", // Bench Dragon Flag
        "Dumbbell Clean and Press": "dumbbell-single-arm-clean-and-press", // Dumbbell Single Arm Clean And Press
        "Dumbbell Snatch": "single-arm-dumbbell-snatch", // Single Arm Dumbbell Snatch
        "Front-to-Back Leg Swing": "leg-swings-front-to-back", // Leg Swings (Front to Back)
        "Gorilla Row": "kettlebell-gorilla-row", // Kettlebell Gorilla Row
        "Heel Walk": "heel-and-toe-walks", // Heel and Toe Walks
        "Hip Abduction Machine (Glute Abductor)": "machine-hip-abduction", // Machine Hip Abduction
        "Hip Adduction Machine": "machine-hip-adduction", // Machine Hip Adduction
        "Incline Chest Press Machine": "incline-machine-chest-press", // Incline Machine Chest Press
        "Iso-Lateral Low Row": "hammer-strength-iso-lateral-row", // Hammer Strength Iso-Lateral Row
        "Jefferson Curl": "barbell-spinal-jefferson-curl", // Barbell Spinal Jefferson Curl
        "Knee Push-Up": "bodyweight-knee-push-ups", // Bodyweight Knee Push Ups
        "Kroc Row": "dumbbell-row-unilateral", // Dumbbell Row Unilateral
        "L-Sit": "l-sit-hold-parallel-bars", // L-Sit Hold Parallel Bars
        "Landmine Row": "landmine-t-bar-rows", // Landmine T Bar Rows
        "Lateral Step-Down": "single-leg-step-down", // Single-Leg Step-Down
        "Low Cable Fly": "cable-low-to-high-fly", // Cable Low-to-High Fly
        "Lunge with Rotation": "walking-lunge-with-twist", // Walking Lunge with Twist
        "One-Arm Rope Triceps Pushdown": "cable-single-arm-rope-pushdown", // Cable Single Arm Rope Pushdown
        "Overhead Cable Triceps Extension": "cable-rope-overhead-tricep-extension", // Cable Rope Overhead Tricep Extension
        "Paused Bench Press": "barbell-bench-press", // Barbell Bench Press
        "Pendulum Squat": "pendulum-squat-v-squat", // Pendulum Squat / V-Squat
        "Pogo Jump": "pogo-hops", // Pogo Hops
        "Pullover Machine": "machine-lat-pullover", // Machine Lat Pullover
        "Resistance Band Curl": "band-curl", // Band Curl
        "Resistance Band Face Pull": "band-high-face-pull", // Band High Face Pull
        "Resistance Band Lat Pulldown": "band-seated-pulldown", // Band Seated Pulldown
        "Resistance Band Overhead Press": "band-overhead-press", // Band Overhead Press
        "Scapular Retraction": "seated-shoulder-rolls-scapular-retraction", // Seated Shoulder Rolls Scapular Retraction
        "Shoulder Dislocate (Band Pass-Through)": "band-shoulder-dislocates", // Band Shoulder Dislocates
        "Shoulder Press Machine": "selectorized-overhead-press-machine", // Selectorized Overhead Press Machine
        "Single-Arm Cable Chest Press": "cable-standing-single-arm-chest-press", // Cable Standing Single Arm Chest Press
        "Single-Arm Overhead Cable Triceps Extension": "single-arm-overhead-cable-extension", // Single-Arm Overhead Cable Extension
        "Single-Leg Romanian Deadlift": "single-legged-romanian-deadlifts", // Single Legged Romanian Deadlifts
        "Skater Jump": "skater-bound", // Skater Bound
        "Smith Machine Shrug": "smith-machine-standing-shrugs", // Smith Machine Standing Shrugs
        "Standing Cable Row": "cable-row-bar-standing-row", // Cable Row Bar Standing Row
        "Swimming (Laps)": "freestyle-swim", // Freestyle Swim
        "TRX Atomic Push-Up": "suspension-atomic-push-up", // Suspension Atomic Push-Up
        "TRX Body Saw": "suspension-body-saw", // Suspension Body Saw
        "TRX Chest Fly": "suspension-chest-fly", // Suspension Chest Fly
        "TRX Face Pull": "suspension-face-pull", // Suspension Face Pull
        "TRX Hip Bridge": "suspension-hip-press", // Suspension Hip Press
        "TRX Mountain Climber": "suspension-mountain-climber", // Suspension Mountain Climber
        "TRX Pike": "suspension-pike", // Suspension Pike
        "TRX Reverse Fly": "suspension-t-fly", // Suspension T Fly
        "TRX Triceps Extension": "suspension-standing-triceps-extension", // Suspension Standing Triceps Extension
        "TRX Y Fly": "suspension-y-raise", // Suspension Y Raise
        "Toe Walk": "heel-and-toe-walks", // Heel and Toe Walks
        "Triceps Dip Machine": "machine-dips", // Machine Dips
        "V-Squat Machine": "pendulum-squat-v-squat", // Pendulum Squat / V-Squat
        "Vertical Climber": "versaclimber", // VersaClimber
        "Wall Ball Shot": "wall-ball", // Wall Ball
        "Wrist Extensor Stretch": "seated-wrist-extensor-stretch", // Seated Wrist Extensor Stretch
        "Wrist Flexor Stretch": "seated-wrist-flexor-stretch", // Seated Wrist Flexor Stretch
        // Close variant (other equipment or a near version of the movement).
        "Band Overhead Triceps Extension": "cable-rope-overhead-tricep-extension", // Cable Rope Overhead Tricep Extension
        "Cable Leg Curl": "cable-single-leg-laying-leg-curl", // Cable Single Leg Laying Leg Curl
        "Captain's Chair Leg Raise": "captains-chair-knee-raise", // Captain's Chair Knee Raise
        "Couch Stretch": "suspension-half-kneeling-hip-flexor-stretch", // Suspension Half Kneeling Hip Flexor Stretch
        "Curtsy Lunge": "kettlebell-alternating-curtsy-lunge", // Kettlebell Alternating Curtsy Lunge
        "Deficit Push-Up": "push-up", // Push Up
        "Doorway Chest Stretch": "standing-wall-shoulder-opening-stretch", // Standing Wall Shoulder Opening Stretch
        "Dumbbell Hip Thrust": "dumbbell-heels-elevated-hip-thrust", // Dumbbell Heels Elevated Hip Thrust
        "Eccentric Pull-Up": "pull-ups", // Pull Ups
        "Eccentric Wrist Extension": "dumbbell-wrist-extension", // Dumbbell Wrist Extension
        "Half-Kneeling Cable Chop": "cable-wood-chopper", // Cable Wood Chopper
        "Half-Kneeling Landmine Press": "single-arm-landmine-press", // Single-Arm Landmine Press
        "Half-Kneeling Pallof Press": "pallof-press", // Pallof Press
        "Hand-Release Push-Up": "push-up", // Push Up
        "Heel-Elevated Squat": "heel-elevated-dumbbell-front-squat", // Heel Elevated Dumbbell Front Squat
        "Hip CARs": "hip-circles", // Hip Circles
        "Hip Hinge Wall Drill": "hip-hinge-drill", // Hip Hinge Drill
        "Hollow Rock": "hollow-body-hold", // Hollow Body Hold
        "Kettlebell Clean and Press": "double-kettlebell-clean-and-press", // Double Kettlebell Clean and Press
        "Kettlebell Reverse Lunge": "barbell-reverse-lunge", // Barbell Reverse Lunge
        "Landmine Romanian Deadlift": "lever-romanian-deadlift-plate-loaded", // Lever Romanian Deadlift Plate Loaded
        "Landmine Thruster": "barbell-thruster", // Barbell Thruster
        "Medicine Ball Rotational Throw": "medicine-ball-throw", // Medicine Ball Throw
        "Neck Extension Machine": "neck-extension", // Neck Extension
        "Neck Side Flexion (Manual Resistance)": "seated-lateral-neck-flexion-hold", // Seated Lateral Neck Flexion Hold
        "Outdoor Walking": "incline-treadmill-walk", // Incline Treadmill Walk
        "Plate-Loaded Lat Pulldown": "machine-pulldown", // Machine Pulldown
        "Prone W-Raise": "prone-y-t-raises", // Prone Y T Raises
        "Resistance Band Front Raise": "cable-front-raise", // Cable Front Raise
        "Resistance Band Pushdown": "machine-cable-v-bar-push-downs", // Machine Cable V Bar Push Downs
        "Ring Push-Up": "suspension-feet-elevated-push-up", // Suspension Feet Elevated Push-Up
        "Single-Leg Box Jump": "box-jump", // Box Jump
        "Slider Leg Curl": "slider-leg-curl", // Single-Leg Slider Leg Curl
        "Smith Machine Good Morning": "good-mornings", // Good Mornings
        "Smith Machine Hip Thrust": "machine-hip-thrust", // Machine Hip Thrust
        "Spoto Press": "barbell-bench-press", // Barbell Bench Press
        "Stability Ball Rollout": "suspension-kneeling-rollout", // Suspension Kneeling Rollout
        "Suitcase Deadlift": "dumbbell-deadlift", // Dumbbell Deadlift
        "Weighted Chin-Up": "chin-ups", // Chin Ups
        "Weighted Dip": "parralel-bar-dips", // Parallel Bar Dips
        "Weighted Push-Up": "push-up", // Push Up
    ]
}

// MARK: 3. Still 3D picture for list cards and rows

/// Pictures of the 3D model, kept in memory and in Caches/Paya3DThumbs-v1 (720 x 468 JPEG, about 40 KB each).
@MainActor
final class Exercise3DThumbnailCache {
    static let shared = Exercise3DThumbnailCache()

    private let memory = NSCache<NSString, UIImage>()
    private let folder: URL
    /// Renders that gave no picture this session, so a card does not try again and again.
    private var failed: Set<String> = []
    /// Only one 3D view renders at a time in the whole app.
    private var renderingKey: String?
    private var renderStarted = Date.distantPast

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        folder = caches.appending(path: "Paya3DThumbs-v1")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Pictures are 720 x 468 px (about 1.3 MB each once decoded): keep at most ~48 MB in memory.
        memory.totalCostLimit = 48 * 1024 * 1024
    }

    /// Same size for every picture, so memory stays small (ARView gives a 3x screen-size image).
    static func shrink(_ image: UIImage) -> UIImage {
        let size = CGSize(width: 720, height: 468)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            // Aspect fill, centred.
            let ratio = max(size.width / max(image.size.width, 1), size.height / max(image.size.height, 1))
            let drawn = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
            image.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }
    }

    private static func cost(_ image: UIImage) -> Int {
        Int(image.size.width * image.scale * image.size.height * image.scale * 4)
    }

    static func key(id: String, sex: ExerciseSex, dark: Bool) -> String {
        "\(id)-\(sex.rawValue)-\(dark ? "dark" : "light")"
    }

    func memoryImage(_ key: String) -> UIImage? {
        memory.object(forKey: key as NSString)
    }

    /// Reads the saved picture off the main thread.
    func diskImage(_ key: String) async -> UIImage? {
        if let hit = memoryImage(key) { return hit }
        let url = folder.appending(path: key + ".jpg")
        let image = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return UIImage(data: data)?.preparingForDisplay()
        }.value
        if let image { memory.setObject(image, forKey: key as NSString, cost: Self.cost(image)) }
        return image
    }

    func save(_ image: UIImage, key: String) {
        memory.setObject(image, forKey: key as NSString, cost: Self.cost(image))
        let url = folder.appending(path: key + ".jpg")
        Task.detached(priority: .utility) {
            if let data = image.jpegData(compressionQuality: 0.8) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func hasFailed(_ key: String) -> Bool { failed.contains(key) }
    func markFailed(_ key: String) { failed.insert(key) }

    /// True when this card may render now. A render older than 12 s counts as stuck.
    func tryBeginRender(_ key: String) -> Bool {
        if let current = renderingKey, current != key, Date().timeIntervalSince(renderStarted) < 12 {
            return false
        }
        renderingKey = key
        renderStarted = Date()
        return true
    }

    func endRender(_ key: String) {
        if renderingKey == key { renderingKey = nil }
    }
}

/// Shows the 3D model as a still picture over `fallback` (photo, drawing or muscle icon).
/// Without a 3D match it is just `fallback`, with no extra work.
struct Exercise3DThumbnail<Fallback: View>: View {
    /// false (default): exercises that already have a photo or drawing keep it in the list,
    /// and only exercises without any picture get the 3D picture. true: 3D first everywhere.
    /// Emin picks this on the mock page (docs/EXERCISE-VISUALS-25DEC.md).
    static var replacesPhotos: Bool { false }

    let name: String
    let hasPicture: Bool
    let fallback: () -> Fallback

    @Environment(\.colorScheme) private var scheme
    @State private var image: UIImage?
    @State private var imageB: UIImage?   // Dec 30: start pose, shown in turn with the main picture
    @State private var flip = false
    @State private var onScreen = false
    @State private var renderNow = false
    private let match: Exercise3D?

    init(name: String, hasPicture: Bool, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.name = name
        self.hasPicture = hasPicture
        self.fallback = fallback
        // No lookup at all for cards that keep their photo.
        self.match = (!hasPicture || Self.replacesPhotos) ? Exercise3DStore.shared.exercise(for: name) : nil
    }

    private var key: String? {
        match.map { Exercise3DThumbnailCache.key(id: $0.id, sex: Exercise3DStore.shared.sex, dark: scheme == .dark) }
    }

    /// Memory hit is read right here, so a card that scrolls back shows the picture at once.
    private var shownImage: UIImage? {
        if let image { return image }
        guard let key else { return nil }
        return Exercise3DThumbnailCache.shared.memoryImage(key)
    }
    private var shownImageB: UIImage? {
        if let imageB { return imageB }
        guard let key else { return nil }
        return Exercise3DThumbnailCache.shared.memoryImage(key + "_b")
    }

    var body: some View {
        fallback()
            .overlay {
                ZStack {
                    // The 3D view renders under the picture (an older card renders its second picture too).
                    if renderNow, let match, let library = Exercise3DStore.shared.library {
                        // Fixed size, so every picture is framed the same; the card crops it.
                        Exercise3DSnapshotStage(exercise: match, sex: Exercise3DStore.shared.sex,
                                                library: library, theme: scheme == .dark ? .dark : .softBlue,
                                                onImage: finish)
                            .frame(width: 400, height: 260)
                            .allowsHitTesting(false)
                    }
                    if let shown = shownImage {
                        ZStack {
                            Image(uiImage: shown).resizable().scaledToFill()
                            if let b = shownImageB {
                                Image(uiImage: b).resizable().scaledToFill().opacity(flip ? 1 : 0)
                            }
                        }
                        .animation(.easeInOut(duration: 0.35), value: flip)
                        .transition(.opacity)
                        .accessibilityLabel(NCopy.t("3D picture of the exercise", "Hərəkətin 3D şəkli"))
                    }
                }
            }
            .clipped()
            .task(id: key) { await prepare() }
            .onAppear { onScreen = true }
            .onDisappear { onScreen = false; stopRender() }
            .onReceive(ExerciseBigCard.ticker) { _ in if onScreen, shownImageB != nil { flip.toggle() } }
    }

    private func prepare() async {
        guard let match, let key else { return }
        let cache = Exercise3DThumbnailCache.shared
        // Dec 30: a card is complete with both pictures; one saved before today gets its second picture now.
        if cache.memoryImage(key) != nil, cache.memoryImage(key + "_b") != nil { return }
        if let saved = await cache.diskImage(key) {
            image = saved
            if let b = await cache.diskImage(key + "_b") { imageB = b; return }
        }
        if cache.hasFailed(key) { return }
        // Wait until the card rests on screen: no work for cards flicked past.
        try? await Task.sleep(for: .milliseconds(350))   // Dec 30: was 600; clips now download ahead (library prefetch)
        if Task.isCancelled { return }
        let store = Exercise3DStore.shared
        if !store.isReady(match) {
            guard await store.download(match), !Task.isCancelled else { return }
        }
        while !cache.tryBeginRender(key) {
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
        }
        renderNow = true
        // Safety net: a render that never answers is dropped after 10 s and not tried again.
        try? await Task.sleep(for: .seconds(10))
        if Task.isCancelled { return }
        if renderNow && image == nil {
            cache.markFailed(key)
            stopRender()
        }
    }

    private func finish(_ picture: UIImage?, _ second: UIImage?) {
        guard let key else { stopRender(); return }
        if let picture, picture.size.width > 1 {
            let small = Exercise3DThumbnailCache.shrink(picture)
            Exercise3DThumbnailCache.shared.save(small, key: key)
            if let second, second.size.width > 1 {
                let smallB = Exercise3DThumbnailCache.shrink(second)
                Exercise3DThumbnailCache.shared.save(smallB, key: key + "_b")
                imageB = smallB
            }
            withAnimation(.easeOut(duration: 0.25)) { image = small }
        } else {
            Exercise3DThumbnailCache.shared.markFailed(key)
        }
        stopRender()
    }

    private func stopRender() {
        if renderNow, let key { Exercise3DThumbnailCache.shared.endRender(key) }
        renderNow = false
    }
}

/// One paused 3D player that takes a single picture in the middle of the movement, then reports it.
private struct Exercise3DSnapshotStage: UIViewRepresentable {
    let exercise: Exercise3D
    let sex: ExerciseSex
    let library: ExerciseLibrary
    let theme: ExerciseTheme
    /// Dec 30: two pictures (start and middle of the movement), so the list card can move like the photos.
    let onImage: (UIImage?, UIImage?) -> Void

    final class Coordinator {
        var done = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ExercisePlayerView {
        let view = ExercisePlayerView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.playing = false
        view.theme = theme
        let coordinator = context.coordinator
        let report = onImage
        view.onReady = { [weak view] in
            guard let view, !coordinator.done else { return }
            // First the start pose, then the middle of the clip. Each pose gets 0.25 s to draw.
            if view.frameCount > 0 { view.currentFrame = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak view] in
                guard let view, !coordinator.done else { return }
                view.snapshotImage { first in
                    DispatchQueue.main.async { [weak view] in
                        guard let view, !coordinator.done else { return }
                        if view.frameCount > 0 { view.currentFrame = view.frameCount / 2 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak view] in
                            guard let view, !coordinator.done else { return }
                            view.snapshotImage { second in
                                DispatchQueue.main.async {
                                    guard !coordinator.done else { return }
                                    coordinator.done = true
                                    report(second, first)   // the middle pose is the main picture
                                }
                            }
                        }
                    }
                }
            }
        }
        view.onError = { _ in
            guard !coordinator.done else { return }
            coordinator.done = true
            report(nil, nil)
        }
        view.load(exercise, sex, from: library, accent: UIColor(Pulse.energy))
        return view
    }

    func updateUIView(_ view: ExercisePlayerView, context: Context) {}

    static func dismantleUIView(_ view: ExercisePlayerView, coordinator: Coordinator) {
        coordinator.done = true
        view.onReady = nil
        view.onError = nil
    }
}
