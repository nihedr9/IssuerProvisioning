import Foundation
import PassKit

// Subclasses of PassKit types, as a customer would write them to test their extension. They are
// `nonisolated` because this target isolates its types to the main actor by default, and PassKit's
// types are not isolated.

/// A pass library with fixed passes. It records how the provider uses it, and whether it is used on
/// another thread than the one that created it, which Apple forbids.
nonisolated final class StubPassLibrary: PKPassLibrary, @unchecked Sendable {
    private let passes: [PKPass]
    private let addableIdentifiers: Set<String>
    private let readDelay: TimeInterval
    private let creatingThread = pthread_self()

    private let lock = NSLock()
    private var _requestedTypes: [PKPassType] = []
    private var _checkedIdentifiers: [String] = []
    private var _wasUsedOnAnotherThread = false

    /// - Parameter readDelay: Seconds spent reading the passes, so that requests overlap.
    init(passes: [PKPass] = [], addableIdentifiers: Set<String> = [], readDelay: TimeInterval = 0) {
        self.passes = passes
        self.addableIdentifiers = addableIdentifiers
        self.readDelay = readDelay
        super.init()
    }

    var requestedTypes: [PKPassType] { locked { _requestedTypes } }
    var checkedIdentifiers: [String] { locked { _checkedIdentifiers } }
    var wasUsedOnAnotherThread: Bool { locked { _wasUsedOnAnotherThread } }

    override func passes(of passType: PKPassType) -> [PKPass] {
        recordUse { _requestedTypes.append(passType) }
        if readDelay > 0 { Thread.sleep(forTimeInterval: readDelay) }
        return passes
    }

    override func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {
        recordUse { _checkedIdentifiers.append(primaryAccountIdentifier) }
        return addableIdentifiers.contains(primaryAccountIdentifier)
    }

    private func recordUse(_ change: () -> Void) {
        let isCreatingThread = pthread_equal(creatingThread, pthread_self()) != 0
        locked {
            change()
            if !isCreatingThread { _wasUsedOnAnotherThread = true }
        }
    }

    private func locked<Value>(_ body: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

/// A device without Wallet.
nonisolated final class UnavailablePassLibrary: PKPassLibrary, @unchecked Sendable {
    private let lock = NSLock()
    private var _readCount = 0

    override class func isPassLibraryAvailable() -> Bool { false }

    var readCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return _readCount
    }

    override func passes(of passType: PKPassType) -> [PKPass] {
        lock.lock()
        defer { lock.unlock() }
        _readCount += 1
        return []
    }
}

nonisolated final class StubPass: PKPass {
    private let stub: PKSecureElementPass?

    init(_ stub: PKSecureElementPass?) {
        self.stub = stub
        super.init()
    }

    override var secureElementPass: PKSecureElementPass? { stub }
}

nonisolated final class StubSecureElementPass: PKSecureElementPass {
    private let suffix: String
    private let identifier: String
    private let state: PKSecureElementPass.PassActivationState

    init(suffix: String = "1111", identifier: String = "A", state: PKSecureElementPass.PassActivationState = .activated) {
        self.suffix = suffix
        self.identifier = identifier
        self.state = state
        super.init()
    }

    override var primaryAccountNumberSuffix: String { suffix }
    override var primaryAccountIdentifier: String { identifier }
    override var passActivationState: PKSecureElementPass.PassActivationState { state }
}
