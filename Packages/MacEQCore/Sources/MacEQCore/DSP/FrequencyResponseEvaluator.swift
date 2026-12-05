import Foundation

public struct FrequencyResponsePoint: Equatable, Sendable {
    public let frequencyHz: Double
    public let magnitudeDB: Double

    public init(frequencyHz: Double, magnitudeDB: Double) {
        self.frequencyHz = frequencyHz
        self.magnitudeDB = magnitudeDB
    }
}

public enum FrequencyResponseEvaluator {
    public static func evaluate(
        mode: BandMode,
        gains: [EQGain],
        sampleRate: Double = 48_000,
        pointCount: Int = 160,
        minimumFrequencyHz: Double = 20,
        maximumFrequencyHz: Double = 20_000
    ) -> [FrequencyResponsePoint] {
        precondition(pointCount > 1)
        precondition(minimumFrequencyHz > 0)
        precondition(maximumFrequencyHz > minimumFrequencyHz)

        let normalizedGains = BandModeInterpolator.normalizedGains(gains, for: mode)
        let coefficients = zip(mode.frequenciesHz, normalizedGains).map { frequency, gain in
            BiquadCoefficients.peakingEQ(
                frequencyHz: frequency,
                qFactor: mode.qFactor,
                gainDB: gain.decibels,
                sampleRate: sampleRate
            )
        }

        let ratio = maximumFrequencyHz / minimumFrequencyHz
        return (0..<pointCount).map { index in
            let fraction = Double(index) / Double(pointCount - 1)
            let frequency = minimumFrequencyHz * pow(ratio, fraction)
            let magnitude = coefficients.reduce(0.0) { partial, coefficient in
                partial + coefficient.magnitudeDB(at: frequency, sampleRate: sampleRate)
            }
            return FrequencyResponsePoint(frequencyHz: frequency, magnitudeDB: magnitude)
        }
    }
}
