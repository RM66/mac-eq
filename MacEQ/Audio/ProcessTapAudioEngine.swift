import Foundation
import CoreAudio
import AudioToolbox
import OSLog
import Synchronization
import MacEQCore

private enum ProcessTapEngineError: Error, CustomStringConvertible, LocalizedError {
    case osStatus(OSStatus, String)
    case invalidDevice

    var description: String {
        switch self {
        case .osStatus(let status, let operation):
            "\(operation) failed with OSStatus \(status)"
        case .invalidDevice:
            "The selected output device is not available"
        }
    }

    var errorDescription: String? {
        description
    }
}

private enum ProcessTapPhase {
    case none
    case probe
    case active
}

private enum FloatBufferAccess {
    static func mutableBuffers(_ list: UnsafeMutablePointer<AudioBufferList>) -> UnsafeMutableAudioBufferListPointer {
        UnsafeMutableAudioBufferListPointer(list)
    }

    static func constBuffers(_ list: UnsafePointer<AudioBufferList>) -> UnsafeMutableAudioBufferListPointer {
        UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
    }

    static func channelCount(_ list: UnsafePointer<AudioBufferList>) -> Int {
        let buffers = constBuffers(list)
        guard buffers.count > 0 else { return 0 }
        if buffers.count == 1 {
            return Int(buffers[0].mNumberChannels)
        }
        return buffers.count
    }

    static func frameCount(_ list: UnsafePointer<AudioBufferList>) -> Int {
        let buffers = constBuffers(list)
        guard buffers.count > 0 else { return 0 }
        var result = Int.max
        for buffer in buffers {
            let channels = max(1, Int(buffer.mNumberChannels))
            let frames = Int(buffer.mDataByteSize) / (channels * MemoryLayout<Float>.size)
            result = min(result, frames)
        }
        return result == Int.max ? 0 : result
    }

    static func frameCount(_ list: UnsafeMutablePointer<AudioBufferList>) -> Int {
        frameCount(UnsafePointer(list))
    }

    static func zero(_ list: UnsafeMutablePointer<AudioBufferList>) {
        for buffer in mutableBuffers(list) {
            if let data = buffer.mData {
                memset(data, 0, Int(buffer.mDataByteSize))
            }
        }
    }

    static func readSample(_ list: UnsafePointer<AudioBufferList>, frame: Int, channel: Int) -> Float {
        let buffers = constBuffers(list)
        guard buffers.count > 0, frame >= 0, channel >= 0 else { return 0 }

        let buffer: AudioBuffer
        let channelInBuffer: Int
        if buffers.count == 1 {
            buffer = buffers[0]
            guard channel < Int(buffer.mNumberChannels) else { return 0 }
            channelInBuffer = channel
        } else {
            guard channel < buffers.count else { return 0 }
            buffer = buffers[channel]
            channelInBuffer = 0
        }

        guard let data = buffer.mData else { return 0 }
        let channels = max(1, Int(buffer.mNumberChannels))
        let samples = data.assumingMemoryBound(to: Float.self)
        return samples[frame * channels + channelInBuffer]
    }

    static func writeSample(_ list: UnsafeMutablePointer<AudioBufferList>, frame: Int, channel: Int, sample: Float) {
        let buffers = mutableBuffers(list)
        guard buffers.count > 0, frame >= 0, channel >= 0 else { return }

        let buffer: AudioBuffer
        let channelInBuffer: Int
        if buffers.count == 1 {
            buffer = buffers[0]
            guard channel < Int(buffer.mNumberChannels) else { return }
            channelInBuffer = channel
        } else {
            guard channel < buffers.count else { return }
            buffer = buffers[channel]
            channelInBuffer = 0
        }

        guard let data = buffer.mData else { return }
        let channels = max(1, Int(buffer.mNumberChannels))
        let samples = data.assumingMemoryBound(to: Float.self)
        samples[frame * channels + channelInBuffer] = sample
    }
}

final class ProcessTapAudioEngine: @unchecked Sendable {
    private let controlQueue = DispatchQueue(label: "com.github.RM66.MacEQ.audio-engine-control", qos: .userInitiated)
    private let ioQueue = DispatchQueue(label: "com.github.RM66.MacEQ.audio-io", qos: .userInteractive)
    private let logger = Logger(subsystem: "com.github.RM66.MacEQ", category: "ProcessTapAudioEngine")
    private let parameterBuffer: TripleBuffer<EQParameterSnapshot>

    private var tapID = AudioObjectID.unknown
    private var aggregateDeviceID = AudioObjectID.unknown
    private var ioProcID: AudioDeviceIOProcID?
    private var activeTapDescription: CATapDescription?
    private var phase: ProcessTapPhase = .none
    private var currentDevice: AudioDeviceDescriptor?
    private var generation: UInt64 = 0
    private var permissionConfirmed = false
    private var activeWatchdogLastCallbacks: UInt64 = 0
    private var activeWatchdogLastNonSilent: UInt64 = 0

    private let callbackFrameCount = Atomic<UInt64>(0)
    private let nonSilentFrameCount = Atomic<UInt64>(0)

    private(set) var state: AudioEngineState = .idle
    var stateHandler: ((AudioEngineState) -> Void)?

    init(parameterBuffer: TripleBuffer<EQParameterSnapshot>) {
        self.parameterBuffer = parameterBuffer
    }

    private static func sampleRatesMatch(_ lhs: Double, _ rhs: Double) -> Bool {
        let scale = max(1, abs(lhs), abs(rhs))
        return abs(lhs - rhs) / scale < 0.002
    }

    func start(for device: AudioDeviceDescriptor) {
        controlQueue.async {
            if self.phase != .none,
               let currentDevice = self.currentDevice,
               currentDevice.identifier == device.identifier,
               Self.sampleRatesMatch(currentDevice.sampleRate, device.sampleRate),
               currentDevice.outputChannelCount == device.outputChannelCount,
               currentDevice.transportType == device.transportType {
                self.currentDevice = device
                return
            }

            self.generation &+= 1
            let generation = self.generation
            self.currentDevice = device
            self.teardownPipelineLocked()

            do {
                if self.permissionConfirmed {
                    try self.startActivePipeline(device: device, generation: generation)
                } else {
                    try self.startProbePipeline(device: device, generation: generation)
                }
            } catch {
                self.teardownPipelineLocked()
                self.publishState(.error(error.localizedDescription))
            }
        }
    }

    func retry() {
        controlQueue.async {
            guard let device = self.currentDevice else { return }
            self.permissionConfirmed = false
            self.generation &+= 1
            let generation = self.generation
            self.teardownPipelineLocked()
            do {
                try self.startProbePipeline(device: device, generation: generation)
            } catch {
                self.teardownPipelineLocked()
                self.publishState(.error(error.localizedDescription))
            }
        }
    }

    func stop() {
        controlQueue.async {
            self.generation &+= 1
            self.teardownPipelineLocked()
            self.publishState(.idle)
        }
    }

    func stopAndWait() {
        controlQueue.sync {
            self.generation &+= 1
            self.teardownPipelineLocked()
            self.publishState(.idle)
        }
    }

    private func publishState(_ newState: AudioEngineState) {
        state = newState
        logger.info("Audio engine state changed: \(newState.userFacingDescription, privacy: .public)")
        let handler = stateHandler
        DispatchQueue.main.async {
            handler?(newState)
        }
    }

    private func resetCounters() {
        callbackFrameCount.store(0, ordering: .relaxed)
        nonSilentFrameCount.store(0, ordering: .relaxed)
    }

    private func startProbePipeline(device: AudioDeviceDescriptor, generation: UInt64) throws {
        resetCounters()
        try createPipeline(device: device, muteBehavior: .unmuted, useDSP: false)
        phase = .probe
        publishState(.probing)

        controlQueue.asyncAfter(deadline: .now() + .seconds(8)) { [weak self] in
            guard let self, self.generation == generation, self.phase == .probe else { return }
            let callbacks = self.callbackFrameCount.load(ordering: .relaxed)
            let nonSilent = self.nonSilentFrameCount.load(ordering: .relaxed)
            let activeOutput = self.hasActiveOutputProcesses()
            self.logger.info("Probe watchdog: callbacks=\(callbacks), nonSilent=\(nonSilent), activeOutput=\(activeOutput)")
            let outputActivityLikely = activeOutput || callbacks > 10
            if callbacks > 0, nonSilent == 0, outputActivityLikely {
                self.teardownPipelineLocked()
                self.publishState(.permissionNeeded)
            } else if callbacks == 0, activeOutput {
                self.teardownPipelineLocked()
                self.publishState(.permissionNeeded)
            } else {
                self.publishState(.waitingForAudio)
                self.scheduleProbeWatchdog(generation: generation)
            }
        }
    }

    private func scheduleProbeWatchdog(generation: UInt64) {
        controlQueue.asyncAfter(deadline: .now() + .seconds(4)) { [weak self] in
            guard let self, self.generation == generation, self.phase == .probe else { return }
            let callbacks = self.callbackFrameCount.load(ordering: .relaxed)
            let nonSilent = self.nonSilentFrameCount.load(ordering: .relaxed)
            let outputActivityLikely = self.hasActiveOutputProcesses() || callbacks > 10
            if outputActivityLikely, callbacks == 0 || (callbacks > 0 && nonSilent == 0) {
                self.teardownPipelineLocked()
                self.publishState(.permissionNeeded)
            } else {
                self.publishState(.waitingForAudio)
                self.scheduleProbeWatchdog(generation: generation)
            }
        }
    }

    private func startActivePipeline(device: AudioDeviceDescriptor, generation: UInt64) throws {
        resetCounters()
        try createPipeline(device: device, muteBehavior: .mutedWhenTapped, useDSP: true)
        phase = .active
        publishState(.waitingForAudio)

        activeWatchdogLastCallbacks = 0
        activeWatchdogLastNonSilent = 0
        scheduleActiveSilenceWatchdog(generation: generation, initialDelayMilliseconds: 2_200)
    }

    private func scheduleActiveSilenceWatchdog(generation: UInt64, initialDelayMilliseconds: Int = 2_000) {
        controlQueue.asyncAfter(deadline: .now() + .milliseconds(initialDelayMilliseconds)) { [weak self] in
            guard let self, self.generation == generation, self.phase == .active else { return }
            let callbacks = self.callbackFrameCount.load(ordering: .relaxed)
            let nonSilent = self.nonSilentFrameCount.load(ordering: .relaxed)
            let callbackDelta = callbacks &- self.activeWatchdogLastCallbacks
            let nonSilentDelta = nonSilent &- self.activeWatchdogLastNonSilent
            self.activeWatchdogLastCallbacks = callbacks
            self.activeWatchdogLastNonSilent = nonSilent

            if callbackDelta == 0 {
                if self.state != .waitingForAudio {
                    self.publishState(.waitingForAudio)
                }
            } else if callbackDelta > 10, nonSilentDelta == 0 {
                self.teardownPipelineLocked()
                self.publishState(.permissionNeeded)
                return
            } else if self.state != .running {
                self.publishState(.running)
            }

            self.scheduleActiveSilenceWatchdog(generation: generation)
        }
    }

    private func probeDidReceiveAudio(device: AudioDeviceDescriptor, generation: UInt64) {
        controlQueue.async { [weak self] in
            guard let self, self.generation == generation, self.phase == .probe else { return }
            self.permissionConfirmed = true
            self.teardownPipelineLocked()
            do {
                try self.startActivePipeline(device: device, generation: generation)
            } catch {
                self.publishState(.error(error.localizedDescription))
            }
        }
    }

    private func activeDidReceiveAudio(generation: UInt64) {
        controlQueue.async { [weak self] in
            guard let self, self.generation == generation, self.phase == .active, self.state != .running else { return }
            self.publishState(.running)
        }
    }

    private func createPipeline(device: AudioDeviceDescriptor, muteBehavior: CATapMuteBehavior, useDSP: Bool) throws {
        guard !device.identifier.deviceUID.isEmpty else {
            throw ProcessTapEngineError.invalidDevice
        }

        let processObject = try? AudioObjectID.translatePIDToProcessObject(ProcessInfo.processInfo.processIdentifier)
        var excludedProcesses: [AudioObjectID] = []
        if let processObject, processObject.isValid {
            excludedProcesses.append(processObject)
        }

        let tapDescription = CATapDescription(
            excludingProcesses: excludedProcesses,
            deviceUID: device.identifier.deviceUID,
            stream: 0
        )
        tapDescription.name = "MacEQ Process Tap"
        tapDescription.uuid = UUID()
        tapDescription.isPrivate = true
        tapDescription.isExclusive = true
        tapDescription.muteBehavior = muteBehavior
        if let bundleID = Bundle.main.bundleIdentifier {
            tapDescription.bundleIDs = [bundleID]
        }
        activeTapDescription = tapDescription

        var createdTapID = AudioObjectID.unknown
        var status = AudioHardwareCreateProcessTap(tapDescription, &createdTapID)
        guard status == noErr, createdTapID.isValid else {
            throw ProcessTapEngineError.osStatus(status, "AudioHardwareCreateProcessTap")
        }
        tapID = createdTapID

        let driftCompensation: NSNumber
        if device.transportType == kAudioDeviceTransportTypeBluetooth
            || device.transportType == kAudioDeviceTransportTypeBluetoothLE
            || device.transportType == kAudioDeviceTransportTypeVirtual {
            driftCompensation = 0
        } else {
            driftCompensation = 1
        }

        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MacEQ Private Aggregate",
            kAudioAggregateDeviceUIDKey: "com.github.RM66.MacEQ.aggregate.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceIsStackedKey: 0,
            kAudioAggregateDeviceTapAutoStartKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: device.identifier.deviceUID,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: device.identifier.deviceUID]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: driftCompensation
                ]
            ]
        ]

        var createdAggregateID = AudioObjectID.unknown
        status = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &createdAggregateID)
        guard status == noErr, createdAggregateID.isValid else {
            throw ProcessTapEngineError.osStatus(status, "AudioHardwareCreateAggregateDevice")
        }
        aggregateDeviceID = createdAggregateID

        let tapFormat = try? createdTapID.readTapFormat()
        let processingSampleRate: Double
        if let tapFormat, tapFormat.mSampleRate.isFinite, tapFormat.mSampleRate > 0 {
            processingSampleRate = tapFormat.mSampleRate
        } else {
            processingSampleRate = device.sampleRate
        }

        let processor = useDSP ? EQDSPProcessor(
            parameterBuffer: parameterBuffer,
            sampleRate: max(8_000, processingSampleRate)
        ) : nil

        let currentGeneration = generation
        let callbackDevice = device
        status = AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateDeviceID, ioQueue) { [weak self] _, inputData, _, outputData, _ in
            guard let self else {
                FloatBufferAccess.zero(outputData)
                return
            }
            let wasSilent = self.handleIO(
                inputData: inputData,
                outputData: outputData,
                processor: processor,
                generation: currentGeneration
            )
            if useDSP {
                if self.callbackFrameCount.load(ordering: .relaxed) == 1 {
                    self.activeDidReceiveAudio(generation: currentGeneration)
                }
            } else if self.nonSilentFrameCount.load(ordering: .relaxed) == 1 {
                self.probeDidReceiveAudio(device: callbackDevice, generation: currentGeneration)
            }
            _ = wasSilent
        }
        guard status == noErr, ioProcID != nil else {
            throw ProcessTapEngineError.osStatus(status, "AudioDeviceCreateIOProcIDWithBlock")
        }

        status = AudioDeviceStart(aggregateDeviceID, ioProcID)
        guard status == noErr else {
            throw ProcessTapEngineError.osStatus(status, "AudioDeviceStart")
        }

        scheduleTapDescriptionSelfExclusionUpdate(generation: currentGeneration)
    }

    private func scheduleTapDescriptionSelfExclusionUpdate(generation: UInt64) {
        controlQueue.asyncAfter(deadline: .now() + .milliseconds(250)) { [weak self] in
            guard let self,
                  self.generation == generation,
                  self.tapID.isValid,
                  let description = self.activeTapDescription,
                  description.processes.isEmpty,
                  let processObject = try? AudioObjectID.translatePIDToProcessObject(ProcessInfo.processInfo.processIdentifier),
                  processObject.isValid else {
                return
            }

            description.processes = [processObject]
            var boxedDescription: CATapDescription? = description
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioTapPropertyDescription,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = withUnsafeMutablePointer(to: &boxedDescription) { pointer in
                AudioObjectSetPropertyData(
                    self.tapID,
                    &address,
                    0,
                    nil,
                    UInt32(MemoryLayout<CATapDescription?>.size),
                    pointer
                )
            }
            if status != noErr {
                self.logger.warning("Failed to update process tap self-exclusion: \(status)")
            }
        }
    }

    private func handleIO(
        inputData: UnsafePointer<AudioBufferList>,
        outputData: UnsafeMutablePointer<AudioBufferList>,
        processor: EQDSPProcessor?,
        generation: UInt64
    ) -> Bool {
        callbackFrameCount.add(1, ordering: .relaxed)
        FloatBufferAccess.zero(outputData)

        let inputChannels = FloatBufferAccess.channelCount(inputData)
        let outputChannels = FloatBufferAccess.channelCount(outputData)
        let inputFrames = FloatBufferAccess.frameCount(inputData)
        let outputFrames = FloatBufferAccess.frameCount(outputData)
        let frameCount = min(inputFrames, outputFrames)
        guard inputChannels > 0, outputChannels > 0, frameCount > 0 else {
            return true
        }

        guard let processor else {
            var probeSawNonZero = false
            let channelsToInspect = min(inputChannels, 2)
            for frame in 0..<frameCount {
                for channel in 0..<channelsToInspect {
                    if FloatBufferAccess.readSample(inputData, frame: frame, channel: channel) != 0 {
                        probeSawNonZero = true
                        break
                    }
                }
                if probeSawNonZero {
                    break
                }
            }
            if probeSawNonZero {
                nonSilentFrameCount.add(1, ordering: .relaxed)
            }
            return !probeSawNonZero
        }

        let effectiveInputChannels: Int
        if inputChannels == 1, outputChannels > 1 {
            effectiveInputChannels = min(2, outputChannels)
        } else {
            effectiveInputChannels = inputChannels
        }
        let processChannels = min(EQDSPProcessor.maxChannels, outputChannels, effectiveInputChannels)
        var sawNonZero = false

        processor.processFrames(
            frameCount: frameCount,
            channelCount: processChannels,
            readSample: { frame, channel in
                let sourceChannel: Int
                if channel < inputChannels {
                    sourceChannel = channel
                } else if inputChannels == 1, channel < 2 {
                    sourceChannel = 0
                } else {
                    return 0
                }
                let sample = FloatBufferAccess.readSample(inputData, frame: frame, channel: sourceChannel)
                if sample != 0 {
                    sawNonZero = true
                }
                return sample
            },
            writeSample: { frame, channel, sample in
                FloatBufferAccess.writeSample(outputData, frame: frame, channel: channel, sample: sample)
            }
        )

        if sawNonZero {
            nonSilentFrameCount.add(1, ordering: .relaxed)
        }
        return !sawNonZero
    }

    private func hasActiveOutputProcesses() -> Bool {
        guard let processes = try? AudioObjectID.processObjectList() else {
            return false
        }
        let ownProcess = try? AudioObjectID.translatePIDToProcessObject(ProcessInfo.processInfo.processIdentifier)
        return processes.contains { objectID in
            objectID != ownProcess && objectID.readIsRunningOutput()
        }
    }

    private func teardownPipelineLocked() {
        if aggregateDeviceID.isValid {
            if let ioProcID {
                AudioDeviceStop(aggregateDeviceID, ioProcID)
                let status = AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID)
                if status != noErr {
                    logger.warning("AudioDeviceDestroyIOProcID failed: \(status)")
                }
                self.ioProcID = nil
            } else {
                AudioDeviceStop(aggregateDeviceID, nil)
            }

            let aggregateStatus = AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            if aggregateStatus != noErr {
                logger.warning("AudioHardwareDestroyAggregateDevice failed: \(aggregateStatus)")
            }
            aggregateDeviceID = .unknown
        }

        if tapID.isValid {
            let tapStatus = AudioHardwareDestroyProcessTap(tapID)
            if tapStatus != noErr {
                logger.warning("AudioHardwareDestroyProcessTap failed: \(tapStatus)")
            }
            tapID = .unknown
        }
        phase = .none
        activeTapDescription = nil
        resetCounters()
    }
}
