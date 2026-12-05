import XCTest
@testable import MacEQCore

final class BiquadDSPTests: XCTestCase {
    private func processInterleaved(
        _ input: [Float],
        channelCount: Int,
        processor: EQDSPProcessor
    ) -> [Float] {
        var output = Array(repeating: Float(0), count: input.count)
        let frameCount = input.count / channelCount

        input.withUnsafeBufferPointer { inputBuffer in
            output.withUnsafeMutableBufferPointer { outputBuffer in
                processor.processFrames(
                    frameCount: frameCount,
                    channelCount: channelCount,
                    readSample: { frame, channel in
                        inputBuffer[frame * channelCount + channel]
                    },
                    writeSample: { frame, channel, sample in
                        outputBuffer[frame * channelCount + channel] = sample
                    }
                )
            }
        }
        return output
    }

    private func sineWave(
        frequency: Double,
        sampleRate: Double,
        frameCount: Int,
        amplitude: Double
    ) -> [Double] {
        (0..<frameCount).map { frame in
            amplitude * sin(2.0 * Double.pi * frequency * Double(frame) / sampleRate)
        }
    }

    private func steadyStateAmplitude(_ samples: ArraySlice<Double>) -> Double {
        let meanSquare = samples.reduce(0.0) { partial, sample in
            partial + sample * sample
        } / Double(samples.count)
        return sqrt(meanSquare) * sqrt(2.0)
    }

    func testFlatProcessorIsNumericallyTransparent() {
        let parameterBuffer = TripleBuffer(initialValue: EQParameterSnapshot.flat())
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: 48_000)
        let frameCount = 1024
        var input = [Float]()
        input.reserveCapacity(frameCount * 2)

        var state: UInt32 = 1
        for _ in 0..<(frameCount * 2) {
            state = state &* 1_664_525 &+ 1_013_904_223
            let normalized = Float(state) / Float(UInt32.max)
            input.append((normalized - 0.5) * 0.8)
        }

        let output = processInterleaved(input, channelCount: 2, processor: processor)
        var maxError = Float(0)
        for index in input.indices {
            maxError = max(maxError, abs(output[index] - input[index]))
        }
        XCTAssertLessThan(maxError, 1e-7)
    }

    func testBandFiltersMatchExpectedGainAtCenterFrequencies() {
        let sampleRate = 48_000.0
        let frameCount = 96_000

        for band in 0..<BandMode.five.bandCount {
            var gains = Array(repeating: 0.0, count: 10)
            gains[band] = 6.0

            var bank = BiquadFilterBank()
            bank.configure(mode: .five, gainsDB: gains, sampleRate: sampleRate)

            let frequency = BandMode.five.frequency(at: band)
            let input = sineWave(frequency: frequency, sampleRate: sampleRate, frameCount: frameCount, amplitude: 0.1)
            var output = Array(repeating: 0.0, count: frameCount)

            for frame in 0..<frameCount {
                output[frame] = bank.processSample(input[frame], channel: 0)
            }

            let amplitude = steadyStateAmplitude(output[(frameCount / 2)..<frameCount])
            let measuredGainDB = 20.0 * log10(amplitude / 0.1)
            let evaluated = FrequencyResponseEvaluator.evaluate(
                mode: .five,
                gains: gains.map { EQGain(decibels: $0) },
                sampleRate: sampleRate,
                pointCount: 2_000
            )
            let nearest = evaluated.min(by: {
                abs($0.frequencyHz - frequency) < abs($1.frequencyHz - frequency)
            })

            if BandMode.five.filterKind(at: band) == .peaking {
                XCTAssertEqual(measuredGainDB, 6.0, accuracy: 0.25, "band \(band)")
            } else {
                XCTAssertGreaterThan(measuredGainDB, 4.5, "band \(band)")
                XCTAssertLessThan(measuredGainDB, 6.1, "band \(band)")
            }
            XCTAssertEqual(nearest?.magnitudeDB ?? 0, measuredGainDB, accuracy: 0.25, "band \(band)")
        }
    }

    func testHighShelfIsActiveAtExternalHeadphoneSampleRate() {
        let sampleRate = 44_100.0
        let frameCount = 88_200

        for mode in [BandMode.five, BandMode.ten] {
            var gains = Array(repeating: 0.0, count: 10)
            let highBandIndex = mode.bandCount - 1
            gains[highBandIndex] = 6.0

            var bank = BiquadFilterBank()
            bank.configure(mode: mode, gainsDB: gains, sampleRate: sampleRate)

            let input = sineWave(
                frequency: 20_000,
                sampleRate: sampleRate,
                frameCount: frameCount,
                amplitude: 0.1
            )
            var output = Array(repeating: 0.0, count: frameCount)
            for frame in 0..<frameCount {
                output[frame] = bank.processSample(input[frame], channel: 0)
            }

            let amplitude = steadyStateAmplitude(output[(frameCount / 2)..<frameCount])
            let measuredGainDB = 20.0 * log10(amplitude / 0.1)
            XCTAssertEqual(measuredGainDB, 6.0, accuracy: 0.25, "\(mode) high band")
        }
    }

    func testShelfFiltersReachFullGainAwayFromCornerFrequency() {
        let sampleRate = 44_100.0

        for mode in [BandMode.five, BandMode.ten] {
            let lowShelf = BiquadCoefficients.bandFilter(
                mode: mode,
                bandIndex: 0,
                gainDB: 6.0,
                sampleRate: sampleRate
            )
            let highBandIndex = mode.bandCount - 1
            let highShelf = BiquadCoefficients.bandFilter(
                mode: mode,
                bandIndex: highBandIndex,
                gainDB: 6.0,
                sampleRate: sampleRate
            )

            XCTAssertEqual(lowShelf.magnitudeDB(at: mode.filterFrequency(at: 0), sampleRate: sampleRate), 3.0, accuracy: 0.1)
            XCTAssertGreaterThan(lowShelf.magnitudeDB(at: mode.frequency(at: 0), sampleRate: sampleRate), 4.5)
            XCTAssertEqual(lowShelf.magnitudeDB(at: 5.0, sampleRate: sampleRate), 6.0, accuracy: 0.1)
            XCTAssertEqual(lowShelf.magnitudeDB(at: 1_000.0, sampleRate: sampleRate), 0.0, accuracy: 0.1)

            XCTAssertEqual(highShelf.magnitudeDB(at: mode.filterFrequency(at: highBandIndex), sampleRate: sampleRate), 3.0, accuracy: 0.1)
            XCTAssertGreaterThan(highShelf.magnitudeDB(at: mode.frequency(at: highBandIndex), sampleRate: sampleRate), 4.5)
            XCTAssertEqual(highShelf.magnitudeDB(at: 20_000.0, sampleRate: sampleRate), 6.0, accuracy: 0.3)
            XCTAssertEqual(highShelf.magnitudeDB(at: 1_000.0, sampleRate: sampleRate), 0.0, accuracy: 0.1)
        }
    }

    func testUniformMaximumBoostDoesNotCreateCrossoverDropouts() {
        for mode in [BandMode.five, BandMode.ten] {
            let boosted = FrequencyResponseEvaluator.evaluate(
                mode: mode,
                gains: Array(repeating: EQGain(decibels: 12.0), count: mode.bandCount),
                sampleRate: 44_100,
                pointCount: 2_000
            )
            let minimumBoost = boosted.map(\.magnitudeDB).min() ?? 0
            XCTAssertGreaterThan(minimumBoost, 11.8, "\(mode) minimum boost")

            let attenuated = FrequencyResponseEvaluator.evaluate(
                mode: mode,
                gains: Array(repeating: EQGain(decibels: -12.0), count: mode.bandCount),
                sampleRate: 44_100,
                pointCount: 2_000
            )
            let maximumAttenuatedResponse = attenuated.map(\.magnitudeDB).max() ?? 0
            XCTAssertLessThan(maximumAttenuatedResponse, -11.8, "\(mode) maximum attenuated response")
        }
    }

    func testNyquistGuardKeepsBluetoothSCOSetupStable() {
        var bank = BiquadFilterBank()
        bank.configure(
            mode: .ten,
            gainsDB: Array(repeating: 12.0, count: 10),
            sampleRate: 16_000
        )

        var value = 0.0
        for frame in 0..<16_000 {
            let input = 0.01 * sin(2.0 * Double.pi * 500.0 * Double(frame) / 16_000.0)
            value = bank.processSample(input, channel: 0)
            XCTAssertTrue(value.isFinite)
        }
    }

    func testParameterAndModeTransitionsDoNotProduceLargeSampleJumps() {
        let parameterBuffer = TripleBuffer(initialValue: EQParameterSnapshot.flat())
        let processor = EQDSPProcessor(parameterBuffer: parameterBuffer, sampleRate: 48_000)
        let frameCount = 256
        let channelCount = 2
        let chunkCount = 24
        var output = [Float]()
        output.reserveCapacity(frameCount * channelCount * chunkCount)

        for chunk in 0..<chunkCount {
            if chunk == 4 {
                parameterBuffer.write(
                    EQParameterSnapshot(
                        bandMode: .ten,
                        isEnabled: true,
                        gains: Array(repeating: EQGain(decibels: 12.0), count: 10),
                        generation: 1
                    )
                )
            }
            if chunk == 10 {
                parameterBuffer.write(
                    EQParameterSnapshot(
                        bandMode: .five,
                        isEnabled: true,
                        gains: Array(repeating: EQGain(decibels: 12.0), count: 5),
                        generation: 2
                    )
                )
            }
            if chunk == 16 {
                parameterBuffer.write(
                    EQParameterSnapshot(
                        bandMode: .five,
                        isEnabled: false,
                        gains: Array(repeating: EQGain(decibels: 12.0), count: 5),
                        generation: 3
                    )
                )
            }

            var input = [Float]()
            input.reserveCapacity(frameCount * channelCount)
            for frame in 0..<frameCount {
                let absoluteFrame = chunk * frameCount + frame
                let sample = Float(0.05 * sin(2.0 * Double.pi * 1_000.0 * Double(absoluteFrame) / 48_000.0))
                input.append(sample)
                input.append(sample)
            }
            output.append(contentsOf: processInterleaved(input, channelCount: channelCount, processor: processor))
        }

        var maxJump = Float(0)
        for index in 2..<output.count where index % 2 == 0 {
            maxJump = max(maxJump, abs(output[index] - output[index - 2]))
        }

        XCTAssertTrue(output.allSatisfy(\.isFinite))
        XCTAssertLessThan(maxJump, 0.09)
    }

    func testFrequencyResponseEvaluatorReturnsFlatCurveForFlatEQ() {
        let points = FrequencyResponseEvaluator.evaluate(
            mode: .ten,
            gains: Array(repeating: .zero, count: 10),
            sampleRate: 48_000
        )
        XCTAssertEqual(points.count, 160)
        for point in points {
            XCTAssertEqual(point.magnitudeDB, 0, accuracy: 1e-9)
        }
    }
}
