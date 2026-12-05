import XCTest
@testable import MacEQCore

final class SoftLimiterTests: XCTestCase {
    private func processStereo(
        left: [Float],
        right: [Float],
        processor: EQDSPProcessor
    ) -> (left: [Float], right: [Float]) {
        var input = [Float]()
        input.reserveCapacity(left.count * 2)
        for index in left.indices {
            input.append(left[index])
            input.append(right[index])
        }

        var output = Array(repeating: Float(0), count: input.count)
        input.withUnsafeBufferPointer { inputBuffer in
            output.withUnsafeMutableBufferPointer { outputBuffer in
                processor.processFrames(
                    frameCount: left.count,
                    channelCount: 2,
                    readSample: { frame, channel in
                        inputBuffer[frame * 2 + channel]
                    },
                    writeSample: { frame, channel, sample in
                        outputBuffer[frame * 2 + channel] = sample
                    }
                )
            }
        }

        var outputLeft = [Float]()
        var outputRight = [Float]()
        outputLeft.reserveCapacity(left.count)
        outputRight.reserveCapacity(left.count)
        for frame in 0..<left.count {
            outputLeft.append(output[frame * 2])
            outputRight.append(output[frame * 2 + 1])
        }
        return (outputLeft, outputRight)
    }

    func testSignalBelowThresholdIsTransparent() {
        var limiter = SoftLimiter(sampleRate: 48_000)
        for _ in 0..<1_000 {
            XCTAssertEqual(limiter.processFramePeak(0.7), 1.0, accuracy: 1e-12)
        }
        XCTAssertEqual(limiter.softClip(0.7), 0.7, accuracy: 1e-12)
        XCTAssertEqual(limiter.softClip(-0.7), -0.7, accuracy: 1e-12)
    }

    func testLimiterPreventsHardClippingWithLargeBoost() {
        let gains = Array(repeating: EQGain(decibels: 12.0), count: 10)
        let snapshot = EQParameterSnapshot(bandMode: .ten, isEnabled: true, gains: gains, generation: 0)
        let parameterBuffer = TripleBuffer(initialValue: snapshot)
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: 48_000)

        let frameCount = 8_192
        let left = (0..<frameCount).map {
            Float(0.35 * sin(2.0 * Double.pi * 1_000.0 * Double($0) / 48_000.0))
        }
        let right = (0..<frameCount).map {
            Float(0.175 * sin(2.0 * Double.pi * 1_000.0 * Double($0) / 48_000.0))
        }

        let output = processStereo(left: left, right: right, processor: processor)
        let steadyLeft = Array(output.left[1_024..<frameCount])
        let steadyRight = Array(output.right[1_024..<frameCount])
        let maxPeak = max(
            steadyLeft.map(abs).max() ?? 0,
            steadyRight.map(abs).max() ?? 0
        )

        XCTAssertLessThanOrEqual(maxPeak, 0.995)
        XCTAssertTrue((steadyLeft + steadyRight).allSatisfy(\.isFinite))

        let leftRMS = sqrt(steadyLeft.reduce(0.0) { $0 + $1 * $1 } / Float(steadyLeft.count))
        let rightRMS = sqrt(steadyRight.reduce(0.0) { $0 + $1 * $1 } / Float(steadyRight.count))
        XCTAssertEqual(rightRMS / leftRMS, 0.5, accuracy: 0.02)
    }


    func testOutputTrimIsAppliedToProcessedSignal() {
        let snapshot = EQParameterSnapshot(
            bandMode: .ten,
            isEnabled: true,
            gains: Array(repeating: .zero, count: 10),
            generation: 0,
            outputTrimDB: -6.0
        )
        let parameterBuffer = TripleBuffer(initialValue: snapshot)
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: 48_000)

        let frameCount = 8_192
        let wave = (0..<frameCount).map {
            Float(0.2 * sin(2.0 * Double.pi * 1_000.0 * Double($0) / 48_000.0))
        }

        let output = processStereo(left: wave, right: wave, processor: processor)
        let steady = Array(output.left[1_024..<frameCount])
        let outputRMS = sqrt(steady.reduce(0.0) { $0 + $1 * $1 } / Float(steady.count))
        let inputRMS = sqrt(wave[1_024..<frameCount].reduce(0.0) { $0 + $1 * $1 } / Float(wave[1_024..<frameCount].count))

        XCTAssertEqual(outputRMS / inputRMS, pow(10.0, -6.0 / 20.0), accuracy: 0.005)
    }

    func testAutomaticGainKeepsMaximumBoostBelowLimiterThreshold() {
        let sampleRate = 48_000.0
        let gains = Array(repeating: EQGain(decibels: 12.0), count: 10)
        let outputTrimDB = AutomaticGainCompensation.outputTrimDB(
            mode: .ten,
            gains: gains,
            sampleRate: sampleRate
        )
        let snapshot = EQParameterSnapshot(
            bandMode: .ten,
            isEnabled: true,
            gains: gains,
            generation: 0,
            outputTrimDB: outputTrimDB
        )
        let parameterBuffer = TripleBuffer(initialValue: snapshot)
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: sampleRate)

        let frameCount = 24_000
        let wave = (0..<frameCount).map {
            Float(0.9 * sin(2.0 * Double.pi * 1_000.0 * Double($0) / sampleRate))
        }

        let output = processStereo(left: wave, right: wave, processor: processor)
        let steadyLeft = Array(output.left[8_192..<frameCount])
        let maxPeak = steadyLeft.map(abs).max() ?? 0

        XCTAssertGreaterThan(maxPeak, 0.80)
        XCTAssertLessThan(maxPeak, 0.88)
    }


    func testAutomaticGainAvoidsSoftClipOnFullScaleNoise() {
        let sampleRate = 48_000.0
        let gains = Array(repeating: EQGain(decibels: 12.0), count: 10)
        let snapshot = EQParameterSnapshot(
            bandMode: .ten,
            isEnabled: true,
            gains: gains,
            generation: 0,
            outputTrimDB: AutomaticGainCompensation.outputTrimDB(
                mode: .ten,
                gains: gains,
                sampleRate: sampleRate
            )
        )
        let parameterBuffer = TripleBuffer(initialValue: snapshot)
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: sampleRate)

        let frameCount = 24_000
        var randomState: UInt32 = 1
        var noise = (0..<frameCount).map { _ -> Float in
            randomState = randomState &* 1_664_525 &+ 1_013_904_223
            return (Float(randomState) / Float(UInt32.max) - 0.5) * 2.0
        }
        let inputPeak = noise.map(abs).max() ?? 1
        noise = noise.map { $0 / inputPeak * 0.95 }

        let output = processStereo(left: noise, right: noise, processor: processor)
        let steady = Array(output.left[8_192..<frameCount])
        let maxPeak = steady.map(abs).max() ?? 0
        let clippedSampleCount = steady.filter { abs($0) >= 0.99 }.count

        XCTAssertLessThan(maxPeak, 0.95)
        XCTAssertEqual(clippedSampleCount, 0)
    }

    func testSoftClipNeverExceedsSafetyLimit() {
        let limiter = SoftLimiter(sampleRate: 48_000)
        for magnitude in stride(from: 0.0, through: 20.0, by: 0.05) {
            XCTAssertLessThanOrEqual(abs(limiter.softClip(magnitude)), 0.995)
            XCTAssertLessThanOrEqual(abs(limiter.softClip(-magnitude)), 0.995)
        }
    }
}
