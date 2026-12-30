import SwiftUI

// MARK: - "AI nə görür" in plain words (Dec 30)
// Emin's screenshot: the sheet showed raw JSON ("soreness1to5": 2.2999999999999998, camelCase keys).
// Now the same data is shown as short labelled rows in the app language, numbers rounded.
// The exact JSON that is sent is still there, folded under "Texniki görünüş".

struct SharedDataList: View {
    let json: String

    private struct Row: Identifiable { let id = UUID(); let label: String; let value: String }
    private struct DataGroup: Identifiable { let id = UUID(); let title: String; let rows: [Row] }

    private static let groupTitles: [String: (String, String)] = [
        "flags": ("Today's state", "Bu günkü vəziyyət"),
        "last7": ("Last 7 days", "Son 7 gün"),
        "prior7": ("7 days before", "Ondan əvvəlki 7 gün"),
        "targets": ("Targets", "Hədəflər"),
        "lifts": ("Main lifts", "Əsas hərəkətlər"),
    ]

    private static let labels: [String: (String, String)] = [
        "deloadActive": ("Light week on", "Yüngül həftə gedir"),
        "flareDay": ("Pain day", "Ağrılı gün"),
        "injuryFlagCount": ("Areas to go easy on", "Ehtiyatlı olunan yerlər"),
        "longTermCondition": ("Long-term condition", "Uzunmüddətli xəstəlik"),
        "recoveryBand": ("Recovery", "Bərpa"),
        "stress1to5": ("Stress (1–5)", "Stres (1–5)"),
        "goal": ("Goal", "Məqsəd"),
        "language": ("Language", "Dil"),
        "calories": ("Calories a day", "Gündəlik kalori"),
        "energy1to3": ("Energy (1–3)", "Enerji (1–3)"),
        "foodLoggedDays": ("Days with food logged", "Qida yazılan günlər"),
        "gymDays": ("Gym days", "Zal günləri"),
        "proteinG": ("Protein a day, g", "Gündəlik zülal, q"),
        "sleepHours": ("Sleep, hours", "Yuxu, saat"),
        "soreness1to5": ("Soreness (1–5)", "Əzələ ağrısı (1–5)"),
        "steps": ("Steps a day", "Gündəlik addım"),
        "trainingMinutes": ("Training minutes", "Məşq dəqiqəsi"),
        "waterMl": ("Water a day, ml", "Gündəlik su, ml"),
        "avgHeartRateRecovery1minBpm": ("Heart rate drop in 1 min", "1 dəqiqədə nəbz enişi"),
        "calorieTarget": ("Calorie target", "Kalori hədəfi"),
        "proteinTargetG": ("Protein target, g", "Zülal hədəfi, q"),
        "sleepTargetHours": ("Sleep target, hours", "Yuxu hədəfi, saat"),
        "waterTargetMl": ("Water target, ml", "Su hədəfi, ml"),
    ]

    private static let words: [String: (String, String)] = [
        "high": ("high", "yüksək"), "medium": ("medium", "orta"), "low": ("low", "aşağı"),
        "hypertrophy": ("build muscle", "əzələ yığmaq"), "strength": ("strength", "güc"),
        "fatLoss": ("lose fat", "yağ yandırmaq"), "stayFit": ("stay fit", "formada qalmaq"),
        "az": ("Azerbaijani", "Azərbaycanca"), "en": ("English", "İngiliscə"),
    ]

    private var groups: [DataGroup] {
        guard let data = json.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        var top: [Row] = []
        var out: [DataGroup] = []
        for key in obj.keys.sorted() {
            let v = obj[key]
            if let dict = v as? [String: Any] {
                let rows = dict.keys.sorted().map { Row(label: Self.label($0), value: Self.value(dict[$0])) }
                let t = Self.groupTitles[key].map { NCopy.t($0.0, $0.1) } ?? Self.humanize(key)
                out.append(DataGroup(title: t, rows: rows))
            } else {
                top.append(Row(label: Self.label(key), value: Self.value(v)))
            }
        }
        if !top.isEmpty { out.insert(DataGroup(title: NCopy.t("General", "Ümumi"), rows: top), at: 0) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(groups) { g in
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: g.title.uppercased())
                        .font(.pulse(size: 12, weight: .semibold)).tracking(0.6)
                        .foregroundColor(Pulse.textSecondary)
                        .padding(.bottom, 4)
                    ForEach(g.rows) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: r.label).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                            Spacer(minLength: 8)
                            Text(verbatim: r.value).font(.pulse(size: 15, weight: .semibold)).monospacedDigit()
                                .foregroundColor(Pulse.textPrimary).multilineTextAlignment(.trailing)
                        }
                        .frame(minHeight: 36)
                        Divider().opacity(0.5)
                    }
                }
                .padding(12)
                .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            DisclosureGroup(NCopy.t("Technical view (what is sent)", "Texniki görünüş (göndərilən)")) {
                Text(verbatim: json.isEmpty ? "…" : json)
                    .font(.pulse(size: 12, weight: .regular, design: .monospaced))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(.top, 6)
            }
            .font(.pulse(size: 14, weight: .semibold))
            .tint(Pulse.textSecondary)
        }
    }

    private static func label(_ key: String) -> String {
        labels[key].map { NCopy.t($0.0, $0.1) } ?? humanize(key)
    }

    /// "avgHeartRate" → "Avg heart rate".
    private static func humanize(_ key: String) -> String {
        var out = ""
        for ch in key {
            if ch.isUppercase, !out.isEmpty { out.append(" ") }
            out += ch.lowercased()
        }
        return out.prefix(1).uppercased() + out.dropFirst()
    }

    private static func value(_ v: Any?) -> String {
        guard let v else { return "—" }
        if let n = v as? NSNumber {
            // JSONSerialization keeps true/false as a CFBoolean; a plain `as? Bool` would also catch 1 and 0.
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? NCopy.t("Yes", "Bəli") : NCopy.t("No", "Xeyr") }
            let d = n.doubleValue
            if d.rounded() == d, abs(d) < 1e12 { return Int(d).formatted() }
            return d.formatted(.number.precision(.fractionLength(0...1)))
        }
        if let s = v as? String { return words[s].map { NCopy.t($0.0, $0.1) } ?? s }
        if let a = v as? [Any] { return NCopy.f("%lld items", "%lld bənd", a.count) }
        return "\(v)"
    }
}
