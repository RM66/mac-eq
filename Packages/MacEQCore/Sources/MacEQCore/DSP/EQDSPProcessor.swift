import Foundation

public typealias EQSampleReader = (_ frame: Int, _ channel: Int) -> Float
public typealias EQSampleWriter = (_ frame: Int, _ channel: Int, _ sample: Float) -> Void

public final class EQDSPProcessor: @unchecked Sendable {
    public static let maxChannels = BiquadFilterBank.maxChannels

    private let parameterBuffer: TripleBuffer<EQParameterSnapshot>
    private let sampleRate: Double
    private let maxFrames: Int
    private let gainSmoothingAlpha: Double
    private let outputGainSmoothingAlpha: Double
    private let smoothingBlockFrames = 32
    private let transitionTotalFrames: Int
    private let wetMixStep: Double

    private var currentSnapshot: EQParameterSnapshot
    private var currentMode: BandMode
    private var targetGainsDB: [Double]
    private var smoothedGainsDB: [Double]

    private var bankA = BiquadFilterBank()
    private var bankB = BiquadFilterBank()
    private var primaryUsesA = true

    private var transitionActive = false
    private var transitionProgressFrames = 0
    private var transitionMix = 0.0

    private var coefficientFrameCounter = 0
    private var wetMix: Double
    private var targetWetMix: Double
    private var currentOutputGainLinear: Double
    private var targetOutputGainLinear: Double
    private var limiter: SoftLimiter

    private var scratchWet: [Double]
    private var scratchDry: [Double]

    public init(
        parameterBuffer: TripleBuffer<EQParameterSnapshot>,
        sampleRate: Double,
        maxFrames: Int = 4096
    ) {
        self.parameterBuffer = parameterBuffer
        self.sampleRate = sampleRate
        self.maxFrames = max(1, maxFrames)
        transitionTotalFrames = max(1, Int((0.015 * sampleRate).rounded()))
        wetMixStep = 1.0 / Double(max(1, Int((0.015 * sampleRate).rounded())))
        gainSmoothingAlpha = 1.0 - exp(-(32.0 / sampleRate) / 0.012)
        outputGainSmoothingAlpha = 1.0 - exp(-1.0 / (0.025 * sampleRate))

        let initialSnapshot = parameterBuffer.read()
        currentSnapshot = initialSnapshot
        currentMode = initialSnapshot.bandMode
        targetGainsDB = Array(repeating: 0, count: 10)
        smoothedGainsDB = Array(repeating: 0, count: 10)
        for index in 0..<10 {
            targetGainsDB[index] = initialSnapshot.gain(at: index)
            smoothedGainsDB[index] = initialSnapshot.gain(at: index)
        }

        wetMix = 0.0
        targetWetMix = initialSnapshot.isEnabled ? 1.0 : 0.0
        currentOutputGainLinear = Self.linearOutputGain(for: initialSnapshot.outputTrimDB)
        targetOutputGainLinear = currentOutputGainLinear
        limiter = SoftLimiter(sampleRate: sampleRate)
        scratchWet = Array(repeating: 0, count: self.maxFrames * Self.maxChannels)
        scratchDry = Array(repeating: 0, count: self.maxFrames * Self.maxChannels)

        bankA.configure(
            mode: initialSnapshot.bandMode,
            gainsDB: targetGainsDB,
            sampleRate: sampleRate
        )
        bankB.configure(
            mode: initialSnapshot.bandMode,
            gainsDB: targetGainsDB,
            sampleRate: sampleRate
        )
    }

    public func processFrames(
        frameCount: Int,
        channelCount: Int,
        readSample: EQSampleReader,
        writeSample: EQSampleWriter
    ) {
        let channels = min(Self.maxChannels, max(1, channelCount))
        var frameOffset = 0

        while frameOffset < frameCount {
            pollParameters()
            let chunkFrameCount = min(maxFrames, frameCount - frameOffset)
            processChunk(
                frameCount: chunkFrameCount,
                frameOffset: frameOffset,
                channelCount: channels,
                readSample: readSample,
                writeSample: writeSample
            )
            bankA.flushDenormals(activeChannelCount: channels)
            bankB.flushDenormals(activeChannelCount: channels)
            frameOffset += chunkFrameCount
        }
    }

    private func processChunk(
        frameCount: Int,
        frameOffset: Int,
        channelCount: Int,
        readSample: EQSampleReader,
        writeSample: EQSampleWriter
    ) {
        for localFrame in 0..<frameCount {
            advanceControlForNextFrame()

            let frame = frameOffset + localFrame
            var peak = 0.0

            for channel in 0..<channelCount {
                let dry = Double(readSample(frame, channel))
                var wet = processPrimarySample(dry, channel: channel)

                if transitionActive {
                    let transition = processTransitionSample(dry, channel: channel)
                    wet = wet * (1.0 - transitionMix) + transition * transitionMix
                }
                wet *= currentOutputGainLinear

                let scratchIndex = localFrame * Self.maxChannels + channel
                scratchWet[scratchIndex] = wet
                scratchDry[scratchIndex] = dry
                peak = max(peak, abs(wet))
            }

            let limiterGain = limiter.processFramePeak(peak)

            for channel in 0..<channelCount {
                let scratchIndex = localFrame * Self.maxChannels + channel
                var wet = scratchWet[scratchIndex] * limiterGain
                wet = limiter.softClip(wet)
                let output = scratchDry[scratchIndex] * (1.0 - wetMix) + wet * wetMix
                writeSample(frame, channel, Float(output))
            }
        }
    }

    private func pollParameters() {
        let snapshot = parameterBuffer.read()
        guard snapshot.generation != currentSnapshot.generation else {
            return
        }
        currentSnapshot = snapshot
        applySnapshot(snapshot)
    }

    private func applySnapshot(_ snapshot: EQParameterSnapshot) {
        targetWetMix = snapshot.isEnabled ? 1.0 : 0.0
        targetOutputGainLinear = Self.linearOutputGain(for: snapshot.outputTrimDB)

        for index in 0..<10 {
            targetGainsDB[index] = snapshot.gain(at: index)
        }

        if snapshot.bandMode != currentMode {
            currentMode = snapshot.bandMode
            for index in 0..<10 {
                smoothedGainsDB[index] = targetGainsDB[index]
            }
            startModeTransition(mode: snapshot.bandMode)
        } else if transitionActive {
            updateTransitionBandsToTargets()
        }
    }

    private func startModeTransition(mode: BandMode) {
        if primaryUsesA {
            bankB.configure(
                mode: mode,
                gainsDB: targetGainsDB,
                sampleRate: sampleRate
            )
        } else {
            bankA.configure(
                mode: mode,
                gainsDB: targetGainsDB,
                sampleRate: sampleRate
            )
        }
        transitionActive = true
        transitionProgressFrames = 0
        transitionMix = 0
    }

    private func updateTransitionBandsToTargets() {
        for band in 0..<currentMode.bandCount {
            if primaryUsesA {
                bankB.updateBand(band, gainDB: targetGainsDB[band])
            } else {
                bankA.updateBand(band, gainDB: targetGainsDB[band])
            }
        }
    }

    private func advanceControlForNextFrame() {
        coefficientFrameCounter += 1
        if coefficientFrameCounter >= smoothingBlockFrames {
            coefficientFrameCounter = 0
            updateSmoothedCoefficients()
        }

        if wetMix < targetWetMix {
            wetMix = min(targetWetMix, wetMix + wetMixStep)
        } else if wetMix > targetWetMix {
            wetMix = max(targetWetMix, wetMix - wetMixStep)
        }

        let outputGainDifference = targetOutputGainLinear - currentOutputGainLinear
        if abs(outputGainDifference) < 0.000001 {
            currentOutputGainLinear = targetOutputGainLinear
        } else {
            currentOutputGainLinear += outputGainDifference * outputGainSmoothingAlpha
        }

        if transitionActive {
            transitionProgressFrames += 1
            if transitionProgressFrames >= transitionTotalFrames {
                primaryUsesA.toggle()
                transitionActive = false
                transitionProgressFrames = 0
                transitionMix = 1.0
            } else {
                transitionMix = Double(transitionProgressFrames) / Double(transitionTotalFrames)
            }
        }
    }

    private func updateSmoothedCoefficients() {
        guard !transitionActive else {
            return
        }

        for band in 0..<currentMode.bandCount {
            let target = targetGainsDB[band]
            let current = smoothedGainsDB[band]
            let difference = target - current
            guard abs(difference) > 0.00001 else {
                if current != target {
                    smoothedGainsDB[band] = target
                    updateActiveBand(band, gainDB: target)
                }
                continue
            }

            let updated = current + difference * gainSmoothingAlpha
            if updated != current {
                smoothedGainsDB[band] = updated
                updateActiveBand(band, gainDB: updated)
            }
        }
    }

    private func updateActiveBand(_ band: Int, gainDB: Double) {
        if primaryUsesA {
            bankA.updateBand(band, gainDB: gainDB)
        } else {
            bankB.updateBand(band, gainDB: gainDB)
        }
    }

    private static func linearOutputGain(for trimDB: Double) -> Double {
        guard trimDB.isFinite else {
            return 1.0
        }
        return pow(10.0, max(-24.0, min(0.0, trimDB)) / 20.0)
    }

    private func processPrimarySample(_ input: Double, channel: Int) -> Double {
        if primaryUsesA {
            bankA.processSample(input, channel: channel)
        } else {
            bankB.processSample(input, channel: channel)
        }
    }

    private func processTransitionSample(_ input: Double, channel: Int) -> Double {
        if primaryUsesA {
            bankB.processSample(input, channel: channel)
        } else {
            bankA.processSample(input, channel: channel)
        }
    }
}
