import Foundation
import MacEQCore

@MainActor
@Observable
final class EQAppController {
    private let profileStore: ProfileStore
    private let parameterBuffer = TripleBuffer(initialValue: EQParameterSnapshot.flat())
    private let engine: ProcessTapAudioEngine
    private var deviceMonitor: AudioDeviceMonitor?
    private var profilesDocument: EQProfilesDocument
    private var generation: UInt64 = 0
    private var saveTask: Task<Void, Never>?
    private var idleTeardownTask: Task<Void, Never>?

    let launchAtLoginService = LaunchAtLoginService()

    private(set) var activeDevice: AudioDeviceDescriptor?
    private(set) var activeProfile: DeviceEQProfile
    private(set) var engineState: AudioEngineState = .idle
    private(set) var curvePoints: [FrequencyResponsePoint] = []
    private(set) var launchAtLoginStatusDescription = ""

    init(profileStore: ProfileStore = .default()) {
        self.profileStore = profileStore
        profilesDocument = profileStore.load()
        activeProfile = DeviceEQProfile(deviceKey: "unknown", lastKnownName: "No Output Device")
        engine = ProcessTapAudioEngine(parameterBuffer: parameterBuffer)
        engine.stateHandler = { [weak self] state in
            Task { @MainActor in
                self?.engineState = state
            }
        }
        updateCurve()
        refreshLaunchAtLoginStatus()
    }

    func start() {
        launchAtLoginService.configureInitialRegistrationIfNeeded()
        refreshLaunchAtLoginStatus()

        guard deviceMonitor == nil else { return }
        deviceMonitor = AudioDeviceMonitor { [weak self] descriptor in
            Task { @MainActor in
                self?.handleDeviceChange(descriptor)
            }
        }
        deviceMonitor?.start()
    }

    func applicationWillTerminate() {
        flushSaveSynchronously()
        idleTeardownTask?.cancel()
        deviceMonitor?.stop()
        engine.stopAndWait()
    }

    func prepareForSleep() {
        idleTeardownTask?.cancel()
        engine.stopAndWait()
    }

    func handleWake() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            deviceMonitor?.refreshNow()
            evaluateProcessingRequirement()
        }
    }

    func retryAudioEngine() {
        engine.retry()
    }

    func beginUserInteraction() {
        guard let activeDevice, activeProfile.isEnabled else { return }
        if engineState == .idle {
            engine.start(for: activeDevice)
            if !activeProfile.requiresProcessing {
                evaluateProcessingRequirement()
            }
        }
    }

    func setBandGain(index: Int, gain: EQGain) {
        guard activeProfile.gains.indices.contains(index), activeProfile.gains[index] != gain else { return }
        if activeProfile.bandMode == .five, activeProfile.exactTenBandSnapshot != nil {
            activeProfile.exactTenBandSnapshot = nil
        }
        activeProfile.gains[index] = gain
        profileDidChange(saveImmediately: false)
    }

    func setBandMode(_ mode: BandMode) {
        guard mode != activeProfile.bandMode else { return }

        if mode == .five {
            let currentTen = BandModeInterpolator.normalizedGains(activeProfile.gains, for: .ten)
            if activeProfile.exactTenBandSnapshot == nil {
                activeProfile.exactTenBandSnapshot = currentTen
            }
            activeProfile.gains = BandModeInterpolator.downsample10To5(currentTen)
            activeProfile.bandMode = .five
        } else {
            if let exactSnapshot = activeProfile.exactTenBandSnapshot {
                activeProfile.gains = exactSnapshot
                activeProfile.exactTenBandSnapshot = nil
            } else {
                let currentFive = BandModeInterpolator.normalizedGains(activeProfile.gains, for: .five)
                activeProfile.gains = BandModeInterpolator.interpolate5To10(currentFive)
            }
            activeProfile.bandMode = .ten
        }

        activeProfile.normalize()
        profileDidChange(saveImmediately: true)
    }

    func setEnabled(_ enabled: Bool) {
        guard activeProfile.isEnabled != enabled else { return }
        activeProfile.isEnabled = enabled
        profileDidChange(saveImmediately: true)
    }

    func resetCurrentDevice() {
        if activeProfile.bandMode == .five, activeProfile.exactTenBandSnapshot != nil {
            activeProfile.exactTenBandSnapshot = nil
        }
        activeProfile.gains = Array(repeating: .zero, count: activeProfile.bandMode.bandCount)
        profileDidChange(saveImmediately: true)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(enabled)
        } catch {
        }
        refreshLaunchAtLoginStatus()
    }

    func openLoginItemsSettings() {
        launchAtLoginService.openLoginItemsSettings()
    }

    func refreshLaunchAtLoginStatus() {
        switch launchAtLoginService.status {
        case .enabled:
            launchAtLoginStatusDescription = "Enabled"
        case .requiresApproval:
            launchAtLoginStatusDescription = "Requires approval"
        case .notRegistered:
            launchAtLoginStatusDescription = "Disabled"
        case .notFound:
            launchAtLoginStatusDescription = "Unavailable"
        @unknown default:
            launchAtLoginStatusDescription = "Unknown"
        }
    }

    private func handleDeviceChange(_ descriptor: AudioDeviceDescriptor?) {
        flushSaveSynchronously()
        let previousIdentifier = activeDevice?.identifier
        activeDevice = descriptor
        let deviceChanged = previousIdentifier != descriptor?.identifier

        guard let descriptor else {
            activeProfile = DeviceEQProfile(deviceKey: "unknown", lastKnownName: "No Output Device")
            engine.stop()
            publishSnapshot()
            updateCurve()
            return
        }

        let key = descriptor.identifier.storageKey
        if var stored = profilesDocument.profiles[key] {
            stored.lastKnownName = descriptor.name
            stored.normalize()
            activeProfile = stored
        } else {
            activeProfile = DeviceEQProfile(deviceKey: key, lastKnownName: descriptor.name)
        }
        profilesDocument.profiles[key] = activeProfile
        publishSnapshot()
        updateCurve()
        if deviceChanged, !activeProfile.requiresProcessing {
            idleTeardownTask?.cancel()
            engine.stop()
        } else {
            evaluateProcessingRequirement()
        }
        scheduleSave()
    }

    private func profileDidChange(saveImmediately: Bool) {
        activeProfile.updatedAt = Date()
        activeProfile.normalize()
        profilesDocument.profiles[activeProfile.deviceKey] = activeProfile
        publishSnapshot()
        updateCurve()
        evaluateProcessingRequirement()

        if saveImmediately {
            flushSaveSynchronously()
        } else {
            scheduleSave()
        }
    }

    private func publishSnapshot() {
        generation &+= 1
        parameterBuffer.write(
            EQParameterSnapshot(
                bandMode: activeProfile.bandMode,
                isEnabled: activeProfile.isEnabled,
                gains: activeProfile.gains,
                generation: generation,
                outputTrimDB: AutomaticGainCompensation.outputTrimDB(
                    mode: activeProfile.bandMode,
                    gains: activeProfile.gains,
                    sampleRate: activeDevice?.sampleRate ?? 48_000
                )
            )
        )
    }

    private func updateCurve() {
        curvePoints = FrequencyResponseEvaluator.evaluate(
            mode: activeProfile.bandMode,
            gains: activeProfile.gains,
            sampleRate: activeDevice?.sampleRate ?? 48_000
        )
    }

    private func evaluateProcessingRequirement() {
        idleTeardownTask?.cancel()
        guard let activeDevice else {
            engine.stop()
            return
        }

        if activeProfile.requiresProcessing {
            engine.start(for: activeDevice)
            return
        }

        let teardownDelay: Duration = activeProfile.isEnabled ? .seconds(3) : .milliseconds(150)
        idleTeardownTask = Task { @MainActor in
            try? await Task.sleep(for: teardownDelay)
            guard !Task.isCancelled else { return }
            if !activeProfile.requiresProcessing {
                engine.stop()
            }
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let document = profilesDocument
        let store = profileStore
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            try? store.save(document)
        }
    }

    private func flushSaveSynchronously() {
        saveTask?.cancel()
        saveTask = nil
        try? profileStore.save(profilesDocument)
    }
}
