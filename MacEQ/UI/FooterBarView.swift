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


}
