import SwiftUI
import Paya3D

// MARK: - Backlog H: 3D exercises
// Player and 680 animated exercises: "talktofit-3d-exercises", MIT license,
// copied into LocalPackages/Paya3D (see Settings → About → Licenses).
// 4A: the program's exercises ship inside the app (male model). Everything else,
// and the female model, downloads on first open and stays in the cache.

@MainActor
@Observable
final class Exercise3DStore {
    static let shared = Exercise3DStore()

    /// Pinned to one commit so a later change upstream can't break the files we read.
    private static let remote = "https://raw.githubusercontent.com/cihataykas/talktofit-3d-exercises/80680b74a694138bb78b3e05ccd2ad7b6cb7c073/data/"

    let library: ExerciseLibrary?
    private var catalog: [String: Exercise3D] = [:]
    private var byNormalizedName: [String: String] = [:]
    private var loaded = false
    /// Ids being downloaded right now, so two views don't fetch the same files.
    private(set) var downloading: Set<String> = []
    /// Bumps when a download finishes, so views re-check what is on disk.
    private(set) var revision = 0

    private init() {
        let cache = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                     ?? FileManager.default.temporaryDirectory).appending(path: "Paya3D")
        if let bundled = ExerciseLibrary.bundled {
            library = ExerciseLibrary(folders: [bundled.folder, cache])
        } else {
            library = nil
        }
    }

    /// The model matches the profile's sex. Read once and kept (Dec 24 slowness fix: this used to
    /// decode the whole saved profile on every screen redraw, many times a second in a workout).
    @ObservationIgnored private var cachedSex: ExerciseSex?
    var sex: ExerciseSex {
        if let cachedSex { return cachedSex }
        let v: ExerciseSex
        if let data = UserDefaults.standard.data(forKey: "userProfile"),
           let p = try? JSONDecoder().decode(UserProfile.self, from: data) {
            v = p.sexRaw.lowercased() == "female" ? .female : .male
        } else { v = .male }
        cachedSex = v
        return v
    }
    /// Call when the profile's sex changes.
    func profileChanged() { cachedSex = nil; readyCache = [:]; revision += 1 }

    /// "Is this clip on disk?" answers, kept until a download finishes. Checking means opening and
    /// parsing the clip file, which was happening on every redraw (Dec 24 slowness fix).
    @ObservationIgnored private var readyCache: [String: Bool] = [:]

    private func loadCatalog() {
        guard !loaded else { return }
        loaded = true
        guard let library, let list = try? library.exercises() else { return }
        for e in list {
            catalog[e.id] = e
            byNormalizedName[Self.normalize(e.name)] = e.id
        }
    }

    /// The 3D exercise for a Paya name, from the hand-checked list first, then by name.
    func exercise(for name: String) -> Exercise3D? {
        loadCatalog()
        if let id = Exercise3DNames.map[name], let e = catalog[id] { return e }
        // Dec 25: hand-checked 3D clips for exercises that had no picture (Exercise3DThumbnail.swift).
        if let id = Exercise3DExtraNames.map[name], let e = catalog[id] { return e }
        let key = Self.normalize(name)
        if let id = byNormalizedName[key], let e = catalog[id] { return e }
        // "Cable Fly — Mid Height" -> "Cable Fly"
        if let base = name.components(separatedBy: " — ").first, base != name {
            if let id = Exercise3DNames.map[base], let e = catalog[id] { return e }
            if let id = byNormalizedName[Self.normalize(base)], let e = catalog[id] { return e }
        }
        return nil
    }

    func isReady(_ e: Exercise3D) -> Bool {
        _ = revision
        guard let library else { return false }
        let key = "\(e.id)-\(sex.rawValue)"
        if let r = readyCache[key] { return r }
        let r = library.missingFiles(for: e.id, sex: sex).isEmpty
        readyCache[key] = r
        return r
    }

    /// Downloads the clip, then the body and equipment files it needs.
    func download(_ e: Exercise3D) async -> Bool {
        guard let library else { return false }
        if isReady(e) { return true }
        guard !downloading.contains(e.id) else {
            // Another view is fetching it: wait for that one.
            while downloading.contains(e.id) { try? await Task.sleep(for: .milliseconds(300)) }
            return isReady(e)
        }
        downloading.insert(e.id)
        defer { downloading.remove(e.id); readyCache = [:]; revision += 1 }
        let sex = self.sex
        let cache = library.folders[library.folders.count - 1]
        for _ in 0..<3 {
            let missing = library.missingFiles(for: e.id, sex: sex)
            if missing.isEmpty { return true }
            for path in missing {
                guard let url = URL(string: Self.remote + path) else { return false }
                do {
                    let (data, response) = try await URLSession.shared.data(from: url)
                    guard (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return false }
                    let target = cache.appending(path: path)
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)
                    try data.write(to: target, options: .atomic)
                } catch {
                    return false
                }
            }
        }
        return library.missingFiles(for: e.id, sex: sex).isEmpty
    }

    static func normalize(_ s: String) -> String {
        var t = s.lowercased()
        if let r = t.range(of: "(") { t = String(t[..<r.lowerBound]) }
        t = t.replacingOccurrences(of: "db ", with: "dumbbell ")
        let words = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { w -> String in
            var w = String(w)
            if w.count > 3, w.hasSuffix("s") { w.removeLast() }
            return w
        }
        return words.joined(separator: " ")
    }

    static func muscleName(_ name: String) -> String { DeepL10n.muscle(name) }

    static func mistakeName(_ label: String) -> String {
        DeepL10n.t(label, az: Exercise3DNames.mistakeAZ[label] ?? label, tr: label, ru: label)
    }
}

// MARK: - Shared look

private struct Exercise3DLook {
    static func theme(_ scheme: ColorScheme) -> ExerciseTheme { scheme == .dark ? .dark : .softBlue }
    static let accent = Pulse.energy
}

/// One player that fetches its files first when they are not on the phone yet.
struct Exercise3DStage: View {
    let exercise: Exercise3D
    var muscle: Int = 0
    var mistake: Exercise3D.Mistake? = nil
    var wrong: Bool = false
    var interactive: Bool = true
    var onMuscle: ((Int) -> Void)? = nil
    /// Called when the files can't be fetched, so the page can show the photos.
    var onUnavailable: (() -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @State private var store = Exercise3DStore.shared
    @State private var state: Exercise3DPlayer.LoadState = .loading
    @State private var fetchFailed = false

    var body: some View {
        ZStack {
            if store.isReady(exercise), let library = store.library {
                Exercise3DPlayer(exercise, sex: store.sex, library: library, playing: true,
                                 mistake: mistake, wrong: wrong, theme: Exercise3DLook.theme(scheme),
                                 accent: Exercise3DLook.accent, muscle: muscle, interactive: interactive,
                                 onState: { s in Task { @MainActor in state = s } },
                                 onMuscle: onMuscle)
                if state == .loading { ProgressView().tint(Pulse.textSecondary) }
                if state == .failed { failedView(retry: false) }
            } else if fetchFailed {
                failedView(retry: true)
            } else {
                VStack(spacing: 8) {
                    ProgressView().tint(Pulse.textSecondary)
                    if interactive {
                        Text(verbatim: DeepL10n.t("Loading 3D…", az: "3D yüklənir…", tr: "3D yükleniyor…", ru: "Загрузка 3D…"))
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                .task(id: exercise.id) {
                    let ok = await store.download(exercise)
                    if !ok { fetchFailed = true; onUnavailable?() }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Pulse.track.opacity(0.35))
    }

    private func failedView(retry: Bool) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "cube.transparent")
                .font(.pulse(size: interactive ? 26 : 16, weight: .medium))
                .foregroundColor(Pulse.textTertiary)
            if interactive && retry {
                Button {
                    fetchFailed = false
                    state = .loading
                } label: {
                    Text(verbatim: DeepL10n.t("Try again", az: "Yenidən yoxla", tr: "Tekrar dene", ru: "Повторить"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Pulse.track.opacity(0.6))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .foregroundColor(Pulse.textPrimary)
            }
        }
    }
}

// MARK: - 1A + 6A: 3D on top of the exercise page, with muscle chips

/// "3D | Şəkillər" on top of an exercise page. Photos stay one tap away.
/// Without a 3D match it shows only the photos, as before.
struct Exercise3DHero<Photos: View>: View {
    let name: String
    var height: CGFloat = 260
    var showsSwitch: Bool = true
    let photos: () -> Photos

    @State private var showPhotos = false
    @State private var muscle = 0
    @State private var match: Exercise3D?

    init(name: String, height: CGFloat = 260, showsSwitch: Bool = true, @ViewBuilder photos: @escaping () -> Photos) {
        self.name = name
        self.height = height
        self.showsSwitch = showsSwitch
        self.photos = photos
        _match = State(initialValue: Exercise3DStore.shared.exercise(for: name))
    }

    var body: some View {
        VStack(spacing: 10) {
            if let match {
                if showsSwitch { switcher }
                if showPhotos {
                    photos()
                } else {
                    Exercise3DStage(exercise: match, muscle: muscle,
                                    onMuscle: { m in muscle = m },
                                    onUnavailable: { showPhotos = true })
                        .frame(height: height)
                        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
                        .padding(.horizontal)
                    muscleChips(match)
                }
            } else {
                photos()
            }
        }
    }

    private var switcher: some View {
        HStack(spacing: 4) {
            seg(DeepL10n.t("3D", az: "3D", tr: "3D", ru: "3D"), on: !showPhotos) { showPhotos = false }
            seg(DeepL10n.t("Photos", az: "Şəkillər", tr: "Fotoğraflar", ru: "Фото"), on: showPhotos) { showPhotos = true }
        }
        .padding(3)
        .background(Pulse.track.opacity(0.6))
        .clipShape(Capsule())
        .padding(.horizontal)
    }

    private func seg(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            Text(verbatim: title)
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(on ? Pulse.canvasFallback : Pulse.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Pulse.ink : Color.clear)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// 6A: tap a muscle to light only that one on the model; tap again for all.
    @ViewBuilder
    private func muscleChips(_ e: Exercise3D) -> some View {
        if !e.muscles.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(e.muscles.enumerated()), id: \.offset) { i, m in
                        let on = muscle == i + 1
                        Button {
                            Haptics.light()
                            muscle = on ? 0 : i + 1
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Exercise3DLook.accent.opacity(Double(0.35 + 0.65 * m.share)))
                                    .frame(width: 8, height: 8)
                                Text(verbatim: Exercise3DStore.muscleName(m.name))
                                    .font(.pulse(size: 13, weight: .semibold))
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .foregroundColor(on ? Pulse.canvasFallback : Pulse.textPrimary)
                            .background(on ? Exercise3DLook.accent : Pulse.track.opacity(0.6))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

// MARK: - 3B: good and mistake side by side

struct Exercise3DFormCompare: View {
    let name: String

    @State private var match: Exercise3D?
    @State private var picked: Exercise3D.Mistake?

    // Looked up here, not in onAppear: an empty Group never appears, so onAppear would never run.
    init(name: String) {
        self.name = name
        let m = Exercise3DStore.shared.exercise(for: name)
        _match = State(initialValue: m)
        _picked = State(initialValue: m?.mistakes.first)
    }

    var body: some View {
        Group {
            if let match, !match.mistakes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: DeepL10n.t("Right and wrong form", az: "Düzgün və səhv forma",
                                              tr: "Doğru ve yanlış form", ru: "Правильно и неправильно"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .padding(.horizontal)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(match.mistakes.enumerated()), id: \.offset) { _, m in
                                let on = picked?.id == m.id
                                Button {
                                    Haptics.light()
                                    picked = m
                                } label: {
                                    Text(verbatim: Exercise3DStore.mistakeName(m.label))
                                        .font(.pulse(size: 13, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 44)
                                        .foregroundColor(on ? Pulse.canvasFallback : Pulse.textPrimary)
                                        .background(on ? Pulse.ink : Pulse.track.opacity(0.6))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }

                    if let picked {
                        HStack(spacing: 8) {
                            side(match, picked, wrong: false)
                            side(match, picked, wrong: true)
                        }
                        .padding(.horizontal)
                    }
                }
            }
        }
    }

    private func side(_ e: Exercise3D, _ m: Exercise3D.Mistake, wrong: Bool) -> some View {
        VStack(spacing: 6) {
            Exercise3DStage(exercise: e, mistake: m, wrong: wrong, interactive: false)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .stroke(wrong ? Pulse.critical : Pulse.positive, lineWidth: 2))
            HStack(spacing: 4) {
                Image(systemName: wrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                Text(verbatim: wrong ? DeepL10n.t("Wrong", az: "Səhv", tr: "Yanlış", ru: "Неправильно")
                                     : DeepL10n.t("Right", az: "Düzgün", tr: "Doğru", ru: "Правильно"))
            }
            .font(.pulse(size: 13, weight: .bold))
            .foregroundColor(wrong ? Pulse.critical : Pulse.positive)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 2A: small loop in the live set card, tap to make it big

struct Exercise3DMini: View {
    let name: String
    var size: CGFloat = 56

    @State private var match: Exercise3D?
    @State private var open = false

    init(name: String, size: CGFloat = 56) {
        self.name = name
        self.size = size
        _match = State(initialValue: Exercise3DStore.shared.exercise(for: name))
    }

    var body: some View {
        Group {
            if let match, Exercise3DStore.shared.isReady(match) {
                Button {
                    Haptics.light()
                    open = true
                } label: {
                    Exercise3DStage(exercise: match, interactive: false)
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.pulse(size: 9, weight: .bold))
                                .foregroundColor(Pulse.textSecondary)
                                .padding(4)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(DeepL10n.t("Show 3D demo", az: "3D nümayişi göstər", tr: "3D göster", ru: "Показать 3D"))
                .sheet(isPresented: $open) { Exercise3DSheet(name: name, exercise: match) }
            }
        }
    }
}

struct Exercise3DSheet: View {
    let name: String
    let exercise: Exercise3D
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Exercise3DHero(name: name, height: 380, showsSwitch: false) { EmptyView() }
                    Exercise3DFormCompare(name: name)
                }
                .padding(.vertical, 12)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.exercise(name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(Tr.t("Close"))
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - 5A: Settings → About → Licenses

struct LicensesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: DeepL10n.t("3D exercises", az: "3D hərəkətlər", tr: "3D hareketler", ru: "3D упражнения"))
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: DeepL10n.t("The 3D exercise player and its animations are used under the MIT License.",
                                              az: "3D hərəkət pleyeri və animasiyaları MIT lisenziyası ilə istifadə olunur.",
                                              tr: "The 3D exercise player and its animations are used under the MIT License.",
                                              ru: "The 3D exercise player and its animations are used under the MIT License."))
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.textSecondary)
                    Text(verbatim: Self.mit)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(Pulse.textPrimary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.track.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .textSelection(.enabled)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(DeepL10n.t("Licenses", az: "Lisenziyalar", tr: "Lisanslar", ru: "Лицензии"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(Tr.t("Close"))
                }
            }
        }
    }

    /// Kept word for word, as the license asks.
    static let mit = """
    MIT License

    Copyright (c) 2026 Mustafa Cihat Aykaş

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """
}
// Generated from Paya's program names and the 3D catalog (checked by hand, Dec 24).
enum Exercise3DNames {
    /// Paya name -> 3D catalog id. Program exercises and their swaps.
    static let map: [String: String] = [
        "45° Back Extension": "machine-45-degree-back-extension",
        "Ankle circles": "seated-ankle-circles",
        "Arm circles": "arm-circles-front-back",
        "Arnold Press": "arnold-press",
        "Assisted Pull-Up": "machine-assisted-pull-up",
        "Band Lateral Raise": "band-lateral-raise",
        "Band Row": "band-row",
        "Band curls": "band-curl",
        "Band external rotations": "band-external-rotation",
        "Band face pulls": "band-high-face-pull",
        // Dec 31 (Emin, "Hamısını gizlət"): "Band pushdowns" showed a cable clip, so it has none now (muscle icon).
        "Banded Lateral Walk": "banded-monster-walk",
        "Barbell Back Squat": "barbell-squat",
        "Barbell Bench": "barbell-bench-press",
        "Barbell Curl": "barbell-curl",
        "Barbell Deadlift": "barbell-deadlift",
        "Barbell Hip Thrust": "barbell-hip-thrust",
        "Barbell OHP": "barbell-overhead-press",
        "Barbell Row": "barbell-bent-over-row",
        "Barbell Squat": "barbell-squat",
        "Battle Rope": "battle-ropes",
        "Battle Rope (or fast punches)": "battle-ropes",
        "Belt Squat": "belt-squat",
        "Bent-Over Reverse Fly": "dumbbell-rear-delt-fly",
        "Bird dogs": "bird-dog",
        "Bodyweight Squat": "bodyweight-squat",
        "Bodyweight squats": "bodyweight-squat",
        "Bulgarian Split Squat": "bulgarian-split-squat",
        "Butterfly Machine": "machine-pec-fly",
        "Cable Crunch": "kneeling-cable-crunch",
        "Cable Curl": "cable-bar-curl",
        "Cable Fly": "cable-pec-fly",
        "Cable Fly — Mid Height": "cable-pec-fly",
        "Cable Lateral Raise": "leaning-cable-lateral-raise",
        "Cable Pull-Through": "cable-pull-through",
        "Cable Reverse Fly": "cable-crossover-rear-delt-fly",
        "Cable Rope Face Pull": "cable-seated-rope-face-pull",
        "Cable Rope Front Raise": "cable-front-raise",
        "Cable Single-Arm Row": "cable-seated-single-arm-row",
        "Cat-cow stretch": "cat-camel",
        "Chest-Supported Row": "chest-supported-dumbbell-row",
        "Chin-Up": "chin-ups",
        "Clamshell": "banded-clamshell",
        "Clamshells": "banded-clamshell",
        "Close-Grip Barbell Bench Press": "barbell-close-grip-bench-press",
        "Close-Grip Bench": "barbell-close-grip-bench-press",
        "Close-Grip Bench Press": "barbell-close-grip-bench-press",
        "Cross-Body Hammer Curl": "cross-body-hammer-curl",
        "Crunch": "crunches",
        "DB Bench Press": "dumbbell-bench-press",
        "DB Curl": "dumbbell-curl",
        "DB Fly — Flat": "dumbbell-chest-fly",
        "DB Front Raise": "dumbbell-front-raise",
        "DB Lateral Raise": "dumbbell-lateral-raise",
        "DB Overhead Extension": "dumbbell-seated-overhead-tricep-extension",
        "DB Shoulder Press": "dumbbell-seated-overhead-press",
        "Dead Bug": "dead-bug",
        "Dead bugs": "dead-bug",
        "Deficit RDL": "deficit-barbell-romanian-deadlift",
        "Dip Machine": "machine-dips",
        "Dips": "parralel-bar-dips",
        "Dips — Chest Bias": "parralel-bar-dips",
        "Donkey Calf Raise": "bodyweight-donkey-calf-raise",
        "Dumbbell Row": "dumbbell-row-unilateral",
        "EZ Bar Curl": "ez-bar-preacher-curl",
        "EZ Bar Skull Crusher": "ez-bar-skullcrusher",
        "Face Pulls": "cable-seated-rope-face-pull",
        "Face Pulls — Rope": "cable-seated-rope-face-pull",
        "Flat DB Press": "dumbbell-bench-press",
        "Front Squat": "front-squat",
        "Glute Bridge": "glute-bridge",
        "Glute bridges": "glute-bridge",
        "Goblet Squat": "dumbbell-goblet-squat",
        "Good mornings (BW)": "good-mornings",
        "Hack Squat": "machine-hack-squat",
        "Hammer Curl": "dumbbell-hammer-curl",
        "Hanging Knee Raise": "hanging-knee-raises",
        "Heavy Lat Pulldown": "lat-pulldown",
        "Heavy Pulldown": "lat-pulldown",
        "Hip Thrust": "barbell-hip-thrust",
        "Hip Thrust — Barbell": "barbell-hip-thrust",
        "Hip circles": "hip-circles",
        "Incline DB Curl": "dumbbell-incline-curl",
        "Incline DB Press": "dumbbell-incline-bench-press",
        "Incline Machine Bench Press": "incline-machine-chest-press",
        "Incline Shoulder Press — Machine": "selectorized-overhead-press-machine",
        "Inverted Row": "inverted-row",
        "Jump Rope": "jump-rope",
        "Jump Rope (or step-ups)": "jump-rope",
        "Jumping Jacks": "jumping-jack",
        "Jumping jacks": "jumping-jack",
        "Kettlebell Swing (or fast squats)": "kettlebell-swing",
        "Kickback": "cable-tricep-kickback",
        "Landmine Press": "landmine-press",
        "Lat Pull-Down — Wide Grip": "wide-grip-lat-pulldown",
        "Lat Pulldown": "lat-pulldown",
        "Leaning Cable Lateral Raise": "leaning-cable-lateral-raise",
        "Leg Extension": "machine-leg-extension",
        "Leg Press": "machine-leg-press",
        "Leg Press Calf Raise": "horizontal-leg-press-calf-press",
        "Leg swings (front)": "leg-swings-front-to-back",
        "Leg swings (side)": "leg-swings-front-to-back",
        "Light push-ups": "push-up",
        "Lying Leg Curl": "lying-leg-curl",
        "Machine Chest Press": "machine-chest-press",
        "Machine Hip Thrust": "machine-hip-thrust",
        "Machine Incline": "incline-machine-chest-press",
        "Machine Incline Press": "incline-machine-chest-press",
        "Machine Lateral Raise": "machine-lateral-raise",
        "Machine Press": "machine-chest-press",
        "Machine Row": "machine-seated-cable-row",
        "Machine Shoulder Press": "selectorized-overhead-press-machine",
        "Meadows Row": "meadows-row",
        "Monster Walk": "banded-monster-walk",
        "Mountain Climbers": "mountain-climber",
        "Neutral-Grip Lat Pulldown": "neutral-grip-lat-pulldown",
        "Neutral-Grip Pulldown": "neutral-grip-lat-pulldown",
        "Nordic Hamstring Curl": "nordic-hamstring-curl",
        "One-Arm DB Row": "dumbbell-row-unilateral",
        "Overhead Cable Extension": "cable-rope-overhead-tricep-extension",
        "Overhead Cable Tricep Extension": "cable-rope-overhead-tricep-extension",
        "Overhead Extension": "cable-rope-overhead-tricep-extension",
        "Overhead Tricep Extension — Rope": "cable-rope-overhead-tricep-extension",
        "Pec Deck": "machine-pec-fly",
        "Plank": "front-plank",
        "Plate Front Raise": "plate-front-raise",
        "Preacher Curl": "ez-bar-preacher-curl",
        "Pull-Up": "pull-ups",
        "Push-Up": "push-up",
        "Push-Up — Weighted or Deficit": "push-up",
        "Rear Delt / Mid-Back Machine": "reverse-pec-deck",
        "Rear Delt Fly": "dumbbell-rear-delt-fly",
        "Reverse Hyperextension": "reverse-hyperextension",
        "Reverse Lunge": "bodyweight-reverse-lunge",
        "Reverse Pec Deck": "reverse-pec-deck",
        "Romanian Deadlift": "barbell-romanian-deadlift",
        "Rope Hammer Curl": "cable-rope-hammer-curl",
        "Rope Pushdown": "cable-rope-pushdown",
        "Scapular retractions": "seated-shoulder-rolls-scapular-retraction",
        "Seal Row": "seal-row",
        "Seated Cable Row": "machine-seated-cable-row",
        "Seated Cable Row — Single Arm": "cable-seated-single-arm-row",
        "Seated Cable Row — Wide Grip": "wide-grip-seated-cable-row",
        "Seated Calf Raise": "seated-calf-raise",
        "Seated DB Shoulder Press": "dumbbell-seated-overhead-press",
        "Seated DB Shoulder Press — 30° Back": "dumbbell-seated-overhead-press",
        "Seated Leg Curl": "seated-leg-curl",
        "Seated Row Machine": "machine-seated-cable-row",
        "Shoulder dislocates": "band-shoulder-dislocates",
        "Side Plank": "elbow-side-plank",
        "Single-Arm Cable Pushdown": "cable-single-arm-rope-pushdown",
        "Sissy Squat": "sissy-squat",
        "Skull Crusher": "ez-bar-skullcrusher",
        "Smith Machine Calf Raise": "smith-machine-calf-raise",
        "Smith Machine Incline Press": "smith-machine-incline-bench-press",
        "Split Squat": "barbell-split-squat",
        "Standing Calf Raise": "standing-calf-raise-machine",
        "Step-Up": "step-up",
        "Straight-Arm Pulldown": "straight-arm-lat-pulldown",
        "Swiss Ball Leg Curl": "stability-ball-leg-curl",
        "T-Bar Row": "chest-supported-t-bar-row",
        "Trap Bar Deadlift": "trap-bar-deadlift",
        "Triceps Rope Pushdown": "cable-rope-pushdown",
        "V-Bar Pushdown": "machine-cable-v-bar-push-downs",
        "Walking Lunge": "lunge-walking",
        "Walking lunges": "lunge-walking",
        "Weighted Decline Sit-Up": "decline-sit-up",
        "Weighted Hanging Raise": "hanging-knee-raises",
        "Weighted Pull-Up": "weighted-pull-ups"
    ]

    /// Azerbaijani labels for the catalog's form-mistake names.
    static let mistakeAZ: [String: String] = [
        "Acceleration": "Sürətlənmə",
        "Alignment": "Düz xətt",
        "Anchor": "Bərkitmə nöqtəsi",
        "Ankle": "Topuq",
        "Arm pull": "Qolla çəkmə",
        "Arm timing": "Qol ritmi",
        "Back": "Kürək",
        "Bar centering": "Ştanqın ortası",
        "Bench": "Skamya",
        "Bench edge": "Skamya kənarı",
        "Bounce": "Sıçratma",
        "Box height": "Qutu hündürlüyü",
        "Breathing": "Nəfəs",
        "Catch": "Tutma anı",
        "Chest": "Sinə",
        "Distance": "Məsafə",
        "Effort": "Güc",
        "Elbow lockout": "Dirsəyi kilidləmə",
        "Elbows": "Dirsəklər",
        "Fingers": "Barmaqlar",
        "Floor reset": "Yerə qoyma",
        "Foot alignment": "Ayaq istiqaməti",
        "Foot distance": "Ayaq arası",
        "Foot height": "Ayaq hündürlüyü",
        "Forearms": "Ön qol",
        "Grip": "Tutuş",
        "Grip width": "Tutuş eni",
        "Heel": "Daban",
        "Heels": "Dabanlar",
        "Height": "Hündürlük",
        "Hip drop": "Omba düşməsi",
        "Hip height": "Omba hündürlüyü",
        "Hip stability": "Omba sabitliyi",
        "Hips": "Omba",
        "Hold": "Saxlama",
        "Knee alignment": "Diz istiqaməti",
        "Knee angle": "Diz bucağı",
        "Knee lock": "Dizi kilidləmə",
        "Knees": "Dizlər",
        "Lean back": "Geri əyilmə",
        "Load": "Çəki",
        "Lower back": "Bel",
        "Neck": "Boyun",
        "Pacing": "Temp bölgüsü",
        "Palm position": "Ovuc vəziyyəti",
        "Pedal stroke": "Pedal hərəkəti",
        "Press direction": "Basma istiqaməti",
        "Pull target": "Çəkmə nöqtəsi",
        "Push-off": "İtələnmə",
        "Range": "Hərəkət genişliyi",
        "Rear knee": "Arxa diz",
        "Recovery": "Geri qayıdış",
        "Resistance": "Müqavimət",
        "Rotation": "Fırlanma",
        "Saddle": "Oturacaq",
        "Shoulders": "Çiyinlər",
        "Stride": "Addım",
        "Stride length": "Addım uzunluğu",
        "Swing": "Yellənmə",
        "Tempo": "Temp",
        "Torso": "Gövdə",
        "Torso angle": "Gövdə bucağı",
        "Torso rotation": "Gövdə fırlanması",
        "Warm-up": "İsinmə",
        "Wrist": "Bilək",
        "Wrists": "Biləklər"
    ]
}
