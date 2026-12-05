import Foundation

public struct BiquadFilterBank: Sendable {
    public static let maxBands = 10
    public static let maxChannels = 8

    private var z1: [Double]
    private var z2: [Double]
    private var coefficients: [BiquadCoefficients]
    private var qFactors: [Double]
    private var frequenciesHz: [Double]
    private var sampleRate: Double

    public private(set) var bandCount: Int

    public init() {
        z1 = Array(repeating: 0, count: Self.maxBands * Self.maxChannels)
        z2 = Array(repeating: 0, count: Self.maxBands * Self.maxChannels)
        coefficients = Array(repeating: .unity, count: Self.maxBands)
        qFactors = Array(repeating: 1, count: Self.maxBands)
        frequenciesHz = Array(repeating: 1_000, count: Self.maxBands)
        sampleRate = 48_000
        bandCount = 0
    }

    public mutating func configure(
        mode: BandMode,
        gainsDB: [Double],
        sampleRate: Double
    ) {
        let count = min(Self.maxBands, mode.bandCount, gainsDB.count)
        bandCount = count
        self.sampleRate = sampleRate

        for index in 0..<Self.maxBands {
            coefficients[index] = .unity
            if index < count {
                frequenciesHz[index] = mode.frequency(at: index)
                qFactors[index] = mode.qFactor
            }
        }

        for index in 0..<count {
            coefficients[index] = BiquadCoefficients.peakingEQ(
                frequencyHz: frequenciesHz[index],
                qFactor: qFactors[index],
                gainDB: gainsDB[index],
                sampleRate: sampleRate
            )
        }
        reset()
    }

    public mutating func updateBand(_ index: Int, gainDB: Double) {
        guard index >= 0, index < bandCount else {
            return
        }
        coefficients[index] = BiquadCoefficients.peakingEQ(
            frequencyHz: frequenciesHz[index],
            qFactor: qFactors[index],
            gainDB: gainDB,
            sampleRate: sampleRate
        )
    }

    public mutating func reset() {
        z1.withUnsafeMutableBufferPointer { buffer in
            buffer.update(repeating: 0)
        }
        z2.withUnsafeMutableBufferPointer { buffer in
            buffer.update(repeating: 0)
        }
    }

    public mutating func processSample(_ input: Double, channel: Int) -> Double {
        var sample = input
        guard channel >= 0, channel < Self.maxChannels else {
            return sample
        }

        for band in 0..<bandCount {
            let coefficient = coefficients[band]
            if coefficient.isUnity {
                continue
            }
            let stateIndex = band * Self.maxChannels + channel
            let output = coefficient.b0 * sample + z1[stateIndex]
            z1[stateIndex] = coefficient.b1 * sample - coefficient.a1 * output + z2[stateIndex]
            z2[stateIndex] = coefficient.b2 * sample - coefficient.a2 * output
            sample = output
        }
        return sample
    }

    public mutating func flushDenormals(activeChannelCount: Int) {
        let channels = min(activeChannelCount, Self.maxChannels)
        for band in 0..<bandCount {
            for channel in 0..<channels {
                let index = band * Self.maxChannels + channel
                if abs(z1[index]) < 1e-15 {
                    z1[index] = 0
                }
                if abs(z2[index]) < 1e-15 {
                    z2[index] = 0
                }
            }
        }
    }
}
