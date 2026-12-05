import XCTest
@testable import MacEQCore

final class EQGainTests: XCTestCase {
    func testQuantizationAvoidsFloatingPointDrift() {
        let gain = EQGain(decibels: 0.1 + 0.2)
        XCTAssertEqual(gain.tenths, 3)
        XCTAssertEqual(gain.decibels, 0.3, accuracy: 0.000001)
    }

    func testClamping() {
        XCTAssertEqual(EQGain(decibels: 99).tenths, 120)
        XCTAssertEqual(EQGain(decibels: -99).tenths, -120)
    }

    func testParsingAcceptedFormats() {
        XCTAssertEqual(EQGain.parse("+3.5")?.tenths, 35)
        XCTAssertEqual(EQGain.parse("-4,2")?.tenths, -42)
        XCTAssertEqual(EQGain.parse("  12 dB ")?.tenths, 120)
        XCTAssertEqual(EQGain.parse("0")?.tenths, 0)
        XCTAssertEqual(EQGain.parse("-12.04")?.tenths, -120)
        XCTAssertEqual(EQGain.parse("+12.04")?.tenths, 120)
    }

    func testParsingRejectsInvalidStrings() {
        XCTAssertNil(EQGain.parse("abc"))
        XCTAssertNil(EQGain.parse(""))
        XCTAssertNil(EQGain.parse("dB"))
    }

    func testFormatting() {
        XCTAssertEqual(EQGain(decibels: 3.5).formatted, "+3.5")
        XCTAssertEqual(EQGain(decibels: -2.0).formatted, "-2.0")
        XCTAssertEqual(EQGain.zero.formatted, "0.0")
    }

    func testWholeNumberCodableRoundTripPreservesDecibels() throws {
        let original = EQGain(decibels: 3.0)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(EQGain.self, from: data)
        XCTAssertEqual(decoded, original)
    }
}
