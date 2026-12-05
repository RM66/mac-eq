import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginService {
    private let defaultsKey = "hasConfiguredInitialLaunchAtLogin"

    var status: SMAppService.Status {
        SMAppService.mainApp.status
    }

    var isEnabled: Bool {
        status == .enabled
    }

    func configureInitialRegistrationIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: defaultsKey) else { return }
        do {
            try SMAppService.mainApp.register()
            defaults.set(true, forKey: defaultsKey)
        } catch {
            if status == .enabled || status == .requiresApproval {
                defaults.set(true, forKey: defaultsKey)
            }
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
