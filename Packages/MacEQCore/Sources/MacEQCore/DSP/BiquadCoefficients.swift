import Foundation

public struct BiquadCoefficients: Equatable, Sendable {
    public var b0: Double
    public var b1: Double
    public var b2: Double
    public var a1: Double
    public var a2: Double

    public static let unity = BiquadCoefficients(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0)

    public var isUnity: Bool {
        b0 == 1 && b1 == 0 && b2 == 0 && a1 == 0 && a2 == 0
    }

    public static func peakingEQ(
        frequencyHz: Double,
        qFactor: Double,
        gainDB: Double,
        sampleRate: Double
    ) -> BiquadCoefficients {
        guard sampleRate.isFinite, sampleRate > 0,
              frequencyHz.isFinite, frequencyHz > 0,
              qFactor.isFinite, qFactor > 0,
              gainDB.isFinite,
              abs(gainDB) >= 0.001,
              frequencyHz < 0.45 * sampleRate else {
            return .unity
        }

        let amplitude = pow(10.0, gainDB / 40.0)
        let omega = 2.0 * Double.pi * frequencyHz / sampleRate
        let sine = sin(omega)
        let cosine = cos(omega)
        let alpha = sine / (2.0 * qFactor)

        let rawB0 = 1.0 + alpha * amplitude
        let rawB1 = -2.0 * cosine
        let rawB2 = 1.0 - alpha * amplitude
        let rawA0 = 1.0 + alpha / amplitude
        let rawA1 = -2.0 * cosine
        let rawA2 = 1.0 - alpha / amplitude

        return BiquadCoefficients(
            b0: rawB0 / rawA0,
            b1: rawB1 / rawA0,
            b2: rawB2 / rawA0,
            a1: rawA1 / rawA0,
            a2: rawA2 / rawA0
        )
    }

    public func magnitudeDB(at frequencyHz: Double, sampleRate: Double) -> Double {
        guard sampleRate > 0, frequencyHz >= 0 else {
            return 0
        }
        if isUnity {
            return 0
        }

        let omega = 2.0 * Double.pi * frequencyHz / sampleRate
        let phi = sin(omega / 2.0)
        let phiSquared = phi * phi

        let numeratorBase = b0 + b1 + b2
        let numerator = numeratorBase * numeratorBase
            - 4.0 * (b0 * b1 + 4.0 * b0 * b2 + b1 * b2) * phiSquared
            + 16.0 * b0 * b2 * phiSquared * phiSquared

        let denominatorBase = 1.0 + a1 + a2
        let denominator = denominatorBase * denominatorBase
            - 4.0 * (a1 + 4.0 * a2 + a1 * a2) * phiSquared
            + 16.0 * a2 * phiSquared * phiSquared

        guard denominator > 0 else {
            return 0
        }
        return 10.0 * log10(max(numerator / denominator, 1e-12))
    }
}
