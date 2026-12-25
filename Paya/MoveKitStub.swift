import SwiftUI

/// MoveKit free exercise data (Emin, Dec 24 "All three"): 700+ exercises, CC BY 4.0, credit shown
/// wherever it appears. Paya downloads the public metadata file once (about 0.7 MB) and keeps it on the
/// phone. Only metadata is used: main and helper muscles, level, movement, push/pull, one side.
/// The watermarked previews are NOT shown (MoveKit allows them only for development), and the paid
/// clean-video pack was not bought, so `videoURL` stays nil. Weights, history and settings stay the person's own.
enum MoveKit {
    static let isEnabled = true
    static let credit = "Exercise data by MoveKit (https://movekit.com), licensed under CC BY 4.0."
    static let dataURL = URL(string: "https://huggingface.co/datasets/movekit/exercise-database/resolve/main/data/exercises.json")!
    static func videoURL(for exerciseName: String) -> URL? { nil }

    struct Entry: Codable, Hashable {
        let name: String
        let aliases: [String]?
        let primaryMuscles: [String]?
        let secondaryMuscles: [String]?
        let equipment: [String]?
        let movementPattern: [String]?
        let difficulty: String?
        let forceType: String?
        let isUnilateral: Bool?
        let url: String?
    }
    private struct File: Codable { let exercises: [Entry] }

    enum Match { case exact(Entry), near(Entry), none }

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("movekit-exercises.json")
    }
    private static var cache: [Entry]?

    /// Loads from the phone, or downloads once (refreshed every 30 days). Never throws; empty when offline.
    static func entries() async -> [Entry] {
        if let cache { return cache }
        let url = fileURL
        let fresh = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            .map { Date().timeIntervalSince($0) < 30 * 86_400 } ?? false
        if !fresh, let r = try? await URLSession.shared.data(from: dataURL),
           (r.1 as? HTTPURLResponse)?.statusCode == 200, (try? JSONDecoder().decode(File.self, from: r.0)) != nil {
            try? r.0.write(to: url, options: .atomic)
        }
        guard let data = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        cache = f.exercises
        return f.exercises
    }

    private static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "dumbbell", with: "db").replacingOccurrences(of: "barbell", with: "bb")
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && $0 != "s" }.joined(separator: " ")
    }

    /// exact = same name or alias; near = all words of the shorter name appear in the other (Emin confirms).
    static func match(_ name: String, in all: [Entry]) -> Match {
        let n = norm(name)
        if let e = all.first(where: { norm($0.name) == n || ($0.aliases ?? []).contains { norm($0) == n } }) { return .exact(e) }
        let words = Set(n.split(separator: " "))
        guard words.count >= 2 else { return .none }
        let near = all.filter { e in
            let w = Set(norm(e.name).split(separator: " "))
            return words.isSubset(of: w) || (w.count >= 2 && w.isSubset(of: words))
        }
        return near.min { $0.name.count < $1.name.count }.map { .near($0) } ?? .none
    }

    /// Paya's Azerbaijani muscle words (from the Dec 21 brief).
    nonisolated static func muscleAZ(_ m: String) -> String {
        let map = ["Chest": "Sinə", "Back": "Kürək", "Lower Back": "Bel", "Trapezius": "Trapes", "Shoulders": "Çiyinlər",
                   "Biceps": "Biseps", "Triceps": "Triseps", "Forearms": "Bilək", "Core": "Qarın", "Abs": "Qarın",
                   "Glutes": "Omba", "Quadriceps": "Kvadriseps", "Hamstrings": "Arxa bud", "Calves": "Baldır", "Lats": "Kürək"]
        return NCopy.t(m, map[m] ?? m)
    }
}

/// Exercise page row: what MoveKit says about this exercise, with the credit line.
struct MoveKitInfoCard: View {
    let exerciseName: String
    @State private var match: MoveKit.Match?
    @AppStorage("movekit_ok_names") private var okNames = ""

    var body: some View {
        Group {
            switch match {
            case .exact(let e): card(e, near: false)
            case .near(let e): card(e, near: !okNames.split(separator: "|").contains(Substring(exerciseName)))
            default: EmptyView()
            }
        }
        .task(id: exerciseName) {
            guard MoveKit.isEnabled else { return }
            let all = await MoveKit.entries()
            match = MoveKit.match(exerciseName, in: all)
        }
    }

    private func card(_ e: MoveKit.Entry, near: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: "MoveKit").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                if near {
                    Text(verbatim: NCopy.f("· check: %@", "· yoxla: %@", e.name)).font(.pulse(size: 13)).foregroundColor(Pulse.warning).lineLimit(1)
                }
                Spacer()
            }
            if let p = e.primaryMuscles, !p.isEmpty {
                row(NCopy.t("Main", "Əsas"), p.map(MoveKit.muscleAZ).joined(separator: " · "))
            }
            if let s = e.secondaryMuscles, !s.isEmpty {
                row(NCopy.t("Helpers", "Köməkçi"), s.map(MoveKit.muscleAZ).joined(separator: " · "))
            }
            HStack(spacing: 8) {
                if let d = e.difficulty { chip(levelText(d)) }
                if let f = e.forceType { chip(forceText(f)) }
                if e.isUnilateral == true { chip(NCopy.t("One side", "Bir tərəf")) }
            }
            if near {
                Button {
                    okNames = (okNames.isEmpty ? "" : okNames + "|") + exerciseName
                } label: {
                    Text(verbatim: NCopy.t("Matches", "Uyğundur")).font(.pulse(size: 14, weight: .semibold))
                        .frame(minWidth: 88, minHeight: 44)
                }
            }
            Text(verbatim: MoveKit.credit).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.ink.opacity(0.05)))
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: k).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary).frame(width: 72, alignment: .leading)
            Text(verbatim: v).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
        }
    }
    private func chip(_ t: String) -> some View {
        Text(verbatim: t).font(.pulse(size: 13, weight: .semibold)).padding(.horizontal, 10).frame(minHeight: 28)
            .background(Capsule().fill(Pulse.ink.opacity(0.08))).foregroundColor(Pulse.textPrimary)
    }
    private func levelText(_ d: String) -> String {
        switch d { case "beginner": return NCopy.t("Beginner", "Başlanğıc"); case "advanced": return NCopy.t("Advanced", "Təcrübəli"); default: return NCopy.t("Intermediate", "Orta") }
    }
    private func forceText(_ f: String) -> String {
        switch f { case "push": return NCopy.t("Push", "İtələmə"); case "pull": return NCopy.t("Pull", "Çəkmə"); case "hinge": return NCopy.t("Hinge", "Əyilmə"); case "static": return NCopy.t("Hold", "Saxlama"); default: return NCopy.t("Other", "Digər") }
    }
}
