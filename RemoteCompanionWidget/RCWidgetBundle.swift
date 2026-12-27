import WidgetKit
import SwiftUI

@main
struct RCWidgetBundle: WidgetBundle {
    var body: some Widget {
        RCAssistantWidget()
        RCButtonsWidgets1().body
        RCButtonsWidgets2().body
    }
}

// A bundle holds up to ten
struct RCButtonsWidgets1: WidgetBundle {
    var body: some Widget {
        RCButtonsWidgetSlot1()
        RCButtonsWidgetSlot2()
        RCButtonsWidgetSlot3()
        RCButtonsWidgetSlot4()
        RCButtonsWidgetSlot5()
        RCButtonsWidgetSlot6()
        RCButtonsWidgetSlot7()
        RCButtonsWidgetSlot8()
        RCButtonsWidgetSlot9()
        RCButtonsWidgetSlot10()
    }
}

struct RCButtonsWidgets2: WidgetBundle {
    var body: some Widget {
        RCButtonsWidgetSlot11()
        RCButtonsWidgetSlot12()
        RCButtonsWidgetSlot13()
        RCButtonsWidgetSlot14()
        RCButtonsWidgetSlot15()
        RCButtonsWidgetSlot16()
        RCButtonsWidgetSlot17()
        RCButtonsWidgetSlot18()
        RCButtonsWidgetSlot19()
        RCButtonsWidgetSlot20()
    }
}
