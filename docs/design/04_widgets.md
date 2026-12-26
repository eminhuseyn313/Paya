# 04 Widgets: honest inventory

## What exists (checked in code)
Extension target: PayaWidgets (folder PayaWidgets, bundle id Paya.Paya.PayaWidgets, embedded in the Paya app).
The folder is a file-system synchronized group. New Swift files in it join the target on their own. No project file edit is needed.
Bundle: PayaWidgets/PayaWidgetsBundle.swift registers RecoveryWidget, NutritionWidget, HydrationWidget, TrainingWidget and PayaSessionLiveActivity (Live Activity, not a Home Screen widget).

The review was wrong: all four widgets exist, all in PayaWidgets/RecoveryWidget.swift.
What WAS true: before this change they were weak. Nutrition and Hydration used thin bars, not rings. Training had no exercise count and no week progress.

| Widget | kind | Sizes | Shows now |
|---|---|---|---|
| Recovery & Today | PayaRecoveryWidget | small, medium | score, band, training day label, 3 mini bars (unchanged apart from the dark background) |
| Nutrition | PayaNutritionWidget | small, medium | small: protein ring + calories ring. medium: unchanged text and bars |
| Hydration | PayaHydrationWidget | small | water ring (ml in centre), glasses left or "Target reached" |
| Today's Training | PayaTrainingWidget | small | day name, exercise count, "N of M workouts" this week with bar. Rest day shows streak |

## Data sharing
- App Group: group.Paya.Paya.shared (entitlements on app and PayaWidgets).
- Key widget_snapshot holds one JSON (PayaWidgetSnapshot). Key paya_language mirrors the in-app language.
- Writer: Paya/WidgetSnapshotWriter.swift (WidgetSnapshotWriter.write). It saves the JSON and calls WidgetCenter.shared.reloadAllTimelines().
- Callers: DashboardView, TodayView, PulseDashboard (each after their daily refresh).
- Reader: PayaProvider in the widget (refresh every 30 min as a fallback).
- PayaWidgetSnapshot is declared twice (app and widget). The two copies must stay identical.
- New optional fields: exerciseCount, weekWorkoutsDone, weekWorkoutsPlanned. Optional, so old saved data still decodes.
- Week count: distinct days with a completed session since Monday, out of scheduled training days (weekday 1 to 7).

## Limits
- Data only updates when the app refreshes the Home screen. Logging water or food in the app does not refresh the widget until the next dashboard load.
- Widgets use local colours (PayaWidgetStyle). Pulse colours are not shared with the extension.
- Not compiled or run here (no Swift compiler).
