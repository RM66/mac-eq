import SwiftUI

struct FooterBarView: View {
    let controller: EQAppController
    @Binding var showsKeyboardHelp: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Launch at Login", isOn: launchBinding)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.caption)

            if controller.launchAtLoginStatusDescription == "Requires approval" {
                Button("Approve") {
                    controller.openLoginItemsSettings()
                }
                .controlSize(.mini)
            }

            Spacer()

            Text(statusText)
                .font(.caption2)
                .foregroundStyle(statusColor)
                .lineLimit(1)

            Button {
                showsKeyboardHelp.toggle()
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .buttonStyle(.borderless)
            .help("Keyboard shortcuts")

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { controller.launchAtLoginService.isEnabled },
            set: { controller.setLaunchAtLogin($0) }
        )
    }

    private var statusText: String {
        switch controller.engineState {
        case .running:
            return "Processing"
        case .waitingForAudio:
            return "Waiting"
        case .probing:
            return "Checking access"
        case .permissionNeeded:
            return "Permission needed"
        case .idle:
            return controller.activeProfile.isEnabled && !controller.activeProfile.isFlat ? "Starting" : "Bypassed"
        case .unsupportedDevice(let message), .error(let message):
            return message
        }
    }

    private var statusColor: Color {
        switch controller.engineState {
        case .permissionNeeded, .unsupportedDevice, .error:
            return EQDesignTokens.warningOrange
        default:
            return EQDesignTokens.secondaryText
        }
    }
}
