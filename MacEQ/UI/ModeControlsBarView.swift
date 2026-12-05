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
            .frame(width: 176)

            Spacer()

            if controller.activeProfile.bandMode == .five,
               controller.activeProfile.exactTenBandSnapshot != nil {
                Label("Original 10-band curve saved", systemImage: "checkmark.circle")
                    .font(.caption2)
                    .foregroundStyle(EQDesignTokens.secondaryText)
                    .lineLimit(1)
            }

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
