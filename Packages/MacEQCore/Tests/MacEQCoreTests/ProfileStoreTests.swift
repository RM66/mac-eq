import XCTest
@testable import MacEQCore

final class ProfileStoreTests: XCTestCase {
    private func makeStore() throws -> (ProfileStore, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacEQCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("profiles.json")
        return (ProfileStore(fileURL: fileURL), directory)
    }

    func testSaveAndLoadMultipleProfiles() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let first = DeviceEQProfile(
            deviceKey: "device-a",
            lastKnownName: "Device A",
            isEnabled: true,
            bandMode: .five,
            gains: [EQGain(decibels: 1.0), .zero, .zero, .zero, .zero],
            exactTenBandSnapshot: nil,
            updatedAt: date
        )
        let second = DeviceEQProfile(
            deviceKey: "device-b::src:123",
            lastKnownName: "Device B",
            isEnabled: false,
            bandMode: .ten,
            gains: Array(repeating: .zero, count: 10),
            exactTenBandSnapshot: [EQGain(decibels: 3.0)] + Array(repeating: .zero, count: 9),
            updatedAt: date
        )

        let document = EQProfilesDocument(profiles: [
            first.deviceKey: first,
            second.deviceKey: second
        ])
        try store.save(document)

        let loaded = store.load()
        XCTAssertEqual(loaded.schemaVersion, EQProfilesDocument.currentSchemaVersion)
        XCTAssertEqual(loaded.profiles.count, 2)
        XCTAssertEqual(loaded.profiles[first.deviceKey], first)
        XCTAssertEqual(loaded.profiles[second.deviceKey], second)
    }

    func testUnknownDeviceGetsFlatTenBandProfile() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let identifier = AudioDeviceIdentifier(deviceUID: "bluetooth-device", dataSourceID: nil)
        let profile = store.loadProfile(for: identifier, displayName: "AirPods")

        XCTAssertEqual(profile.deviceKey, identifier.storageKey)
        XCTAssertEqual(profile.lastKnownName, "AirPods")
        XCTAssertTrue(profile.isEnabled)
        XCTAssertEqual(profile.bandMode, .ten)
        XCTAssertEqual(profile.gains, Array(repeating: .zero, count: 10))
        XCTAssertTrue(profile.isFlat)
        XCTAssertFalse(profile.requiresProcessing)
    }

    func testCorruptedJSONIsBackedUpAndReplacedWithEmptyDocument() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try Data("not valid json".utf8).write(to: store.fileURL)
        let loaded = store.load()

        XCTAssertEqual(loaded, EQProfilesDocument())
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.fileURL.path))
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: store.fileURL.deletingLastPathComponent()
                    .appendingPathComponent("profiles.corrupted.json").path
            )
        )
    }

    func testSaveNormalizesGainCountAndInvalidSnapshot() throws {
        let (store, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        var profile = DeviceEQProfile(
            deviceKey: "device",
            lastKnownName: "Device",
            bandMode: .ten,
            gains: [EQGain(decibels: 2.0)],
            exactTenBandSnapshot: [.zero]
        )
        profile.updatedAt = Date(timeIntervalSince1970: 1_700_000_000)

        try store.save(EQProfilesDocument(profiles: [profile.deviceKey: profile]))
        let loaded = store.load().profiles[profile.deviceKey]

        XCTAssertEqual(loaded?.gains.count, 10)
        XCTAssertEqual(loaded?.gains[0], EQGain(decibels: 2.0))
        XCTAssertNil(loaded?.exactTenBandSnapshot)
    }
}
