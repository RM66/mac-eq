import SwiftUI
import CoreAudio

struct DeviceHeaderView: View {
    let controller: EQAppController

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: deviceSymbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white.opacity(0.88))
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.activeDevice?.name ?? "No Output Device")
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(EQDesignTokens.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Toggle("EQ Enabled", isOn: enabledBinding)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityLabel("EQ enabled")
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { controller.activeProfile.isEnabled },
            set: { controller.setEnabled($0) }
        )
    }

    private var subtitle: String {
        guard let device = controller.activeDevice else {
            return "Choose an output device in System Settings"
        }
        let rate = device.sampleRate / 1000
        let rateText = rate.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f kHz", rate)
            : String(format: "%.1f kHz", rate)
        return "\(rateText) • \(controller.engineState.userFacingDescription)"
    }

    private var deviceSymbol: String {
        guard let type = controller.activeDevice?.transportType else {
            return "speaker.slash"
        }
        switch type {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return "headphones"
        case kAudioDeviceTransportTypeBuiltIn:
            return "speaker.wave.2"
        case kAudioDeviceTransportTypeUSB:
            return "cable.connector"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return "tv"
        case kAudioDeviceTransportTypeAirPlay:
            return "airplayaudio"
        default:
            return "speaker"
        }
    }
}
