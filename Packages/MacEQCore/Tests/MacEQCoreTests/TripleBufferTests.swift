import XCTest
import Synchronization
@testable import MacEQCore

private struct ProbeValue: Equatable, Sendable {
    var a: UInt64
    var b: UInt64
    var c: UInt64
    var d: UInt64

    init(_ value: UInt64) {
        a = value
        b = value
        c = value
        d = value
    }

    var isConsistent: Bool {
        a == b && b == c && c == d
    }
}

private final class TripleBufferTestResult: @unchecked Sendable {
    var mismatchedValues = 0
    var finalValue: UInt64?
}

final class TripleBufferTests: XCTestCase {
    func testConcurrentWriterAndReaderNeverSeePartiallyWrittenValues() {
        let iterations: UInt64 = 100_000
        let buffer = TripleBuffer(initialValue: ProbeValue(0))
        let result = TripleBufferTestResult()
        let writerFinished = Atomic<Bool>(false)
        let group = DispatchGroup()
        let writerQueue = DispatchQueue(label: "TripleBufferTests.writer")
        let readerQueue = DispatchQueue(label: "TripleBufferTests.reader")

        group.enter()
        writerQueue.async {
            for value in 1...iterations {
                buffer.write(ProbeValue(value))
            }
            writerFinished.store(true, ordering: .releasing)
            group.leave()
        }

        group.enter()
        readerQueue.async {
            var mismatches = 0
            while !writerFinished.load(ordering: .acquiring) {
                let value = buffer.read()
                if !value.isConsistent {
                    mismatches += 1
                }
            }

            let finalValue = buffer.read()
            if !finalValue.isConsistent {
                mismatches += 1
            }
            result.mismatchedValues = mismatches
            result.finalValue = finalValue.a
            group.leave()
        }

        XCTAssertEqual(group.wait(timeout: .now() + 10), .success)
        XCTAssertEqual(result.mismatchedValues, 0)
        XCTAssertEqual(result.finalValue, iterations)
    }

    func testReaderObservesLatestPublishedSnapshot() {
        let buffer = TripleBuffer(initialValue: EQParameterSnapshot.flat())
        let first = EQParameterSnapshot(
            bandMode: .five,
            isEnabled: false,
            gains: Array(repeating: EQGain(decibels: 1.0), count: 5),
            generation: 1
        )
        let second = EQParameterSnapshot(
            bandMode: .ten,
            isEnabled: true,
            gains: Array(repeating: EQGain(decibels: 2.0), count: 10),
            generation: 2
        )

        buffer.write(first)
        buffer.write(second)
        XCTAssertEqual(buffer.read(), second)
        XCTAssertEqual(buffer.read(), second)
    }
}
