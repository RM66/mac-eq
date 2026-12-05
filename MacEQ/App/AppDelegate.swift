import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: EQAppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.applicationWillTerminate()
    }

    @objc private func handleWillSleep() {
        controller?.prepareForSleep()
    }

    @objc private func handleDidWake() {
        controller?.handleWake()
    }
}
