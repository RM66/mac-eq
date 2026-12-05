import Foundation

public struct SoftLimiter: Sendable {
    public let thresholdLinear: Double
    public let ceilingLinear: Double
    public let attackCoefficient: Double
    public let releaseCoefficient: Double

    private var envelopeGain: Double

    public init(
        sampleRate: Double,
        thresholdDBFS: Double = -1.0,
        ceilingDBFS: Double = -0.1,
        attackTimeSeconds: Double = 0.0005,
        releaseTimeSeconds: Double = 0.080
    ) {
        thresholdLinear = pow(10.0, thresholdDBFS / 20.0)
        ceilingLinear = pow(10.0, ceilingDBFS / 20.0)
        attackCoefficient = 1.0 - exp(-1.0 / max(1.0, attackTimeSeconds * sampleRate))
        releaseCoefficient = 1.0 - exp(-1.0 / max(1.0, releaseTimeSeconds * sampleRate))
        envelopeGain = 1.0
    }

    public mutating func reset() {
        envelopeGain = 1.0
    }

    public mutating func processFramePeak(_ peak: Double) -> Double {
        guard peak.isFinite else {
            envelopeGain = 0
            return 0
        }

        let requiredGain: Double
        if peak > thresholdLinear, peak > 0 {
            requiredGain = min(1.0, ceilingLinear / peak)
        } else {
            requiredGain = 1.0
        }

        if requiredGain < envelopeGain {
            envelopeGain += attackCoefficient * (requiredGain - envelopeGain)
        } else {
            envelopeGain += releaseCoefficient * (requiredGain - envelopeGain)
        }

        if abs(envelopeGain - 1.0) < 1e-6 {
            envelopeGain = 1.0
        }
        return envelopeGain
    }

    public func softClip(_ input: Double) -> Double {
        guard input.isFinite else {
            return 0
        }
        let magnitude = abs(input)
        guard magnitude > ceilingLinear else {
            return input
        }

        let sign = input < 0 ? -1.0 : 1.0
        let headroom = 1.0 - ceilingLinear
        let excess = magnitude - ceilingLinear
        let compressed = ceilingLinear + headroom * (excess / (1.0 + excess))
        return sign * min(compressed, 0.995)
    }
}
