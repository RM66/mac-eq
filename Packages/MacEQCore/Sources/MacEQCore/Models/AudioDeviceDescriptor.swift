import Foundation

public struct AudioDeviceDescriptor: Equatable, Sendable {
    public let identifier: AudioDeviceIdentifier
    public let name: String
    public let transportType: UInt32?
    public let sampleRate: Double
    public let outputChannelCount: Int

    public init(
        identifier: AudioDeviceIdentifier,
        name: String,
        transportType: UInt32? = nil,
        sampleRate: Double,
        outputChannelCount: Int
    ) {
        self.identifier = identifier
        self.name = name
        self.transportType = transportType
        self.sampleRate = sampleRate
        self.outputChannelCount = outputChannelCount
    }
}
