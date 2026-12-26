import WidgetKit
import SwiftUI

@main
struct PayaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RecoveryWidget()
        NutritionWidget()
        HydrationWidget()
        TrainingWidget()
        PayaSessionLiveActivityV2()
        DoseLiveActivityWidget()   // backlog wave 2: dose reminder on Lock Screen and Dynamic Island   // backlog wave 1: lock screen steppers; old PayaSessionLiveActivity kept in the project
        DoseNextWidget()           // backlog wave 2: Lock Screen widget with the next dose (turns due on time)
    }
}
