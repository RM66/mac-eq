import SwiftUI

@main
struct MacEQApp: App {
    @State private var controller: EQAppController
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        let controller = EQAppController()
        _controller = State(initialValue: controller)
        controller.start()
    }

    var body: some Scene {
        MenuBarExtra {
            EqualizerPopoverView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                }
        } label: {
            MenuBarIconView(controller: controller)
                .onAppear {
                    appDelegate.controller = controller
                }
        }
        .menuBarExtraStyle(.window)
    }
}
