# Məşq › Proqram and Tarixçə rebuilt to the Məşq C mock (FIXES-23DEC §6, 23 Dec)

Not compiled here (no Swift compiler). Done only when Emin's screenshot shows it.

## Proqram (TrainProgramPaneC.swift)
- Hazırlıq və qızınma card: Sürətli mobillik yoxlaması (10 san / Bu gün edildi), Məşq icmalın
  (bax, yenidən yarat), Məşq bloku (Həftə N), Qızınma (N dəq), Ağıllı qızınma (N set · ~N dəq).
  Rows open their sheets; the warm-up cards open already expanded.
- Zal yol xəritəsi card: 2 tiles (gün / həftə, X/Y əsas hərəkət artır) + Harada olduğunuz (full roadmap).
- Növbəti 2 həftə: priorities, tap to read, Tətbiq et → Tətbiq olundu + Geri al; "Yalnız məsləhətdir" note.
- AI yol xəritəsini al (violet), errors under it. Yol xəritəniz, Paya nəyi paylaşır (rule-based / Apple Intelligence line).
- Kept: Program gap card, Tidy days banner, Güc büdcəsi (live only), weekly automatic AI run.
- Added (brief "Mən from code"): Proqram card with the ••• tools (yoxlama, seç, günlər, fərdiləşdir,
  səliqə, səliqəni geri qaytar, keçmiş məşq). Mənim yolum, Hərəkət kitabxanası (count).

## Tarixçə (TrainHistoryPaneC.swift)
- Zal məşqləri first (date tile in the day colour), then Digər fəaliyyətlər (walks etc. with their icon).
- One row per real workout (display-only dedup on top of SessionDedup).
- Kept: volume (kq/lb), duration, flare flame, Apple Fitness mark, share button, long-press menu
  (share, edit, delete), Apple workouts open their activity page, empty state + Keçmiş məşqi qeyd et.
- New workout sheet (mock "past"): set / kq / dəq tiles, exercises with sets and top set, Təkrarla
  (opens that day on Məşq), Məşq xülasəsi, Paylaş, Redaktə et, Sil (asks first).
- SessionHistoryCardV2 is unchanged and still used on İrəliləyiş, Həftən and Trendlər.
