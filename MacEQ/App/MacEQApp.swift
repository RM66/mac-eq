import SwiftUI

@main
struct MacEQApp: App {
    @State private var controller = EQAppController()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            EqualizerPopoverView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                    controller.start()
                }
        } label: {
            MenuBarIconView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                    controller.start()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
