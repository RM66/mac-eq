import Foundation

public struct DeviceEQProfile: Codable, Equatable, Sendable {
    public let deviceKey: String
    public var lastKnownName: String
    public var isEnabled: Bool
    public var bandMode: BandMode
    public var gains: [EQGain]
    public var exactTenBandSnapshot: [EQGain]?
    public var updatedAt: Date

    public init(
        deviceKey: String,
        lastKnownName: String,
        isEnabled: Bool = true,
        bandMode: BandMode = .ten,
        gains: [EQGain]? = nil,
        exactTenBandSnapshot: [EQGain]? = nil,
        updatedAt: Date = Date()
    ) {
        self.deviceKey = deviceKey
        self.lastKnownName = lastKnownName
        self.isEnabled = isEnabled
        self.bandMode = bandMode
        self.gains = gains ?? Array(repeating: .zero, count: bandMode.bandCount)
        self.exactTenBandSnapshot = exactTenBandSnapshot
        self.updatedAt = updatedAt
        normalize()
    }

    public var isFlat: Bool {
        gains.allSatisfy { $0.tenths == 0 }
    }

    public var requiresProcessing: Bool {
        isEnabled && !isFlat
    }

    public mutating func normalize() {
        if gains.count != bandMode.bandCount {
            gains = BandModeInterpolator.normalizedGains(gains, for: bandMode)
        }
        if let exactTenBandSnapshot, exactTenBandSnapshot.count != BandMode.ten.bandCount {
            self.exactTenBandSnapshot = nil
        }
    }
}
