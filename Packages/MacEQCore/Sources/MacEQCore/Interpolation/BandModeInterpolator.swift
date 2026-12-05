import Foundation

public enum BandModeInterpolator {
    public static func interpolate5To10(_ g5: [EQGain]) -> [EQGain] {
        precondition(g5.count == BandMode.five.bandCount, "Expected exactly 5 bands")

        func midpoint(_ lhs: EQGain, _ rhs: EQGain) -> EQGain {
            let averageTenths = (Double(lhs.tenths) + Double(rhs.tenths)) / 2.0
            return EQGain(tenths: Int(averageTenths.rounded()))
        }

        return [
            g5[0],
            g5[0],
            midpoint(g5[0], g5[1]),
            g5[1],
            midpoint(g5[1], g5[2]),
            g5[2],
            midpoint(g5[2], g5[3]),
            g5[3],
            midpoint(g5[3], g5[4]),
            g5[4]
        ]
    }

    public static func downsample10To5(_ g10: [EQGain]) -> [EQGain] {
        precondition(g10.count == BandMode.ten.bandCount, "Expected exactly 10 bands")

        let anchorIndices = BandMode.tenBandAnchorIndicesForFiveBand
        let anchors = anchorIndices.map { g10[$0] }
        let predicted = interpolate5To10(anchors)
        let residuals = zip(g10, predicted).map { actual, predictedValue in
            actual.decibels - predictedValue.decibels
        }

        let deltas = [
            0.50 * residuals[0] + 0.25 * residuals[2],
            0.25 * residuals[2] + 0.25 * residuals[4],
            0.25 * residuals[4] + 0.25 * residuals[6],
            0.25 * residuals[6] + 0.25 * residuals[8],
            0.25 * residuals[8]
        ]

        return anchors.enumerated().map { index, anchor in
            EQGain(decibels: anchor.decibels + deltas[index])
        }
    }

    public static func convert(_ gains: [EQGain], from sourceMode: BandMode, to targetMode: BandMode) -> [EQGain] {
        if sourceMode == targetMode {
            return normalizedGains(gains, for: targetMode)
        }

        switch (sourceMode, targetMode) {
        case (.five, .ten):
            return interpolate5To10(normalizedGains(gains, for: .five))
        case (.ten, .five):
            return downsample10To5(normalizedGains(gains, for: .ten))
        default:
            return normalizedGains(gains, for: targetMode)
        }
    }

    public static func normalizedGains(_ gains: [EQGain], for mode: BandMode) -> [EQGain] {
        if gains.count == mode.bandCount {
            return gains
        }
        var normalized = Array(gains.prefix(mode.bandCount))
        if normalized.count < mode.bandCount {
            normalized.append(contentsOf: repeatElement(.zero, count: mode.bandCount - normalized.count))
        }
        return normalized
    }
}
