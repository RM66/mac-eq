import Foundation

public enum AutomaticGainCompensation {
    private static let safetyMarginScale = 1.2
    private static let maximumAttenuationDB = 24.0
    private static let evaluationPointCount = 128

    public static func outputTrimDB(
        mode: BandMode,
        gains: [EQGain],
        sampleRate: Double
    ) -> Double {
        guard sampleRate.isFinite, sampleRate > 0 else {
            return 0
        }

        let minimumFrequencyHz = 20.0
        let maximumFrequencyHz = min(20_000.0, sampleRate * 0.45)
        guard maximumFrequencyHz > minimumFrequencyHz else {
            return 0
        }

        let points = FrequencyResponseEvaluator.evaluate(
            mode: mode,
            gains: gains,
            sampleRate: sampleRate,
            pointCount: evaluationPointCount,
            minimumFrequencyHz: minimumFrequencyHz,
            maximumFrequencyHz: maximumFrequencyHz
        )

        let meanPower = points.reduce(0.0) { partial, point in
            partial + pow(10.0, point.magnitudeDB / 10.0)
        } / Double(points.count)
        let powerGainDB = 10.0 * log10(meanPower)
        guard powerGainDB > 0 else {
            return 0
        }

        return -min(maximumAttenuationDB, powerGainDB * safetyMarginScale)
    }
}
