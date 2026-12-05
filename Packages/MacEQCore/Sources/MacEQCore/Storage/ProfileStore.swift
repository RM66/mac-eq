import Foundation

public struct ProfileStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func `default`() -> ProfileStore {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return ProfileStore(
            fileURL: baseURL
                .appendingPathComponent("MacEQ", isDirectory: true)
                .appendingPathComponent("profiles.json", isDirectory: false)
        )
    }

    public func load() -> EQProfilesDocument {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return EQProfilesDocument()
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode(EQProfilesDocument.self, from: data)
            guard decoded.schemaVersion <= EQProfilesDocument.currentSchemaVersion else {
                backupCorruptedFile()
                return EQProfilesDocument()
            }
            return normalized(decoded)
        } catch {
            backupCorruptedFile()
            return EQProfilesDocument()
        }
    }

    public func save(_ document: EQProfilesDocument) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        var documentToWrite = normalized(document)
        documentToWrite.schemaVersion = EQProfilesDocument.currentSchemaVersion

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(documentToWrite)
        try data.write(to: fileURL, options: .atomic)
    }

    public func loadProfile(for identifier: AudioDeviceIdentifier, displayName: String) -> DeviceEQProfile {
        let key = identifier.storageKey
        if var existing = load().profiles[key] {
            existing.lastKnownName = displayName
            existing.normalize()
            return existing
        }
        return DeviceEQProfile(deviceKey: key, lastKnownName: displayName)
    }

    private func normalized(_ document: EQProfilesDocument) -> EQProfilesDocument {
        var normalizedDocument = document
        for (key, var profile) in normalizedDocument.profiles {
            profile.normalize()
            normalizedDocument.profiles[key] = profile
        }
        return normalizedDocument
    }

    private func backupCorruptedFile() {
        let backupURL = fileURL.deletingLastPathComponent().appendingPathComponent("profiles.corrupted.json")
        do {
            if FileManager.default.fileExists(atPath: backupURL.path) {
                try FileManager.default.removeItem(at: backupURL)
            }
            try FileManager.default.moveItem(at: fileURL, to: backupURL)
        } catch {
        }
    }
}
