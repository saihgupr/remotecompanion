import WidgetKit
import SwiftUI

@main
struct RCWidgetBundle: WidgetBundle {
    var body: some Widget {
        RCAssistantWidget()
        RCButtonsWidgetSlot1()
        RCButtonsWidgetSlot2()
        RCButtonsWidgetSlot3()
        RCButtonsWidgetSlot4()
    }
}
