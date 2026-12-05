import XCTest
@testable import MacEQCore

private struct DeterministicRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class BandModeInterpolatorTests: XCTestCase {
    func testFiveToTenUsesAnchorBandsAndMidpoints() {
        let five = [
            EQGain(decibels: 1.0),
            EQGain(decibels: 3.0),
            EQGain(decibels: -2.0),
            EQGain(decibels: 6.0),
            EQGain(decibels: -4.0)
        ]

        let ten = BandModeInterpolator.interpolate5To10(five)
        XCTAssertEqual(ten.map(\.decibels), [1.0, 1.0, 2.0, 3.0, 0.5, -2.0, 2.0, 6.0, 1.0, -4.0])
    }

    func testFiveTenFiveRoundTripIsLosslessForRandomVectors() {
        var generator = DeterministicRandomNumberGenerator(seed: 42)

        for _ in 0..<10_000 {
            let gains = (0..<5).map { _ in
                EQGain(tenths: Int.random(in: -120...120, using: &generator))
            }
            let roundTripped = BandModeInterpolator.downsample10To5(
                BandModeInterpolator.interpolate5To10(gains)
            )
            XCTAssertEqual(roundTripped, gains)
        }
    }

    func testFiveTenFiveRoundTripIsLosslessAtBoundaries() {
        let vectors = [
            Array(repeating: EQGain(tenths: -120), count: 5),
            Array(repeating: EQGain.zero, count: 5),
            Array(repeating: EQGain(tenths: 120), count: 5),
            [EQGain(tenths: -120), EQGain(tenths: 120), EQGain(tenths: 1), EQGain(tenths: -1), EQGain(tenths: 2)]
        ]

        for gains in vectors {
            XCTAssertEqual(
                BandModeInterpolator.downsample10To5(BandModeInterpolator.interpolate5To10(gains)),
                gains
            )
        }
    }

    func testConstantTenBandCurveRemainsConstant() {
        let ten = Array(repeating: EQGain(decibels: 6.0), count: 10)
        let five = BandModeInterpolator.downsample10To5(ten)
        XCTAssertEqual(five, Array(repeating: EQGain(decibels: 6.0), count: 5))
    }

    func testTenToFiveDistributesIntermediateBandResiduals() {
        var ten = Array(repeating: EQGain.zero, count: 10)
        ten[0] = EQGain(decibels: 6.0)
        ten[2] = EQGain(decibels: 4.0)

        let five = BandModeInterpolator.downsample10To5(ten)
        XCTAssertEqual(five[0].decibels, 4.0, accuracy: 0.000001)
        XCTAssertEqual(five[1].decibels, 1.0, accuracy: 0.000001)
        for index in 2..<5 {
            XCTAssertEqual(five[index].decibels, 0.0, accuracy: 0.000001)
        }
    }

    func testConvertNormalizesArrayLength() {
        let converted = BandModeInterpolator.convert(
            [EQGain(decibels: 1.0)],
            from: .five,
            to: .five
        )
        XCTAssertEqual(converted.count, 5)
        XCTAssertEqual(converted[0], EQGain(decibels: 1.0))
        XCTAssertEqual(converted[1], .zero)
    }
}
