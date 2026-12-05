import Foundation

public enum BandMode: String, Codable, CaseIterable, Hashable, Sendable {
    public enum FilterKind: Sendable {
        case lowShelf
        case peaking
        case highShelf
    }

    case five
    case ten

    public var bandCount: Int {
        switch self {
        case .five: 5
        case .ten: 10
        }
    }

    public var frequenciesHz: [Double] {
        switch self {
        case .five:
            [64, 250, 1_000, 4_000, 14_000]
        case .ten:
            [32, 64, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 14_000]
        }
    }

    public var labels: [String] {
        switch self {
        case .five:
            ["64", "250", "1k", "4k", "14k"]
        case .ten:
            ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "14k"]
        }
    }

    public var qFactor: Double {
        switch self {
        case .five:
            2.0 / 3.0
        case .ten:
            2.0.squareRoot()
        }
    }

    public var shelfSlope: Double {
        1.0
    }

    public func filterKind(at index: Int) -> FilterKind {
        precondition(index >= 0 && index < bandCount)
        if index == 0 {
            return .lowShelf
        }
        if index == bandCount - 1 {
            return .highShelf
        }
        return .peaking
    }

    public func filterFrequency(at index: Int) -> Double {
        let frequencies = frequenciesHz
        switch filterKind(at: index) {
        case .lowShelf:
            return (frequencies[0] * frequencies[1]).squareRoot()
        case .highShelf:
            return (frequencies[bandCount - 1] * frequencies[bandCount - 2]).squareRoot()
        case .peaking:
            return frequency(at: index)
        }
    }

    public func frequency(at index: Int) -> Double {
        precondition(index >= 0 && index < bandCount)
        switch self {
        case .five:
            switch index {
            case 0: return 64
            case 1: return 250
            case 2: return 1_000
            case 3: return 4_000
            default: return 14_000
            }
        case .ten:
            switch index {
            case 0: return 32
            case 1: return 64
            case 2: return 125
            case 3: return 250
            case 4: return 500
            case 5: return 1_000
            case 6: return 2_000
            case 7: return 4_000
            case 8: return 8_000
            default: return 14_000
            }
        }
    }

    public static let tenBandAnchorIndicesForFiveBand = [1, 3, 5, 7, 9]
}
