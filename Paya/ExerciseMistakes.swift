import SwiftUI

// MARK: - Backlog wave 3 · 5A: common mistakes and alternatives (list)
//
// On the exercise page, under the existing Swap / Skip / Library tiles: the 3 most common
// mistakes for this exercise, each with the fix, then the exercise's alternatives tagged
// home or gym. Tapping an alternative uses the same swap the Swap tile already does
// (vm.swapExerciseForToday). Nothing existing is removed. Text: az / en / tr / ru,
// written here because it is data, not UI chrome.

struct ExerciseMistake {
    let wrong: [String]   // az, en, tr, ru
    let fix: [String]

    private static func pick(_ a: [String]) -> String {
        switch W3.lang { case "az": return a[0]; case "tr": return a[2]; case "ru": return a[3]; default: return a[1] }
    }
    var wrongText: String { Self.pick(wrong) }
    var fixText: String { Self.pick(fix) }
}

enum ExerciseMistakes {
    private typealias M = ExerciseMistake
    private static func m(_ w: [String], _ f: [String]) -> M { M(wrong: w, fix: f) }

    // Most specific match first ("reverse pec deck" before "pec deck", "romanian" before "deadlift").
    // Keys are specific on purpose: a bare "incline" matched incline curls, a bare "one-arm" matched
    // one-arm curls and presses, and "reverse fly" fell through to the chest fly mistakes.
    private static let table: [(keys: [String], items: [M])] = [
        // Names that would otherwise hit a wrong row (shoulder upright rows, forearm wrist curls): no list.
        (["upright row", "upright barbell row", "upright cable row", "wrist curl"], []),
        (["reverse pec", "rear delt", "face pull", "reverse fly", "rear fly", "back fly", "reverse machine fly"], [
            m(["Çiyinlər qalxır", "Shoulders shrug up", "Omuzlar kalkıyor", "Плечи поднимаются"],
              ["Çiyinləri aşağı saxla", "Keep shoulders down", "Omuzları aşağıda tut", "Держи плечи опущенными"]),
            m(["Çəki çox ağır", "Weight too heavy", "Ağırlık çok fazla", "Слишком большой вес"],
              ["Yüngül çəki, yavaş hərəkət", "Light weight, slow reps", "Hafif ağırlık, yavaş tekrar", "Лёгкий вес, медленно"]),
            m(["Kürək işləyir", "Back takes over", "Sırt devreye giriyor", "Работает спина"],
              ["Dirsəklə geri çək", "Lead with the elbows", "Dirseklerle geriye çek", "Тяни локтями назад"])]),
        (["pec deck", "fly", "flye"], [
            m(["Dirsəklər düzdür", "Arms locked straight", "Kollar dümdüz", "Руки прямые"],
              ["Dirsəkdə yüngül bük", "Keep a soft elbow bend", "Dirsekte hafif bükülme", "Слегка согни локти"]),
            m(["Çox geri açılır", "Stretching too far back", "Çok geriye açılıyor", "Слишком далеко назад"],
              ["Sinə xəttində dayan", "Stop at chest line", "Göğüs hizasında dur", "Остановись на линии груди"]),
            m(["Çiyinlər irəli", "Shoulders roll forward", "Omuzlar öne düşüyor", "Плечи вперёд"],
              ["Sinəni qabağa ver", "Chest up and proud", "Göğsü öne çıkar", "Грудь вперёд"])]),
        (["tricep extension", "triceps extension", "skull"], [
            m(["Dirsəklər açılır", "Elbows flare out", "Dirsekler açılıyor", "Локти расходятся"],
              ["Dirsəklər qulağın yanında", "Elbows by your ears", "Dirsekler kulak hizasında", "Локти у ушей"]),
            m(["Bel əyilir", "Lower back arches", "Bel çukurlaşıyor", "Прогиб в пояснице"],
              ["Qarnı sıx", "Brace your abs", "Karnı sık", "Напряги пресс"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Tam aşağı endir", "Lower all the way", "Tamamen indir", "Опускай до конца"])]),
        (["pushdown", "push-down"], [
            m(["Dirsəklər irəli gedir", "Elbows drift forward", "Dirsekler öne kayıyor", "Локти уходят вперёд"],
              ["Dirsəkləri bədənə yapışdır", "Pin elbows to your sides", "Dirsekleri gövdeye sabitle", "Прижми локти к корпусу"]),
            m(["Bədənlə itələyir", "Leaning in to push", "Gövdeyle itiyor", "Давит корпусом"],
              ["Dik dur", "Stand tall", "Dik dur", "Стой ровно"]),
            m(["Aşağıda dayanmır", "No lockout at the bottom", "Altta kilitlemiyor", "Нет фиксации внизу"],
              ["Aşağıda 1 saniyə sıx", "Squeeze 1 s at the bottom", "Altta 1 sn sık", "Задержись внизу на 1 с"])]),
        (["shoulder press", "overhead press", "military", "arnold"], [
            m(["Bel çox əyilir", "Big lower-back arch", "Bel çok çukurlaşıyor", "Сильный прогиб"],
              ["Qarnı və sağrını sıx", "Brace abs and glutes", "Karın ve kalçayı sık", "Напряги пресс и ягодицы"]),
            m(["Dirsəklər çox geridə", "Elbows too far back", "Dirsekler çok geride", "Локти слишком сзади"],
              ["Dirsəklər bir az qabaqda", "Elbows slightly forward", "Dirsekler hafif önde", "Локти чуть впереди"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Çənəyə qədər endir", "Lower to chin level", "Çene hizasına indir", "Опускай до подбородка"])]),
        (["lateral raise", "front-to-lateral"], [
            m(["Silkələyir", "Swinging the weight", "Ağırlığı savuruyor", "Раскачка"],
              ["Yüngül çəki, nəzarətlə", "Lighter, controlled", "Hafif, kontrollü", "Легче и подконтрольно"]),
            m(["Çiyinlər qulağa qalxır", "Shrugging up", "Omuzlar kulağa kalkıyor", "Плечи к ушам"],
              ["Boynu uzun saxla", "Keep your neck long", "Boynu uzun tut", "Держи шею длинной"]),
            m(["Çox yuxarı qaldırır", "Lifting too high", "Çok yükseğe kaldırıyor", "Поднимает слишком высоко"],
              ["Çiyin səviyyəsində dayan", "Stop at shoulder height", "Omuz hizasında dur", "До уровня плеч"])]),
        (["incline bench press", "incline press", "incline dumbbell press", "incline chest press", "incline dumbbell bench", "incline barbell press", "incline smith"], [
            m(["Oturacaq çox dikdir", "Bench too upright", "Sehpa çok dik", "Скамья слишком крутая"],
              ["30° bucaq yetər", "30° is enough", "30° yeterli", "Достаточно 30°"]),
            m(["Dirsəklər çox açıq", "Elbows flared wide", "Dirsekler çok açık", "Локти широко"],
              ["Dirsəklər 45° bucaqda", "Elbows at 45°", "Dirsekler 45°", "Локти под 45°"]),
            m(["Kürək kresloya yapışmır", "Back off the pad", "Sırt sehpadan kalkıyor", "Спина отрывается"],
              ["Kürəkləri bir-birinə sıx", "Pinch shoulder blades", "Kürek kemiklerini sık", "Сведи лопатки"])]),
        (["bench press", "chest press", "db press", "dumbbell press"], [
            m(["Bel əyilir", "Lower back over-arches", "Bel aşırı çukurlaşıyor", "Чрезмерный прогиб"],
              ["Qarnı sıx, beli düz saxla", "Brace, keep a neutral back", "Karnı sık, beli düz tut", "Напряги пресс, спина ровная"]),
            m(["Dirsəklər çox açıq", "Elbows flared wide", "Dirsekler çok açık", "Локти широко"],
              ["Dirsəklər 45° bucaqda", "Elbows at 45°", "Dirsekler 45°", "Локти под 45°"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Sinəyə qədər endir", "Lower to your chest", "Göğse kadar indir", "Опускай до груди"])]),
        (["push-up", "push up", "pushup"], [
            m(["Bel aşağı düşür", "Hips sag", "Kalça düşüyor", "Провисает таз"],
              ["Bədən düz xətt", "Body in one straight line", "Vücut düz bir çizgi", "Тело в одну линию"]),
            m(["Dirsəklər yana açılır", "Elbows flare out", "Dirsekler yana açılıyor", "Локти в стороны"],
              ["Dirsəklər 45° bucaqda", "Elbows at 45°", "Dirsekler 45°", "Локти под 45°"]),
            m(["Baş qabağa düşür", "Head drops first", "Baş öne düşüyor", "Голова опускается первой"],
              ["Sinə yerə toxunsun", "Chest touches first", "Önce göğüs değsin", "Сначала грудь"])]),
        (["dip"], [
            m(["Çox dərin enir", "Going too deep", "Çok derine iniyor", "Слишком глубоко"],
              ["Çiyin dirsək səviyyəsinə", "Shoulders to elbow level", "Omuz dirsek hizasına", "Плечи до уровня локтей"]),
            m(["Çiyinlər qalxır", "Shoulders shrug up", "Omuzlar kalkıyor", "Плечи поднимаются"],
              ["Çiyinləri aşağı it", "Push shoulders down", "Omuzları aşağı it", "Опусти плечи"]),
            m(["Ayaqlar yellənir", "Legs swinging", "Bacaklar sallanıyor", "Ноги раскачиваются"],
              ["Ayaqları çarpaz, sabit", "Cross and still legs", "Bacakları çapraz, sabit", "Ноги скрещены, неподвижны"])]),
        (["pull-down", "pulldown", "lat pull"], [
            m(["Arxaya yatır", "Leaning way back", "Çok geriye yatıyor", "Сильно отклоняется"],
              ["Bir az geri, sinə yuxarı", "Slight lean, chest up", "Hafif geri, göğüs yukarı", "Чуть назад, грудь вверх"]),
            m(["Boynun arxasına çəkir", "Pulling behind the neck", "Ensenin arkasına çekiyor", "Тянет за голову"],
              ["Çənənin altına çək", "Pull to upper chest", "Göğsün üstüne çek", "Тяни к верху груди"]),
            m(["Qollarla çəkir", "Arms do the work", "Kollarla çekiyor", "Тянет руками"],
              ["Dirsəkləri aşağı endir", "Drive elbows down", "Dirsekleri aşağı indir", "Веди локти вниз"])]),
        (["pull-up", "pull up", "chin-up", "chin up"], [
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Qolları tam aç", "Full hang at the bottom", "Altta tam aç", "Полностью выпрямляй руки"]),
            m(["Ayaqla təkan", "Kicking with legs", "Bacakla tekme", "Рывок ногами"],
              ["Bədəni sabit saxla", "Keep the body still", "Vücudu sabit tut", "Корпус неподвижен"]),
            m(["Çiyinlər qulağa", "Shoulders to ears", "Omuzlar kulağa", "Плечи к ушам"],
              ["Əvvəl kürəkləri endir", "Set shoulders down first", "Önce kürekleri indir", "Сначала опусти лопатки"])]),
        (["seated cable row", "cable row", "seated row"], [
            m(["Bədən irəli-geri gedir", "Rocking the torso", "Gövde ileri geri", "Раскачивает корпус"],
              ["Gövdə sabit", "Keep the torso still", "Gövde sabit", "Корпус неподвижен"]),
            m(["Çiyinlər qalxır", "Shoulders shrug", "Omuzlar kalkıyor", "Плечи поднимаются"],
              ["Çiyinləri aşağı saxla", "Keep shoulders down", "Omuzları aşağıda tut", "Держи плечи опущенными"]),
            m(["Qısa çəkir", "Short pull", "Kısa çekiyor", "Короткая тяга"],
              ["Qarına qədər çək, sıx", "Pull to belly, squeeze", "Karna kadar çek, sık", "Тяни к животу, сожми"])]),
        (["db row", "dumbbell row", "one-arm row", "one arm row", "single-arm row", "single arm row", "kettlebell row"], [
            m(["Gövdə fırlanır", "Twisting the torso", "Gövde dönüyor", "Скручивает корпус"],
              ["Kürək düz, kalça sabit", "Flat back, hips square", "Sırt düz, kalça sabit", "Спина ровная, таз прямо"]),
            m(["Qolla çəkir", "Curling it up", "Kolla çekiyor", "Тянет бицепсом"],
              ["Dirsəyi kalçaya apar", "Elbow to your hip", "Dirseği kalçaya götür", "Локоть к бедру"]),
            m(["Tələsir", "Rushing reps", "Acele ediyor", "Спешит"],
              ["Yuxarıda 1 saniyə", "Pause 1 s at the top", "Üstte 1 sn bekle", "Пауза 1 с вверху"])]),
        (["barbell row", "bent-over", "bent over"], [
            m(["Bel yuvarlaqlaşır", "Rounded back", "Sırt yuvarlak", "Круглая спина"],
              ["Kürək düz, sinə irəli", "Flat back, chest out", "Sırt düz, göğüs önde", "Спина ровная, грудь вперёд"]),
            m(["Çox dik durur", "Standing too upright", "Çok dik duruyor", "Слишком прямо стоит"],
              ["45° qabağa əyil", "Hinge to about 45°", "45° öne eğil", "Наклон около 45°"]),
            m(["Silkələyir", "Jerking the bar", "Barı savuruyor", "Рывками"],
              ["Nəzarətlə çək", "Controlled pull", "Kontrollü çek", "Тяни подконтрольно"])]),
        (["romanian", " rdl ", "stiff"], [
            m(["Bel yuvarlaqlaşır", "Rounded back", "Sırt yuvarlak", "Круглая спина"],
              ["Kalçanı geri apar", "Push hips back", "Kalçayı geriye it", "Отводи таз назад"]),
            m(["Dizlər çox bükülür", "Too much knee bend", "Dizler çok bükülüyor", "Сильно сгибает колени"],
              ["Dizdə yüngül bük", "Soft knees only", "Dizde hafif bükülme", "Колени слегка согнуты"]),
            m(["Çəki bədəndən uzaq", "Bar drifts away", "Bar vücuttan uzak", "Гриф уходит от ног"],
              ["Çəki ayağa yaxın", "Bar close to legs", "Bar bacağa yakın", "Гриф у ног"])]),
        (["deadlift"], [
            m(["Bel yuvarlaqlaşır", "Rounded back", "Sırt yuvarlak", "Круглая спина"],
              ["Qarnı sıx, kürək düz", "Brace, flat back", "Karnı sık, sırt düz", "Пресс напряжён, спина ровная"]),
            m(["Kalça əvvəl qalxır", "Hips shoot up first", "Kalça önce kalkıyor", "Таз уходит вверх первым"],
              ["Ayaqla yeri it", "Push the floor away", "Yeri ayakla it", "Отталкивай пол ногами"]),
            m(["Çəki uzaqdadır", "Bar too far out", "Bar çok uzakta", "Гриф далеко"],
              ["Çəki baldıra yaxın", "Bar over mid-foot", "Bar orta ayak üstünde", "Гриф над серединой стопы"])]),
        (["bulgarian", "split squat"], [
            m(["Ön ayaq çox yaxın", "Front foot too close", "Ön ayak çok yakın", "Передняя нога слишком близко"],
              ["Bir addım irəli qoy", "Step it further forward", "Bir adım öne koy", "Шагни дальше вперёд"]),
            m(["Diz içə düşür", "Knee caves in", "Diz içe düşüyor", "Колено внутрь"],
              ["Diz barmaqlar yönündə", "Knee over toes", "Diz parmak yönünde", "Колено по носку"]),
            m(["Arxa ayaqla itələyir", "Pushing with the back leg", "Arka bacakla itiyor", "Толкает задней ногой"],
              ["Gücü ön ayaqdan ver", "Drive through the front foot", "Ön ayaktan güç ver", "Работает передняя нога"])]),
        (["goblet"], [
            m(["Dirsəklər açılır", "Elbows flare", "Dirsekler açılıyor", "Локти расходятся"],
              ["Hanteli sinəyə yapışdır", "Hold it tight to chest", "Dambılı göğse yapıştır", "Держи гантель у груди"]),
            m(["Dabanlar qalxır", "Heels lift", "Topuklar kalkıyor", "Пятки отрываются"],
              ["Bütün ayaqla bas", "Whole foot down", "Tüm ayakla bas", "Вся стопа на полу"]),
            m(["Dayaz enir", "Too shallow", "Sığ iniyor", "Слишком мелко"],
              ["Bud paralelə qədər", "Thighs to parallel", "Uyluk paralele kadar", "Бёдра до параллели"])]),
        (["lunge"], [
            m(["Addım çox qısa", "Step too short", "Adım çok kısa", "Шаг слишком короткий"],
              ["Uzun addım at", "Take a longer step", "Uzun adım at", "Шагай шире"]),
            m(["Diz içə düşür", "Knee caves in", "Diz içe düşüyor", "Колено внутрь"],
              ["Diz barmaqlar yönündə", "Knee over toes", "Diz parmak yönünde", "Колено по носку"]),
            m(["Gövdə qabağa düşür", "Torso falls forward", "Gövde öne düşüyor", "Корпус падает вперёд"],
              ["Dik dur", "Stay upright", "Dik dur", "Держи корпус прямо"])]),
        (["leg press"], [
            m(["Bel kresloyadan qalxır", "Lower back lifts off", "Bel sehpadan kalkıyor", "Поясница отрывается"],
              ["Kalçanı oturacağa sıx", "Keep hips on the seat", "Kalçayı koltukta tut", "Таз прижат к сиденью"]),
            m(["Dizlər kilidlənir", "Locking the knees", "Dizler kilitleniyor", "Блокирует колени"],
              ["Yuxarıda yüngül bük", "Soft knees at the top", "Üstte hafif bükülme", "Не выпрямляй до конца"]),
            m(["Dizlər içə düşür", "Knees cave in", "Dizler içe düşüyor", "Колени внутрь"],
              ["Dizlər ayaq yönündə", "Knees track your feet", "Dizler ayak yönünde", "Колени по стопам"])]),
        (["squat"], [
            m(["Dizlər içə düşür", "Knees cave in", "Dizler içe düşüyor", "Колени внутрь"],
              ["Dizləri yana it", "Push knees out", "Dizleri dışa it", "Разводи колени"]),
            m(["Dabanlar qalxır", "Heels lift", "Topuklar kalkıyor", "Пятки отрываются"],
              ["Bütün ayaqla bas", "Whole foot down", "Tüm ayakla bas", "Вся стопа на полу"]),
            m(["Dayaz enir", "Too shallow", "Sığ iniyor", "Слишком мелко"],
              ["Bud paralelə qədər", "Thighs to parallel", "Uyluk paralele kadar", "Бёдра до параллели"])]),
        (["leg curl", "hamstring curl"], [
            m(["Kalça qalxır", "Hips lift off", "Kalça kalkıyor", "Таз поднимается"],
              ["Kalçanı oturacağa sıx", "Hips pressed down", "Kalçayı bastır", "Таз прижат"]),
            m(["Sürətli buraxır", "Dropping the weight", "Ağırlığı bırakıyor", "Бросает вес"],
              ["3 saniyəyə endir", "Lower in 3 seconds", "3 saniyede indir", "Опускай 3 секунды"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Tam bük, tam aç", "Full bend, full stretch", "Tam bük, tam aç", "Полное сгибание и разгибание"])]),
        (["leg extension"], [
            m(["Silkələyir", "Kicking the weight", "Ağırlığı tekmeliyor", "Рывок ногами"],
              ["Nəzarətlə qaldır", "Lift with control", "Kontrollü kaldır", "Поднимай подконтрольно"]),
            m(["Kalça qalxır", "Hips lift off", "Kalça kalkıyor", "Таз поднимается"],
              ["Tutacaqları tut", "Hold the handles", "Tutamakları tut", "Держись за ручки"]),
            m(["Yuxarıda dayanmır", "No squeeze at the top", "Üstte sıkmıyor", "Нет паузы вверху"],
              ["Yuxarıda 1 saniyə sıx", "Squeeze 1 s at the top", "Üstte 1 sn sık", "Пауза 1 с вверху"])]),
        (["hip thrust", "glute bridge"], [
            m(["Bel çox əyilir", "Over-arching the back", "Bel aşırı çukurlaşıyor", "Прогиб в пояснице"],
              ["Çənə aşağı, qabırğa aşağı", "Chin and ribs down", "Çene ve kaburga aşağı", "Подбородок и рёбра вниз"]),
            m(["Ayaqlar çox uzaq", "Feet too far out", "Ayaklar çok uzak", "Стопы слишком далеко"],
              ["Yuxarıda baldır dik", "Shins vertical at the top", "Üstte kaval dik", "Голени вертикально вверху"]),
            m(["Yuxarıda sıxmır", "No lockout squeeze", "Üstte sıkmıyor", "Нет сжатия вверху"],
              ["Sağrını 1 saniyə sıx", "Squeeze glutes 1 s", "Kalçayı 1 sn sık", "Сожми ягодицы на 1 с"])]),
        (["calf raise"], [
            m(["Yaylanır", "Bouncing", "Zıplıyor", "Пружинит"],
              ["Aşağıda 1 saniyə dayan", "Pause 1 s at the bottom", "Altta 1 sn dur", "Пауза 1 с внизу"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Tam aşağı, tam yuxarı", "Full stretch, full rise", "Tam aşağı, tam yukarı", "Полная амплитуда"]),
            m(["Dizlər bükülür", "Bending the knees", "Dizler bükülüyor", "Сгибает колени"],
              ["Dizlər düz", "Knees straight", "Dizler düz", "Колени прямые"])]),
        (["hammer curl"], [
            m(["Silkələyir", "Swinging", "Savuruyor", "Раскачка"],
              ["Dirsəklər sabit", "Elbows still", "Dirsekler sabit", "Локти неподвижны"]),
            m(["Biləklər bükülür", "Wrists bend", "Bilekler bükülüyor", "Сгибает запястья"],
              ["Bilək düz", "Wrists straight", "Bilek düz", "Запястья прямые"]),
            m(["Tez endirir", "Dropping fast", "Hızlı indiriyor", "Быстро опускает"],
              ["Yavaş endir", "Lower slowly", "Yavaş indir", "Опускай медленно"])]),
        (["curl"], [
            m(["Bədənlə silkələyir", "Swinging the body", "Vücutla savuruyor", "Раскачивает корпус"],
              ["Dik dur, dirsək sabit", "Stand tall, elbows still", "Dik dur, dirsek sabit", "Стой ровно, локти неподвижны"]),
            m(["Dirsəklər irəli gedir", "Elbows drift forward", "Dirsekler öne kayıyor", "Локти уходят вперёд"],
              ["Dirsəklər yanda", "Elbows by your sides", "Dirsekler yanda", "Локти у корпуса"]),
            m(["Yarım hərəkət", "Half reps", "Yarım tekrar", "Неполная амплитуда"],
              ["Qolu tam aç", "Straighten fully", "Kolu tam aç", "Разгибай полностью"])]),
        (["knee raise", "leg raise"], [
            m(["Yellənir", "Swinging", "Sallanıyor", "Раскачка"],
              ["Hər təkrarda dayan", "Pause each rep", "Her tekrarda dur", "Пауза каждый повтор"]),
            m(["Ayaqla qaldırır", "Hip flexors only", "Sadece bacakla", "Только ногами"],
              ["Çanağı yuxarı fırlat", "Curl the pelvis up", "Leğeni yukarı kıvır", "Подкручивай таз"]),
            m(["Tez endirir", "Dropping fast", "Hızlı indiriyor", "Быстро опускает"],
              ["Yavaş endir", "Lower slowly", "Yavaş indir", "Опускай медленно"])]),
        (["plank"], [
            m(["Bel aşağı düşür", "Hips sag", "Kalça düşüyor", "Провисает таз"],
              ["Bədən düz xətt", "Body in one line", "Vücut düz çizgi", "Тело в одну линию"]),
            m(["Kalça çox yuxarı", "Hips too high", "Kalça çok yukarıda", "Таз слишком высоко"],
              ["Sağrını sıx", "Squeeze glutes", "Kalçayı sık", "Сожми ягодицы"]),
            m(["Nəfəsi saxlayır", "Holding breath", "Nefesini tutuyor", "Задерживает дыхание"],
              ["Sakit nəfəs al", "Breathe steadily", "Sakin nefes al", "Дыши ровно"])]),
    ]

    static func forExercise(_ name: String) -> [ExerciseMistake] {
        let n = " " + name.lowercased() + " "      // padded, so " rdl " matches the word, not "hurdle"
        return table.first { row in row.keys.contains { n.contains($0) } }?.items ?? []
    }

    /// Bodyweight moves you can do at home; everything else is a gym move.
    static func isHome(_ name: String) -> Bool {
        let n = name.lowercased()
        let home = ["push-up", "push up", "pushup", "pull-up", "pull up", "chin-up", "dip", "plank", "lunge", "bodyweight",
                    "glute bridge", "crunch", "burpee", "knee raise", "leg raise", "band"]
        return home.contains { n.contains($0) }
    }
}

/// The card on the exercise page. Hidden when Paya has no mistakes and no alternatives for it.
struct ExerciseMistakesCard: View {
    let exerciseName: String
    let muscleGroup: String
    let alternatives: [String]
    let onSwap: (String) -> Void

    @State private var swapped: String?

    var body: some View {
        let items = ExerciseMistakes.forExercise(exerciseName)
        if !items.isEmpty || !alternatives.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !items.isEmpty {
                    Text(W3.t("Common mistakes").uppercased())
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    ForEach(Array(items.enumerated()), id: \.offset) { _, m in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "xmark")
                                .font(.pulse(size: 12, weight: .heavy))
                                .foregroundColor(Pulse.criticalText)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Pulse.critical.opacity(0.18)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: m.wrongText).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: m.fixText).font(.pulse(size: 13)).foregroundColor(Pulse.positive)
                            }
                        }
                        .frame(minHeight: 44, alignment: .topLeading)
                    }
                }
                if !alternatives.isEmpty {
                    Text(W3.t("Alternatives").uppercased())
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .padding(.top, items.isEmpty ? 0 : 6)
                    ForEach(alternatives, id: \.self) { alt in
                        Button {
                            Haptics.success()
                            swapped = alt
                            onSwap(alt)
                        } label: {
                            HStack {
                                Text(verbatim: Tr.exercise(alt)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Spacer()
                                let home = ExerciseMistakes.isHome(alt)
                                Text(home ? W3.t("Home") : W3.t("Gym"))
                                    .font(.pulse(size: 13, weight: .semibold))
                                    .foregroundColor(home ? Pulse.positive : Pulse.energy)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if swapped != nil {
                        Text(W3.t("Swapped for today")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                    }
                }
            }
            .pulseSurface(radius: 20, padding: 16)
        }
    }
}
