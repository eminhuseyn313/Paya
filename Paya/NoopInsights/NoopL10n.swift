import Foundation

// Strings for the Noop-style insight cards (illness warning, sleep target,
// fitness age, stress by hour). Kept in this file, not in Localizable.xcstrings,
// so this feature never collides with other work on the shared strings file.
// Follows the in-app language ("paya_language"), like Tr.
enum NoopL10n {

    private static var lang: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return String(code.prefix(2))
    }

    /// English text in, the active language out. Unknown keys fall back to English.
    static func t(_ en: String) -> String {
        guard let row = table[en] else { return en }
        switch lang {
        case "az": return row.0
        case "tr": return row.1
        case "ru": return row.2
        default: return en
        }
    }

    /// Same, with String(format:) arguments.
    static func f(_ en: String, _ args: CVarArg...) -> String {
        String(format: t(en), arguments: args)
    }

    // en: (az, tr, ru)
    private static let table: [String: (String, String, String)] = [
        // Illness warning (D3)
        "Your body looks strained": ("Bədənin yorğun görünür", "Vücudun yorgun görünüyor", "Организм выглядит уставшим"),
        "Keep today light": ("Bu gün yüngül saxla", "Bugün hafif tut", "Сегодня полегче"),
        "Resting pulse": ("Sakit nəbz", "Dinlenik nabız", "Пульс в покое"),
        "Heart recovery": ("Ürək bərpası", "Kalp toparlanması", "Восстановление сердца"),
        "Wrist temperature": ("Bilək istiliyi", "Bilek sıcaklığı", "Температура запястья"),
        "Breathing rate": ("Nəfəs tezliyi", "Solunum hızı", "Частота дыхания"),
        "Last 2 days vs your 28-day normal": ("Son 2 gün · 28 günlük normalınla", "Son 2 gün · 28 günlük normalinle", "Последние 2 дня · к норме за 28 дней"),
        "Not a diagnosis. If you feel unwell, see a doctor.": ("Diaqnoz deyil. Özünü pis hiss edirsənsə, həkimə müraciət et.", "Teşhis değildir. Kendini kötü hissedersen doktora başvur.", "Это не диагноз. Если плохо себя чувствуете, обратитесь к врачу."),
        "Paya: your body looks strained": ("Paya: bədənin yorğun görünür", "Paya: vücudun yorgun görünüyor", "Paya: организм выглядит уставшим"),
        "%d signs moved together. Keep today light.": ("%d əlamət birlikdə dəyişdi. Bu gün yüngül saxla.", "%d belirti birlikte değişti. Bugün hafif tut.", "%d признака изменились вместе. Сегодня полегче."),

        // Sleep target (D4)
        "Tonight's sleep": ("Bu gecənin yuxusu", "Bu gecenin uykusu", "Сон на эту ночь"),
        "Go to bed at %@": ("Yatma vaxtı %@", "Yatış saati %@", "Ложись в %@"),
        "Sleep debt": ("Yuxu borcu", "Uyku borcu", "Недосып"),
        "None": ("Yoxdur", "Yok", "Нет"),
        "Wake up": ("Oyanma", "Uyanış", "Подъём"),
        "Needs 3 nights of sleep data": ("3 gecəlik yuxu məlumatı lazımdır", "3 gecelik uyku verisi gerekli", "Нужны данные сна за 3 ночи"),
        "%dh %02dm": ("%d s %02d dəq", "%d sa %02d dk", "%d ч %02d мин"),

        // Fitness age (D6)
        "Fitness age": ("Fitnes yaşın", "Fitness yaşın", "Фитнес-возраст"),
        "Passport: %d": ("Pasport: %d", "Kimlik: %d", "По паспорту: %d"),
        "Updates every Saturday": ("Hər şənbə yenilənir", "Her cumartesi güncellenir", "Обновляется по субботам"),
        "Add your birth date in Apple Health": ("Doğum tarixini Apple Health-də əlavə et", "Doğum tarihini Apple Sağlık'a ekle", "Добавьте дату рождения в Здоровье"),
        "Needs 7 days of resting pulse": ("7 günlük sakit nəbz lazımdır", "7 günlük dinlenik nabız gerekli", "Нужен пульс в покое за 7 дней"),
        "How is it worked out?": ("Necə hesablanır?", "Nasıl hesaplanır?", "Как считается?"),
        "From your resting pulse and your workouts over the last 4 weeks, compared with a typical person your age. An estimate, not a lab test.": ("Son 4 həftənin sakit nəbzi və məşqlərindən, yaşıdın olan adi insanla müqayisədə. Təxminidir, laboratoriya ölçüsü deyil.", "Son 4 haftanın dinlenik nabzı ve antrenmanlarından, yaşıtın olan ortalama biriyle karşılaştırılır. Tahmindir, laboratuvar ölçümü değildir.", "По пульсу в покое и тренировкам за 4 недели, в сравнении с обычным человеком вашего возраста. Это оценка, а не анализ."),
        "Lower resting pulse and more training make it younger.": ("Sakit nəbz aşağı düşdükcə və məşq artdıqca cavanlaşır.", "Dinlenik nabız düştükçe ve antrenman arttıkça gençleşir.", "Чем ниже пульс в покое и больше тренировок, тем он моложе."),
        "Close": ("Bağla", "Kapat", "Закрыть"),

        // Stress by hour (D7)
        "Calm time": ("Sakit vaxt", "Sakin zaman", "Спокойное время"),
        "Calm": ("Sakit", "Sakin", "Спокойно"),
        "Normal": ("Normal", "Normal", "Норма"),
        "Tense": ("Gərgin", "Gergin", "Напряжённо"),
        "Very tense": ("Çox gərgin", "Çok gergin", "Очень напряжённо"),
        "Moving": ("Hərəkətdə", "Hareket", "Движение"),
        "No data": ("Məlumat yoxdur", "Veri yok", "Нет данных"),
        "From pulse and steps, an estimate": ("Nəbz və addımdan, təxmini", "Nabız ve adımdan, tahmini", "По пульсу и шагам, оценка"),
        "Wear your watch today to see this": ("Bunu görmək üçün bu gün saatı tax", "Bunu görmek için bugün saati tak", "Наденьте часы сегодня, чтобы увидеть"),
    ]
}
