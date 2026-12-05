import XCTest
@testable import MacEQCore

final class AutomaticGainCompensationTests: XCTestCase {
    func testFlatEQRequiresNoOutputTrim() {
        for mode in [BandMode.five, BandMode.ten] {
            let trim = AutomaticGainCompensation.outputTrimDB(
                mode: mode,
                gains: Array(repeating: .zero, count: mode.bandCount),
                sampleRate: 44_100
            )
            XCTAssertEqual(trim, 0, accuracy: 1e-12)
        }
    }

    func testMaximumBoostProducesSubstantialOutputTrim() {
        let fiveTrim = AutomaticGainCompensation.outputTrimDB(
            mode: .five,
            gains: Array(repeating: EQGain(decibels: 12.0), count: BandMode.five.bandCount),
            sampleRate: 44_100
        )
        XCTAssertEqual(fiveTrim, -16.15, accuracy: 0.2)

        let tenTrim = AutomaticGainCompensation.outputTrimDB(
            mode: .ten,
            gains: Array(repeating: EQGain(decibels: 12.0), count: BandMode.ten.bandCount),
            sampleRate: 44_100
        )
        XCTAssertEqual(tenTrim, -18.72, accuracy: 0.2)
    }

    func testLocalizedBoostRequiresLessTrimThanFullBoost() {
        let allBoost = Array(repeating: EQGain(decibels: 12.0), count: BandMode.ten.bandCount)
        var highBoost = Array(repeating: EQGain.zero, count: BandMode.ten.bandCount)
        highBoost[BandMode.ten.bandCount - 1] = EQGain(decibels: 12.0)

        let allTrim = AutomaticGainCompensation.outputTrimDB(
            mode: .ten,
            gains: allBoost,
            sampleRate: 44_100
        )
        let highTrim = AutomaticGainCompensation.outputTrimDB(
            mode: .ten,
            gains: highBoost,
            sampleRate: 44_100
        )

        XCTAssertEqual(highTrim, -3.74, accuracy: 0.2)
        XCTAssertGreaterThan(highTrim, allTrim)
    }

    func testCutOnlyEQDoesNotReceiveMakeupGain() {
        for mode in [BandMode.five, BandMode.ten] {
            let trim = AutomaticGainCompensation.outputTrimDB(
                mode: mode,
                gains: Array(repeating: EQGain(decibels: -12.0), count: mode.bandCount),
                sampleRate: 44_100
            )
            XCTAssertEqual(trim, 0, accuracy: 1e-12)
        }
    }
}
