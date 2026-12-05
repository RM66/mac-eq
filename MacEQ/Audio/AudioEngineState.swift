import Foundation

enum AudioEngineState: Equatable, Sendable {
    case idle
    case probing
    case waitingForAudio
    case running
    case permissionNeeded
    case unsupportedDevice(String)
    case error(String)

    var isPermissionIssue: Bool {
        self == .permissionNeeded
    }

    var userFacingDescription: String {
        switch self {
        case .idle: "Idle"
        case .probing: "Checking audio access"
        case .waitingForAudio: "Waiting for audio"
        case .running: "Active"
        case .permissionNeeded: "Audio access required"
        case .unsupportedDevice(let message): message
        case .error(let message): message
        }
    }
}
