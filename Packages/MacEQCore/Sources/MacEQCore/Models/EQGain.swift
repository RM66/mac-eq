import Foundation

public struct EQGain: Hashable, Codable, Sendable {
    public static let minTenths = -120
    public static let maxTenths = 120
    public static let zero = EQGain(tenths: 0)

    public let tenths: Int

    public var decibels: Double {
        Double(tenths) / 10.0
    }

    public init(tenths: Int) {
        self.tenths = min(Self.maxTenths, max(Self.minTenths, tenths))
    }

    public init(decibels: Double) {
        guard decibels.isFinite else {
            self.init(tenths: 0)
            return
        }
        let clamped = min(12.0, max(-12.0, decibels))
        self.init(tenths: Int((clamped * 10.0).rounded()))
    }

    public static func parse(_ text: String) -> EQGain? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasSuffix("db") {
            value.removeLast(2)
            value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        value = value.replacingOccurrences(of: ",", with: ".")
        guard !value.isEmpty, let decibels = Double(value) else {
            return nil
        }
        return EQGain(decibels: decibels)
    }

    public var formatted: String {
        let magnitude = Double(abs(tenths)) / 10.0
        let number = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), magnitude)
        if tenths > 0 {
            return "+\(number)"
        }
        if tenths < 0 {
            return "-\(number)"
        }
        return number
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let decibels = try container.decode(Double.self)
        self.init(decibels: decibels)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(decibels)
    }
}
