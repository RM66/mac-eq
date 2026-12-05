import Foundation

public struct EQParameterSnapshot: Sendable, Equatable {
    public var bandMode: BandMode
    public var isEnabled: Bool
    public var outputTrimDB: Double
    public var gainsDB: (Double, Double, Double, Double, Double, Double, Double, Double, Double, Double)
    public var generation: UInt64

    public init(
        bandMode: BandMode,
        isEnabled: Bool,
        gainsDB: (Double, Double, Double, Double, Double, Double, Double, Double, Double, Double),
        generation: UInt64,
        outputTrimDB: Double = 0
    ) {
        self.bandMode = bandMode
        self.isEnabled = isEnabled
        self.outputTrimDB = outputTrimDB
        self.gainsDB = gainsDB
        self.generation = generation
    }

    public init(
        bandMode: BandMode,
        isEnabled: Bool,
        gains: [EQGain],
        generation: UInt64,
        outputTrimDB: Double = 0
    ) {
        let normalized = BandModeInterpolator.normalizedGains(gains, for: bandMode)
        var values = Array(repeating: 0.0, count: 10)
        for index in normalized.indices {
            values[index] = normalized[index].decibels
        }
        self.init(
            bandMode: bandMode,
            isEnabled: isEnabled,
            gainsDB: (
                values[0], values[1], values[2], values[3], values[4],
                values[5], values[6], values[7], values[8], values[9]
            ),
            generation: generation,
            outputTrimDB: outputTrimDB
        )
    }

    public static func flat(generation: UInt64 = 0) -> EQParameterSnapshot {
        EQParameterSnapshot(
            bandMode: .ten,
            isEnabled: true,
            gainsDB: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
            generation: generation
        )
    }

    public func gain(at index: Int) -> Double {
        precondition(index >= 0 && index < 10)
        switch index {
        case 0: return gainsDB.0
        case 1: return gainsDB.1
        case 2: return gainsDB.2
        case 3: return gainsDB.3
        case 4: return gainsDB.4
        case 5: return gainsDB.5
        case 6: return gainsDB.6
        case 7: return gainsDB.7
        case 8: return gainsDB.8
        default: return gainsDB.9
        }
    }

    public static func == (lhs: EQParameterSnapshot, rhs: EQParameterSnapshot) -> Bool {
        lhs.bandMode == rhs.bandMode
            && lhs.isEnabled == rhs.isEnabled
            && lhs.outputTrimDB == rhs.outputTrimDB
            && lhs.generation == rhs.generation
            && lhs.gainsDB.0 == rhs.gainsDB.0
            && lhs.gainsDB.1 == rhs.gainsDB.1
            && lhs.gainsDB.2 == rhs.gainsDB.2
            && lhs.gainsDB.3 == rhs.gainsDB.3
            && lhs.gainsDB.4 == rhs.gainsDB.4
            && lhs.gainsDB.5 == rhs.gainsDB.5
            && lhs.gainsDB.6 == rhs.gainsDB.6
            && lhs.gainsDB.7 == rhs.gainsDB.7
            && lhs.gainsDB.8 == rhs.gainsDB.8
            && lhs.gainsDB.9 == rhs.gainsDB.9
    }

    public func gainsArray() -> [Double] {
        (0..<bandMode.bandCount).map { gain(at: $0) }
    }
}
