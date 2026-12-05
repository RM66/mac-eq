import Foundation
import CoreAudio
import AudioToolbox
import MacEQCore

public enum CoreAudioHelperError: Error, CustomStringConvertible {
    case osStatus(OSStatus, String)
    case invalidObject(String)

    public var description: String {
        switch self {
        case .osStatus(let status, let operation):
            "\(operation) failed with OSStatus \(status)"
        case .invalidObject(let description):
            description
        }
    }
}

extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let unknown = AudioObjectID(kAudioObjectUnknown)
    var isValid: Bool { self != .unknown }
}

struct AudioPropertyListenerToken {
    let objectID: AudioObjectID
    let address: AudioObjectPropertyAddress
    let queue: DispatchQueue
    let block: AudioObjectPropertyListenerBlock
}

extension AudioObjectID {
    func read<T>(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain,
        defaultValue: T
    ) throws -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyDataSize(\(selector))")
        }
        var value = defaultValue
        status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, pointer)
        }
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyData(\(selector))")
        }
        return value
    }

    func readWithPIDQualifier<T>(
        _ selector: AudioObjectPropertySelector,
        pid: pid_t,
        defaultValue: T
    ) throws -> T {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var qualifier = pid
        var dataSize: UInt32 = 0
        var status = withUnsafeMutablePointer(to: &qualifier) { pointer in
            AudioObjectGetPropertyDataSize(self, &address, UInt32(MemoryLayout<pid_t>.size), pointer, &dataSize)
        }
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyDataSize(qualified \(selector))")
        }
        var value = defaultValue
        status = withUnsafeMutablePointer(to: &qualifier) { qualifierPointer in
            withUnsafeMutablePointer(to: &value) { valuePointer in
                AudioObjectGetPropertyData(
                    self,
                    &address,
                    UInt32(MemoryLayout<pid_t>.size),
                    qualifierPointer,
                    &dataSize,
                    valuePointer
                )
            }
        }
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyData(qualified \(selector))")
        }
        return value
    }

    func readString(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) throws -> String {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>>.size)
        var value: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, pointer)
        }
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyData(string \(selector))")
        }
        guard let retainedValue = value?.takeRetainedValue() else { return "" }
        return retainedValue as String
    }

    func readObjectIDArray(_ selector: AudioObjectPropertySelector) throws -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyDataSize(array \(selector))")
        }
        var value = [AudioObjectID](repeating: .unknown, count: Int(dataSize) / MemoryLayout<AudioObjectID>.size)
        status = AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, &value)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyData(array \(selector))")
        }
        return value
    }

    func addListener(
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain,
        queue: DispatchQueue,
        block: @escaping AudioObjectPropertyListenerBlock
    ) throws -> AudioPropertyListenerToken {
        let address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        var mutableAddress = address
        let status = AudioObjectAddPropertyListenerBlock(self, &mutableAddress, queue, block)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectAddPropertyListenerBlock(\(selector))")
        }
        return AudioPropertyListenerToken(objectID: self, address: address, queue: queue, block: block)
    }

    func removeListener(_ token: AudioPropertyListenerToken) {
        var address = token.address
        AudioObjectRemovePropertyListenerBlock(token.objectID, &address, token.queue, token.block)
    }

    static func readDefaultOutputDevice() throws -> AudioDeviceID {
        try AudioObjectID.system.read(
            kAudioHardwarePropertyDefaultOutputDevice,
            defaultValue: AudioDeviceID.unknown
        )
    }

    static func translatePIDToProcessObject(_ pid: pid_t) throws -> AudioObjectID {
        try AudioObjectID.system.readWithPIDQualifier(
            kAudioHardwarePropertyTranslatePIDToProcessObject,
            pid: pid,
            defaultValue: AudioObjectID.unknown
        )
    }

    static func processObjectList() throws -> [AudioObjectID] {
        try AudioObjectID.system.readObjectIDArray(kAudioHardwarePropertyProcessObjectList)
    }

    func readIsRunningOutput() -> Bool {
        let value: UInt32 = (try? read(kAudioProcessPropertyIsRunningOutput, defaultValue: 0)) ?? 0
        return value != 0
    }

    func readDeviceUID() throws -> String {
        try readString(kAudioDevicePropertyDeviceUID)
    }

    func readDeviceName() throws -> String {
        try readString(kAudioObjectPropertyName)
    }

    func readDataSource() throws -> UInt32 {
        try read(
            kAudioDevicePropertyDataSource,
            scope: kAudioDevicePropertyScopeOutput,
            defaultValue: UInt32(0)
        )
    }

    func readNominalSampleRate() throws -> Double {
        try read(kAudioDevicePropertyNominalSampleRate, defaultValue: 48_000.0)
    }

    func readActualSampleRate() throws -> Double {
        try read(kAudioDevicePropertyActualSampleRate, defaultValue: 0.0)
    }

    func readTransportType() throws -> UInt32 {
        try read(kAudioDevicePropertyTransportType, defaultValue: UInt32(0))
    }

    func readDeviceIsAlive() throws -> Bool {
        let value: UInt32 = try read(kAudioDevicePropertyDeviceIsAlive, defaultValue: 0)
        return value != 0
    }

    func readOutputChannelCount() throws -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(self, &address, 0, nil, &dataSize)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyDataSize(stream configuration)")
        }
        let rawBuffer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawBuffer.deallocate() }
        status = AudioObjectGetPropertyData(self, &address, 0, nil, &dataSize, rawBuffer)
        guard status == noErr else {
            throw CoreAudioHelperError.osStatus(status, "AudioObjectGetPropertyData(stream configuration)")
        }
        let listPointer = rawBuffer.bindMemory(to: AudioBufferList.self, capacity: 1)
        let buffers = UnsafeMutableAudioBufferListPointer(listPointer)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    func readTapFormat() throws -> AudioStreamBasicDescription {
        try read(kAudioTapPropertyFormat, defaultValue: AudioStreamBasicDescription())
    }

    func makeDescriptor() throws -> AudioDeviceDescriptor {
        let uid = try readDeviceUID()
        let dataSource = try? readDataSource()
        let identifier = AudioDeviceIdentifier(
            deviceUID: uid,
            dataSourceID: dataSource.flatMap { $0 == 0 ? nil : $0 }
        )
        let nominalSampleRate = (try? readNominalSampleRate()) ?? 48_000
        let actualSampleRate = (try? readActualSampleRate()) ?? 0
        return AudioDeviceDescriptor(
            identifier: identifier,
            name: (try? readDeviceName()) ?? "Unknown Output",
            transportType: try? readTransportType(),
            sampleRate: nominalSampleRate,
            outputChannelCount: Swift.max(1, (try? readOutputChannelCount()) ?? 2)
        )
    }
}
