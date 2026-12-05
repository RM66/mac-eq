import Foundation

public struct EQProfilesDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var profiles: [String: DeviceEQProfile]

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        profiles: [String: DeviceEQProfile] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
    }
}
