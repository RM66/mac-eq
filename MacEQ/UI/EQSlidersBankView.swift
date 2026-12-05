import SwiftUI
import MacEQCore

struct EQSlidersBankView: View {
    let controller: EQAppController

    var body: some View {
        HStack(alignment: .top, spacing: spacing) {
            ForEach(Array(controller.activeProfile.bandMode.frequenciesHz.enumerated()), id: \.offset) { index, frequency in
                VStack(spacing: 5) {
                    Text(Self.label(for: frequency))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(EQDesignTokens.secondaryText)
                        .frame(height: 14)

                    if controller.activeProfile.gains.indices.contains(index) {
                        VerticalEQSlider(
                            gain: controller.activeProfile.gains[index],
                            frequencyLabel: Self.label(for: frequency),
                            accessibilityName: "Band \(index + 1)",
                            onInteractionStart: controller.beginUserInteraction,
                            onGainChange: { gain in
                                controller.setBandGain(index: index, gain: gain)
                            }
                        )

                        BandValueTextField(
                            gain: controller.activeProfile.gains[index],
                            label: "Band \(index + 1)",
                            onInteractionStart: controller.beginUserInteraction,
                            onCommit: { gain in
                                controller.setBandGain(index: index, gain: gain)
                            }
                        )
                    }
                }
                .frame(width: columnWidth)
                .id("\(controller.activeProfile.bandMode.rawValue)-\(index)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var spacing: CGFloat {
        controller.activeProfile.bandMode == .five ? EQDesignTokens.sliderSpacingFive : EQDesignTokens.sliderSpacingTen
    }

    private var columnWidth: CGFloat {
        controller.activeProfile.bandMode == .five ? 46 : 38
    }

    static func label(for frequency: Double) -> String {
        if frequency >= 1_000 {
            let value = frequency / 1_000
            return value.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0fk", value)
                : String(format: "%.1fk", value)
        }
        return String(format: "%.0f", frequency)
    }
}
