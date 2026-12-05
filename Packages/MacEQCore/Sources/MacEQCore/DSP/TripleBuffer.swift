import Synchronization

private enum TripleBufferConstants {
    static let indexMask: UInt8 = 0x03
    static let dirtyBit: UInt8 = 0x04
}

public final class TripleBuffer<T>: @unchecked Sendable {
    private let storage: UnsafeMutablePointer<T>
    private let sharedState = Atomic<UInt8>(0)
    private var inputIndex: UInt8 = 1
    private var outputIndex: UInt8 = 2

    public init(initialValue: T) {
        storage = UnsafeMutablePointer<T>.allocate(capacity: 3)
        storage.initialize(repeating: initialValue, count: 3)
    }

    deinit {
        storage.deinitialize(count: 3)
        storage.deallocate()
    }

    public func write(_ value: T) {
        storage.advanced(by: Int(inputIndex)).pointee = value
        let formerState = sharedState.exchange(
            inputIndex | TripleBufferConstants.dirtyBit,
            ordering: .acquiringAndReleasing
        )
        inputIndex = formerState & TripleBufferConstants.indexMask
    }

    public func read() -> T {
        if sharedState.load(ordering: .relaxed) & TripleBufferConstants.dirtyBit != 0 {
            let formerState = sharedState.exchange(
                outputIndex,
                ordering: .acquiringAndReleasing
            )
            outputIndex = formerState & TripleBufferConstants.indexMask
        }
        return storage.advanced(by: Int(outputIndex)).pointee
    }
}
