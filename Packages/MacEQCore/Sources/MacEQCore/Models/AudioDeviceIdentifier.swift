import Foundation

public struct AudioDeviceIdentifier: Hashable, Codable, Sendable {
    public let deviceUID: String
    public let dataSourceID: UInt32?

    public init(deviceUID: String, dataSourceID: UInt32? = nil) {
        self.deviceUID = deviceUID
        self.dataSourceID = dataSourceID
    }

    public var storageKey: String {
        if let dataSourceID, dataSourceID != 0 {
            return "\(deviceUID)::src:\(dataSourceID)"
        }
        return deviceUID
    }
}
