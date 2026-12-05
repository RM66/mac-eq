import Foundation
import CoreAudio
import MacEQCore

final class AudioDeviceMonitor: @unchecked Sendable {
    private let monitorQueue = DispatchQueue(label: "com.github.RM66.MacEQ.device-monitor", qos: .userInitiated)
    private let callbackQueue = DispatchQueue.main
    private var systemListeners: [AudioPropertyListenerToken] = []
    private var deviceListeners: [AudioPropertyListenerToken] = []
    private var observedDeviceID = AudioObjectID.unknown
    private var refreshWorkItem: DispatchWorkItem?
    private var isStarted = false
    private var lastPublishedDescriptor: AudioDeviceDescriptor?
    private var handler: (AudioDeviceDescriptor?) -> Void

    init(handler: @escaping (AudioDeviceDescriptor?) -> Void) {
        self.handler = handler
    }

    func start() {
        monitorQueue.async {
            guard !self.isStarted else { return }
            self.isStarted = true
            self.installSystemListeners()
            self.scheduleRefresh()
        }
    }

    func stop() {
        monitorQueue.async {
            self.isStarted = false
            self.refreshWorkItem?.cancel()
            self.removeSystemListeners()
            self.removeDeviceListeners()
        }
    }

    func refreshNow() {
        monitorQueue.async {
            guard self.isStarted else { return }
            self.scheduleRefresh(delayMilliseconds: 0)
        }
    }

    private func installSystemListeners() {
        removeSystemListeners()
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            if let token = try? AudioObjectID.system.addListener(selector: selector, queue: monitorQueue, block: { [weak self] _, _ in
                self?.scheduleRefresh()
            }) {
                systemListeners.append(token)
            }
        }
    }

    private func removeSystemListeners() {
        for token in systemListeners {
            AudioObjectID.system.removeListener(token)
        }
        systemListeners.removeAll()
    }

    private func removeDeviceListeners() {
        for token in deviceListeners {
            token.objectID.removeListener(token)
        }
        deviceListeners.removeAll()
        observedDeviceID = .unknown
    }

    private func installDeviceListeners(deviceID: AudioDeviceID) {
        removeDeviceListeners()
        observedDeviceID = deviceID

        let selectors: [(AudioObjectPropertySelector, AudioObjectPropertyScope)] = [
            (kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput),
            (kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal),
            (kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput),
            (kAudioDevicePropertyStreamConfiguration, kAudioDevicePropertyScopeOutput),
            (kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal),
            (kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal)
        ]

        for (selector, scope) in selectors {
            if let token = try? deviceID.addListener(selector: selector, scope: scope, queue: monitorQueue, block: { [weak self] _, _ in
                self?.scheduleRefresh()
            }) {
                deviceListeners.append(token)
            }
        }
    }

    private func scheduleRefresh(delayMilliseconds: Int = 50) {
        refreshWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.refresh()
        }
        refreshWorkItem = workItem
        monitorQueue.asyncAfter(deadline: .now() + .milliseconds(delayMilliseconds), execute: workItem)
    }

    private func refresh() {
        guard isStarted else { return }

        var descriptor: AudioDeviceDescriptor?
        if let deviceID = try? AudioObjectID.readDefaultOutputDevice(), deviceID.isValid {
            if deviceID != observedDeviceID {
                installDeviceListeners(deviceID: deviceID)
            }
            if (try? deviceID.readDeviceIsAlive()) ?? false,
               let value = try? deviceID.makeDescriptor(),
               value.outputChannelCount > 0,
               !value.identifier.deviceUID.hasPrefix("com.github.RM66.MacEQ.aggregate.") {
                descriptor = value
            }
        }

        guard descriptor != lastPublishedDescriptor else { return }
        lastPublishedDescriptor = descriptor
        let result = descriptor
        callbackQueue.async {
            self.handler(result)
        }
    }
}
