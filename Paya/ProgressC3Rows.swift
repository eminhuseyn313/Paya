import SwiftUI

// MARK: - İrəliləyiş C3 rows 12–14 (FIXES-23DEC §6)
//
// Row 12  Sənin ayın      → MonthWrappedCard (WrappedAndMacros.swift), restyled to the mock
// Row 13  Nə vaxt məşq edirsən → TrainingWhenCard + its sheet (this file)
// Row 14  Davamlılıq və kuboklar · Necə məşq edirsən (type filter) · Paylaşım kartları
//
// Strings for this group live in ProgressC3L10n below, not in Localizable.xcstrings,
// so this work never collides with other screens being rebuilt on the shared strings file.

enum ProgressC3L10n {

    private static var lang: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az") ? "az" : "en"   // Dec 25: only az and en
    }

    /// English in, the active language out. Unknown keys fall back to Tr, then English.
    static func t(_ en: String) -> String {
        guard let row = table[en] else { return Tr.t(en) }
        switch lang {
        case "az": return row.0
        case "tr": return row.1
        case "ru": return row.2
        default: return en
        }
    }

    static func f(_ en: String, _ args: CVarArg...) -> String {
        String(format: t(en), arguments: args)
    }

    /// Monday-first short weekday labels (calendar header and bars).
    static var weekdayShort: [String] {
        switch lang {
        case "az": return ["B.e", "Ç.a", "Ç", "C.a", "C", "Ş", "B"]
        case "tr": return ["Pt", "Sa", "Ça", "Pe", "Cu", "Ct", "Pz"]
        case "ru": return ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        default:   return ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        }
    }

    /// Monday-first three-letter labels (chips).
    static var weekdayChip: [String] {
        switch lang {
        case "az": return ["B.e", "Ç.a", "Çər", "C.a", "Cüm", "Şən", "Baz"]
        case "tr": return ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
        case "ru": return ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        default:   return ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        }
    }

    /// Monday-first full weekday names (sheet rows).
    static var weekdayFull: [String] {
        switch lang {
        case "az": return ["Bazar ertəsi", "Çərşənbə axşamı", "Çərşənbə", "Cümə axşamı", "Cümə", "Şənbə", "Bazar"]
        case "tr": return ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]
        case "ru": return ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]
        default:   return ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        }
    }

    /// "dekabr" (lower case in az/tr/ru, as in the mock), "December" in English.
    static func monthName(_ date: Date) -> String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let f = DateFormatter()
        f.locale = set == "system" ? Locale.autoupdatingCurrent : Locale(identifier: set)
        f.dateFormat = "LLLL"
        let s = f.string(from: date)
        return lang == "en" ? s : s.lowercased()
    }

    /// Comma decimals in az/tr/ru ("82,6 t"), dot in English.
    static func decimal(_ s: String) -> String {
        lang == "en" ? s : s.replacingOccurrences(of: ".", with: ",")
    }

    // en: (az, tr, ru)
    private static let table: [String: (String, String, String)] = [
        // Sənin ayın
        "Your month · %@": ("Sənin ayın · %@", "Senin ayın · %@", "Твой месяц · %@"),
        "workouts": ("məşq", "antrenman", "тренировок"),
        "active days": ("aktiv gün", "aktif gün", "активных дней"),
        "records": ("rekord", "rekor", "рекордов"),
        "lifted": ("qaldırılıb", "kaldırıldı", "поднято"),
        "Share": ("Paylaş", "Paylaş", "Поделиться"),
        "same as last month": ("keçən ayla eyni", "geçen ayla aynı", "как в прошлом месяце"),
        "last month %lld": ("keçən ay %lld", "geçen ay %lld", "в прошлом месяце %lld"),
        "Previous month": ("Əvvəlki ay", "Önceki ay", "Предыдущий месяц"),
        "Next month": ("Növbəti ay", "Sonraki ay", "Следующий месяц"),
        // Nə vaxt məşq edirsən
        "When you train": ("Nə vaxt məşq edirsən", "Ne zaman antrenman yapıyorsun", "Когда ты тренируешься"),
        "Busiest day": ("Ən çox gün", "En yoğun gün", "Чаще всего"),
        "Peak time": ("Pik vaxt", "Yoğun saat", "Пиковое время"),
        "By day": ("Günlərə görə", "Günlere göre", "По дням"),
        "By hour": ("Saatlara görə", "Saatlere göre", "По часам"),
        // Davamlılıq və kuboklar
        "streak": ("seriya", "seri", "серия"),
        "%lld wk": ("%lld həftə", "%lld hafta", "%lld нед."),
        "%lld days": ("%lld gün", "%lld gün", "%lld дн."),
        "longest in a row": ("ən uzun ardıcıl", "en uzun seri", "подряд, макс."),
        "records this month": ("bu ay rekord", "bu ay rekor", "рекордов за месяц"),
        // Necə məşq edirsən (type filter)
        "All": ("Hamısı", "Hepsi", "Все"),
        "Other": ("Digər", "Diğer", "Другое"),
        "Clear filter": ("Filtri təmizlə", "Filtreyi temizle", "Сбросить фильтр"),
        "Tap a workout type to filter": ("Süzmək üçün növə toxun", "Süzmek için türe dokun", "Нажми тип, чтобы отфильтровать"),
    ]
}

// MARK: - Grouped list (mock `list()`): one card, rows split by hairlines

struct C3List<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
    }
}

struct C3Divider: View {
    var body: some View { Rectangle().fill(Pulse.ink.opacity(0.06)).frame(height: 1) }
}

/// Mock `row()`: rounded icon square, title, value, chevron. 56pt tall.
struct C3ListRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String? = nil
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(tint)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Pulse.surfaceElevatedFallback))
                Text(verbatim: title)
                    .font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let value {
                    Text(verbatim: value)
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress(scale: 0.99))
    }
}

/// Mock `kv()`: label left, value right.
struct C3KVRow: View {
    let label: String
    let value: String
    var tint: Color = Pulse.textPrimary

    var body: some View {
        HStack {
            Text(verbatim: label).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Spacer(minLength: 8)
            Text(verbatim: value).font(.pulse(size: 16, weight: .semibold)).foregroundColor(tint).monospacedDigit()
        }
        .frame(minHeight: 56)
    }
}

/// Davamlılıq və kuboklar tile: trophy, value, one short label.
struct C3IconTile: View {
    let icon: String
    let tint: Color
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.pulse(size: 20, weight: .bold)).foregroundColor(tint)
            Text(verbatim: value)
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Nə vaxt məşq edirsən (row 13)

/// Workouts by weekday and by hour of day, for the chosen workout type.
struct TrainingWhenStats {
    /// Monday-first counts.
    let byDay: [Int]
    /// Hour buckets, see `bucketBounds`.
    let byHour: [Int]
    let total: Int

    /// Start/end hour of each bucket. Labels show the start ("5" … "20").
    /// Before 8 falls in the first bucket, 20 and later in the last.
    static let bucketBounds: [(Int, Int)] = [(5, 8), (8, 10), (10, 12), (12, 14), (14, 16), (16, 18), (18, 20), (20, 24)]

    init(sessions: [TrainingSession]) {
        var d = Array(repeating: 0, count: 7)
        var h = Array(repeating: 0, count: Self.bucketBounds.count)
        let cal = Calendar.current
        var n = 0
        for s in sessions where GymWeek.isGym(s) {
            n += 1
            let wd = cal.component(.weekday, from: s.date)   // 1 = Sunday
            d[(wd + 5) % 7] += 1
            let hour = cal.component(.hour, from: s.date)
            let i = Self.bucketBounds.lastIndex { hour >= $0.0 } ?? 0
            h[i] += 1
        }
        byDay = d; byHour = h; total = n
    }

    var topDay: Int? {
        guard let m = byDay.max(), m > 0 else { return nil }
        return byDay.firstIndex(of: m)
    }

    var topHour: Int? {
        guard let m = byHour.max(), m > 0 else { return nil }
        return byHour.firstIndex(of: m)
    }

    /// "18–20" (chip) or "18:00–20:00" (sheet row).
    static func hourText(_ i: Int, long: Bool) -> String {
        let b = bucketBounds[i]
        let end = b.1 == 24 ? 0 : b.1
        return long ? String(format: "%02d:00–%02d:00", b.0, end) : "\(b.0)–\(b.1)"
    }
}

struct TrainingWhenCard: View {
    let sessions: [TrainingSession]
    /// nil inside its own sheet (no tap target).
    var action: (() -> Void)? = nil

    private static let dayTint = Color(hex: "A594F9")
    private static let hourTint = Color(hex: "FF7A45")

    var body: some View {
        let st = TrainingWhenStats(sessions: sessions)
        if st.total == 0 {
            EmptyView()
        } else if let action {
            Button { Haptics.select(); action() } label: { content(st) }
                .buttonStyle(PulsePress())
        } else {
            content(st)
        }
    }

    private func content(_ st: TrainingWhenStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(verbatim: ProgressC3L10n.t("When you train"))
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if let d = st.topDay {
                    chip("calendar", Self.dayTint, ProgressC3L10n.weekdayChip[d])
                }
                if let h = st.topHour {
                    chip("clock", Self.hourTint, TrainingWhenStats.hourText(h, long: false))
                }
            }
            bars(st.byDay, labels: ProgressC3L10n.weekdayShort, top: st.topDay, tint: Self.dayTint)
                .accessibilityLabel(Text(verbatim: ProgressC3L10n.t("By day")))
            bars(st.byHour, labels: TrainingWhenStats.bucketBounds.map { "\($0.0)" }, top: st.topHour, tint: Self.hourTint)
                .accessibilityLabel(Text(verbatim: ProgressC3L10n.t("By hour")))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
        .contentShape(Rectangle())
    }

    private func chip(_ icon: String, _ tint: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.pulse(size: 13, weight: .semibold)).foregroundColor(tint)
            Text(verbatim: text).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(Pulse.surfaceElevatedFallback))
    }

    private func bars(_ values: [Int], labels: [String], top: Int?, tint: Color) -> some View {
        let mx = max(1, values.max() ?? 1)
        return VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(values.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i == top ? tint : tint.opacity(0.30))
                        .frame(height: max(4, 48 * CGFloat(values[i]) / CGFloat(mx)))
                        .frame(maxWidth: .infinity, maxHeight: 48, alignment: .bottom)
                }
            }
            HStack(spacing: 5) {
                ForEach(labels.indices, id: \.self) { i in
                    Text(verbatim: labels[i])
                        .font(.pulse(size: 13))
                        .foregroundColor(i == top ? Pulse.textPrimary : Pulse.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - Necə məşq edirsən: workout-type filter

enum ProgressTypeFilter {
    /// Sessions that are not one of the program days (Apple Fitness, watch, manual logs).
    static var otherCode: String { MonthWrappedCard.otherCode }

    static func matches(_ s: TrainingSession, filter: String?, programCodes: Set<String>) -> Bool {
        guard let f = filter else { return true }
        if f == otherCode { return !programCodes.contains(s.sessionType) }
        return s.sessionType == f
    }

    static func name(_ filter: String?, days: [DaySnapshot]) -> String {
        guard let f = filter else { return ProgressC3L10n.t("All") }
        if f == otherCode { return ProgressC3L10n.t("Other") }
        return days.first { $0.code == f }.map { DayText.name($0.name) } ?? f
    }
}

/// Mock `types` sheet: Hamısı, each program day, Digər; the chosen one carries a check.
/// Each row also shows how many gym workouts it holds.
struct ProgressTypePickerList: View {
    @Binding var filter: String?
    let days: [DaySnapshot]
    let sessions: [TrainingSession]
    /// G1 B (23 Dec): the same choices as one row of chips above the cards. Same filter, same counts.
    var chips = false

    private var codes: Set<String> { Set(days.map(\.code)) }
    private var gym: [TrainingSession] { sessions.filter { GymWeek.isGym($0) } }

    var body: some View {
        if chips { chipRow } else { list }
    }

    private var chipRow: some View {
        let others = gym.filter { !codes.contains($0.sessionType) }.count
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil, name: ProgressC3L10n.t("All"), color: nil, count: gym.count)
                ForEach(days, id: \.code) { d in
                    chip(d.code, name: DayText.name(d.name), color: d.color, count: gym.filter { $0.sessionType == d.code }.count)
                }
                if others > 0 || filter == ProgressTypeFilter.otherCode {
                    chip(ProgressTypeFilter.otherCode, name: ProgressC3L10n.t("Other"), color: Color(hex: "94A3B8"), count: others)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(_ code: String?, name: String, color: Color?, count: Int) -> some View {
        let on = filter == code
        return Button {
            Haptics.select()
            withAnimation(Pulse.Motion.standard) { filter = code }
        } label: {
            HStack(spacing: 6) {
                if let color { Circle().fill(color).frame(width: 8, height: 8) }
                Text(verbatim: name).font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(on ? Pulse.onFill : Pulse.textPrimary).lineLimit(1)
                Text(verbatim: "\(count)").font(.pulse(size: 14, weight: .bold))
                    .foregroundColor(on ? Pulse.onFill.opacity(0.75) : Pulse.textSecondary).monospacedDigit()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(on ? Pulse.textPrimary : Pulse.surfaceElevatedFallback))
            .contentShape(Capsule())
        }
        .buttonStyle(PulsePress())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var list: some View {
        let others = gym.filter { !codes.contains($0.sessionType) }.count
        return C3List {
            row(nil, name: ProgressC3L10n.t("All"), color: nil, count: gym.count)
            ForEach(days, id: \.code) { d in
                C3Divider()
                row(d.code, name: DayText.name(d.name), color: d.color, count: gym.filter { $0.sessionType == d.code }.count)
            }
            if others > 0 || filter == ProgressTypeFilter.otherCode {
                C3Divider()
                row(ProgressTypeFilter.otherCode, name: ProgressC3L10n.t("Other"), color: Color(hex: "94A3B8"), count: others)
            }
        }
    }

    private func row(_ code: String?, name: String, color: Color?, count: Int) -> some View {
        Button {
            Haptics.select()
            withAnimation(Pulse.Motion.standard) { filter = code }
        } label: {
            HStack(spacing: 12) {
                if let color { Circle().fill(color).frame(width: 10, height: 10) }
                Text(verbatim: name).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Spacer(minLength: 4)
                Text(verbatim: "\(count)").font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                Image(systemName: "checkmark")
                    .font(.pulse(size: 16, weight: .bold))
                    .foregroundColor(Pulse.positive)
                    .opacity(filter == code ? 1 : 0)
                    .frame(width: 20)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress(scale: 0.99))
        .accessibilityAddTraits(filter == code ? .isSelected : [])
    }
}

/// Small chip under the range picker while a type filter is on, so the filtered numbers
/// never look like the whole picture. Tap clears it.
struct ProgressTypeFilterChip: View {
    let name: String
    let color: Color
    let clear: () -> Void

    var body: some View {
        Button { Haptics.select(); clear() } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(verbatim: name).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Image(systemName: "xmark").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(Pulse.surfaceElevatedFallback))
            .contentShape(Capsule())
        }
        .buttonStyle(PulsePress())
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(Text(verbatim: "\(name). \(ProgressC3L10n.t("Clear filter"))"))
    }
}

// MARK: - Davamlılıq və kuboklar helpers

enum ProgressConsistency {
    /// Most gym days in a row, whole history.
    static func longestDayRun(_ sessions: [TrainingSession]) -> Int {
        let cal = Calendar.current
        let days = Set(sessions.filter { GymWeek.isGym($0) }.map { cal.startOfDay(for: $0.date) }).sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in days {
            if let p = prev, cal.date(byAdding: .day, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return best
    }
}
