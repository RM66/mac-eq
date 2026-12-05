import SwiftUI

struct MenuBarIconView: View {
    let controller: EQAppController

    var body: some View {
        Image(systemName: iconName)
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(iconColor)
            .accessibilityLabel("MacEQ")
    }

    private var iconName: String {
        if controller.engineState.isPermissionIssue {
            return "slider.vertical.3"
        }
        return controller.activeProfile.requiresProcessing ? "slider.vertical.3" : "slider.vertical.3"
    }

    private var iconColor: Color {
        if controller.engineState.isPermissionIssue {
            return .red
        }
        if !controller.activeProfile.isEnabled || controller.activeProfile.isFlat {
            return .white.opacity(0.55)
        }
        return .white
    }
}
