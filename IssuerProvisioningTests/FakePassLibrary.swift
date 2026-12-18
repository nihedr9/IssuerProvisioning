import Dispatch
import Foundation
@testable import IssuerProvisioning

/// An in-memory pass library that records how it is used.
///
/// The tests that use it make one request at a time, so it needs no lock.
final class FakePassLibrary: PassLibraryReading, @unchecked Sendable {
    let isAvailable: Bool
    private let passes: [SecureElementPassSnapshot]
    private let addableIdentifiers: Set<String>
    private let readDelay: TimeInterval
    private let readTime: DispatchTimeInterval
    private let checkTime: DispatchTimeInterval

    /// The time the provider sees. It only moves by `readTime` and `checkTime`, so the time budget is
    /// tested without depending on the speed of the machine.
    private(set) var now = DispatchTime(uptimeNanoseconds: 1_000_000_000)
    private(set) var readCount = 0
    private(set) var checkedIdentifiers: [String] = []

    /// - Parameters:
    ///   - readDelay: Seconds really spent reading the passes.
    ///   - readTime: Simulated time spent reading the passes.
    ///   - checkTime: Simulated time spent on each Watch check.
    init(
        passes: [SecureElementPassSnapshot] = [],
        addableIdentifiers: Set<String> = [],
        isAvailable: Bool = true,
        readDelay: TimeInterval = 0,
        readTime: DispatchTimeInterval = .milliseconds(0),
        checkTime: DispatchTimeInterval = .milliseconds(0)
    ) {
        self.passes = passes
        self.addableIdentifiers = addableIdentifiers
        self.isAvailable = isAvailable
        self.readDelay = readDelay
        self.readTime = readTime
        self.checkTime = checkTime
    }

    func makeProvider(
        log: StatusLog = StatusLog(level: .off),
        watchCheckBudget: DispatchTimeInterval = .milliseconds(50)
    ) -> ProvisioningStatusProvider {
        ProvisioningStatusProvider(
            makeLibrary: { self },
            watchCheckBudget: watchCheckBudget,
            now: { self.now },
            log: log
        )
    }

    func secureElementPasses() -> [SecureElementPassSnapshot] {
        readCount += 1
        now = now + readTime
        if readDelay > 0 { Thread.sleep(forTimeInterval: readDelay) }
        return passes
    }

    func canAddPass(primaryAccountIdentifier: String) -> Bool {
        checkedIdentifiers.append(primaryAccountIdentifier)
        now = now + checkTime
        return addableIdentifiers.contains(primaryAccountIdentifier)
    }
}

/// Collects the events that a provider records.
final class EventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [StatusEvent] = []

    var events: [StatusEvent] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var messages: [String] { events.map(\.message) }

    func append(_ event: StatusEvent) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(event)
    }
}

extension SecureElementPassSnapshot {
    static func pass(_ suffix: String, id: String, deactivated: Bool = false) -> Self {
        Self(primaryAccountNumberSuffix: suffix, primaryAccountIdentifier: id, isDeactivated: deactivated)
    }

    static let cardA = pass("1111", id: "A")
    static let cardB = pass("2222", id: "B")
    static let cardC = pass("3333", id: "C")
}
