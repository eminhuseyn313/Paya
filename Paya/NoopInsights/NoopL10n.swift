import Foundation

// Strings for the Noop-style insight cards (illness warning, sleep target,
// fitness age, stress by hour). Kept in this file, not in Localizable.xcstrings,
// so this feature never collides with other work on the shared strings file.
// Follows the in-app language ("paya_language"), like Tr.
enum NoopL10n {

    private static var lang: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az") ? "az" : "en"   // Dec 25: only az and en
    }

    /// Locale for dates and month names, in the app's language.
    static var locale: Locale { Locale(identifier: lang) }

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
        "Paya: your body looks strained": ("Bədən yorğundur", "Paya: vücudun yorgun görünüyor", "Paya: организм выглядит уставшим"),
        "%d signs moved together. Keep today light.": ("Bu gün yüngül saxla · %d əlamət", "%d belirti birlikte değişti. Bugün hafif tut.", "%d признака изменились вместе. Сегодня полегче."),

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
        "Moving": ("Hərəkətdə", "Hareketli", "Движение"),
        "No data": ("Məlumat yoxdur", "Veri yok", "Нет данных"),
        "From pulse and steps, an estimate": ("Nəbz və addımdan, təxmini", "Nabız ve adımdan, tahmini", "По пульсу и шагам, оценка"),
        "Wear your watch today to see this": ("Bunu görmək üçün bu gün saatı tax", "Bunu görmek için bugün saati tak", "Наденьте часы сегодня, чтобы увидеть"),

        // Round 2 (D1, D2, D8, D14-D18)
        "Reliable": ("Etibarlı", "Güvenilir", "Надёжно"),
        "Learning · %d/14 days": ("Öyrənir · %d/14 gün", "Öğreniyor · %d/14 gün", "Изучает · %d/14 дн."),
        "Grey zone = your normal": ("Boz zolaq = sənin normalın", "Gri alan = senin normalin", "Серая зона = ваша норма"),
        // T1 A (Dec 24): number + band rows on the Bərpa sheet
        "Grey band = your normal · dot = today": ("Boz zolaq = sənin normalın · nöqtə = bu gün", "Gri alan = senin normalin · nokta = bugün", "Серая полоса = ваша норма · точка = сегодня"),
        "normal %@–%@": ("normal %@–%@", "normal %@–%@", "норма %@–%@"),
        "Below your normal": ("Normaldan aşağı", "Normalin altında", "Ниже нормы"),
        "Above your normal": ("Normaldan yuxarı", "Normalin üstünde", "Выше нормы"),
        "Better than normal": ("Normaldan yaxşı", "Normalden iyi", "Лучше нормы"),
        "Inside your usual range.": ("Öz normalının içindədir.", "Kendi normalinin içinde.", "В пределах вашей нормы."),
        "Lower than your usual. A lighter day and an earlier night help.": ("Normalından aşağıdır. Yüngül gün və erkən yuxu kömək edir.", "Normalinden düşük. Hafif bir gün ve erken uyku iyi gelir.", "Ниже обычного. Помогут лёгкий день и ранний сон."),
        "Higher than your usual. Stress, little sleep or hard training can do this.": ("Normalından yuxarıdır. Stress, az yuxu və ya ağır məşq bunu edə bilər.", "Normalinden yüksek. Stres, az uyku veya ağır antrenman bunu yapabilir.", "Выше обычного. Так бывает от стресса, недосыпа или тяжёлой тренировки."),
        "Better than your usual.": ("Normalından yaxşıdır.", "Normalinden iyi.", "Лучше обычного."),
        "Sleep": ("Yuxu", "Uyku", "Сон"),
        "h": ("s", "sa", "ч"),
        "Yesterday's load": ("Dünənki yük", "Dünkü yük", "Вчерашняя нагрузка"),
        "Load": ("Yük", "Yük", "Нагрузка"),
        "Readiness %d": ("Hazırlıq %d", "Hazırlık %d", "Готовность %d"),
        "Readiness": ("Hazırlıq", "Hazırlık", "Готовность"),
        "Target %d–%d": ("Hədəf %d–%d", "Hedef %d–%d", "Цель %d–%d"),
        "of today's target": ("bu günün hədəfi", "bugünün hedefi", "от цели на сегодня"),
        "Target %d–100%%": ("Hədəf %d–100%%", "Hedef %%%d–100", "Цель %d–100%%"),
        "Steps": ("Addım", "Adım", "Шаги"),
        "Weight": ("Çəki", "Kilo", "Вес"),
        "Your week": ("Həftən", "Haftan", "Ваша неделя"),
        "Last week": ("Keçən həftə", "Geçen hafta", "Прошлая неделя"),
        "Heart recovery better than last week": ("Ürək bərpası keçən həftədən yaxşı", "Kalp toparlanması geçen haftadan iyi", "Восстановление лучше прошлой недели"),
        "Heart recovery lower than last week": ("Ürək bərpası keçən həftədən aşağı", "Kalp toparlanması geçen haftadan düşük", "Восстановление ниже прошлой недели"),
        "Workouts this week": ("Bu həftə məşq", "Bu hafta antrenman", "Тренировок за неделю"),
        "Share": ("Paylaş", "Paylaş", "Поделиться"),
        "Relearn my normal": ("Normalını yenidən öyrən", "Normalini yeniden öğren", "Заново узнать мою норму"),
        "Illness": ("Xəstəlik", "Hastalık", "Болезнь"),
        "Travel": ("Səfər", "Seyahat", "Поездка"),
        "New routine": ("Yeni rejim", "Yeni rutin", "Новый режим"),
        "Scores show “learning” for 14 days. No data is deleted.": ("14 gün xallar “öyrənir” göstərəcək. Məlumat silinmir.", "14 gün puanlar “öğreniyor” gösterir. Veri silinmez.", "14 дней оценки покажут «изучает». Данные не удаляются."),
        "Yes": ("Bəli", "Evet", "Да"),
        "Cancel": ("Ləğv et", "İptal", "Отмена"),
        "No data is deleted": ("Məlumat silinmir", "Veri silinmez", "Данные не удаляются"),
        "%d days": ("%d gün", "%d gün", "%d дн."),
        "New": ("Yeni", "Yeni", "Новое"),
        "Design in progress": ("Dizayn seçilir", "Tasarım seçiliyor", "Дизайн выбирается"),
        "Available": ("Var", "Var", "Есть"),
        "Food import also stays in its old place in Settings.": ("Qida idxalı Ayarlarda köhnə yerində də qalır.", "Yemek içe aktarma Ayarlar'daki yerinde de kalır.", "Импорт питания остаётся и на старом месте в Настройках."),
        "Bring your data": ("Məlumatını gətir", "Verini getir", "Перенос данных"),
        "Could not read the file": ("Fayl oxunmadı", "Dosya okunamadı", "Не удалось прочитать файл"),
        "No WHOOP days found in this file": ("Bu faylda WHOOP günü tapılmadı", "Bu dosyada WHOOP günü bulunamadı", "В файле нет дней WHOOP"),
        "%d days imported": ("%d gün gətirildi", "%d gün aktarıldı", "Импортировано дней: %d"),
        "Import a program": ("Proqram gətir", "Program içe aktar", "Импорт программы"),
        "From a spreadsheet": ("Cədvəldən", "Tablodan", "Из таблицы"),
        "%d days added": ("%d gün əlavə olundu", "%d gün eklendi", "Добавлено дней: %d"),
        "Choose CSV file": ("CSV faylını seç", "CSV dosyası seç", "Выбрать CSV-файл"),
        "Get the template": ("Şablonu al", "Şablonu al", "Получить шаблон"),
        "Fill it on a computer, save as CSV": ("Kompüterdə doldur, CSV kimi saxla", "Bilgisayarda doldur, CSV olarak kaydet", "Заполните на компьютере, сохраните как CSV"),
        "%d exercises": ("%d hərəkət", "%d hareket", "Упражнений: %d"),
        "Added as new days. Your current days stay as they are.": ("Yeni gün kimi əlavə olunur. İndiki günlərin olduğu kimi qalır.", "Yeni gün olarak eklenir. Mevcut günlerin aynen kalır.", "Добавится как новые дни. Текущие дни не меняются."),
        "Add to programs": ("Proqramlara əlavə et", "Programlara ekle", "Добавить в программы"),
        "No exercises found. Check the column names.": ("Hərəkət tapılmadı. Sütun adlarını yoxla.", "Hareket bulunamadı. Sütun adlarını kontrol et.", "Упражнения не найдены. Проверьте названия столбцов."),
        "Imported program": ("Gətirilən proqram", "Aktarılan program", "Импортированная программа"),
        "Imported": ("Gətirilib", "Aktarıldı", "Импорт"),

        // Round 3 (D5 B, D13 B)
        "Bad mornings: %d / %d days": ("Pis səhər: %d / %d gün", "Kötü sabah: %d / %d gün", "Плохие утра: %d из %d дн."),
        "bad morning": ("pis səhər", "kötü sabah", "плохое утро"),
        "good morning": ("yaxşı səhər", "iyi sabah", "хорошее утро"),
        "Imported from %@": ("%@ tətbiqindən gətirilib", "%@ uygulamasından aktarıldı", "Импорт из %@"),
        "From %@": ("Mənbə: %@", "Kaynak: %@", "Из %@"),
        "Your history": ("Tarixçən", "Geçmişin", "Ваша история"),
        "Carry on: %@ %@ kg": ("Davam et: %@ %@ kq", "Devam et: %@ %@ kg", "Продолжайте: %@ %@ кг"),
        "%d workouts saved": ("%d məşq saxlandı", "%d antrenman kaydedildi", "Сохранено тренировок: %d"),
        "Save": ("Saxla", "Kaydet", "Сохранить"),
        "This file is not a Hevy or Strong export": ("Bu fayl Hevy və ya Strong faylı deyil", "Bu dosya Hevy veya Strong dışa aktarımı değil", "Это не экспорт Hevy или Strong"),
        "Share or pick the file": ("Faylı paylaş və ya seç", "Dosyayı paylaş veya seç", "Поделитесь файлом или выберите его"),

        // Units and small words (review pass, Dec 23)
        "bpm": ("döy/dəq", "atım/dk", "уд/мин"),
        "ms": ("ms", "ms", "мс"),
        "/min": ("/dəq", "/dk", "/мин"),
        "kg": ("kq", "kg", "кг"),
        "lb": ("lb", "lb", "фунт"),
        "OK": ("Oldu", "Tamam", "ОК"),
        "Workouts": ("Məşq", "Antrenman", "Тренировки"),
        "Heart recovery better than the week before": ("Ürək bərpası əvvəlki həftədən yaxşı", "Kalp toparlanması önceki haftadan iyi", "Восстановление лучше, чем неделей раньше"),
        "Heart recovery lower than the week before": ("Ürək bərpası əvvəlki həftədən aşağı", "Kalp toparlanması önceki haftadan düşük", "Восстановление ниже, чем неделей раньше"),
    ]
}
