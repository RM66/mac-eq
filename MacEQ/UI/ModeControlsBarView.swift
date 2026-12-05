import SwiftUI
import MacEQCore

struct ModeControlsBarView: View {
    let controller: EQAppController

    var body: some View {
        HStack(spacing: 10) {
            Picker("Band mode", selection: modeBinding) {
                Text("5 Bands").tag(BandMode.five)
                Text("10 Bands").tag(BandMode.ten)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Band mode")
            .frame(width: 176, alignment: .leading)

            Spacer()

            Button("Reset") {
                controller.resetCurrentDevice()
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .help("Reset all bands for this output device")
        }
    }

    private var modeBinding: Binding<BandMode> {
        Binding(
            get: { controller.activeProfile.bandMode },
            set: { controller.setBandMode($0) }
        )
    }
}
