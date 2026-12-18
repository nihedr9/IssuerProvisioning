import Foundation
import IssuerProvisioning
import OSLog
import PassKit
import Testing

/// Uses the framework as a customer does: through its public API only, without `@testable`.
struct PublicAPITests {
    @Test("Only a deactivated pass counts as absent from the device", arguments: [
        (PKSecureElementPass.PassActivationState.activated, false),
        (.requiresActivation, false),
        (.activating, false),
        (.suspended, false),
        (.deactivated, true),
    ])
    func activationStates(state: PKSecureElementPass.PassActivationState, isAbsent: Bool) {
        let library = StubPassLibrary(passes: [StubPass(StubSecureElementPass(state: state))], addableIdentifiers: ["A"])
        let provider = ProvisioningStatusProvider(passLibrary: { library })

        let status = provider.status(forLastDigits: ["1111"], requiresAuthentication: false)

        #expect(status.passEntriesAvailable == isAbsent)
        #expect(status.remotePassEntriesAvailable == !isAbsent)
        #expect(library.requestedTypes == [.secureElement])
        #expect(library.checkedIdentifiers == (isAbsent ? [] : ["A"]))
    }

    @Test("Passes without Secure Element data are ignored")
    func ignoresOtherPasses() {
        let library = StubPassLibrary(passes: [StubPass(nil)], addableIdentifiers: ["A"])

        let status = ProvisioningStatusProvider(passLibrary: { library })
            .status(forLastDigits: ["1111"], requiresAuthentication: false)

        #expect(status.passEntriesAvailable)
        #expect(!status.remotePassEntriesAvailable)
        #expect(library.checkedIdentifiers.isEmpty)
    }

    @Test("Without a pass library, nothing can be added and no pass is read")
    func unavailableLibrary() {
        let library = UnavailablePassLibrary()

        let status = ProvisioningStatusProvider(passLibrary: { library })
            .status(forLastDigits: ["1111"], requiresAuthentication: true)

        #expect(!status.passEntriesAvailable)
        #expect(!status.remotePassEntriesAvailable)
        #expect(status.requiresAuthentication)
        #expect(library.readCount == 0)
    }

    @Test("Each request uses its own pass library, only on its own thread")
    nonisolated func oneLibraryPerRequest() {
        let libraries = LibraryRegistry()
        // This test is about threads, not time: on a slow simulator, the default 50 ms budget could stop
        // the Watch checks that it expects.
        let provider = ProvisioningStatusProvider(passLibrary: { libraries.make() }, watchCheckBudget: .seconds(60))
        let statuses = StatusRegistry()

        // The requests overlap, because each read takes 5 ms.
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            statuses.append(provider.status(forLastDigits: ["1111"], requiresAuthentication: false))
        }

        // The first library is created with the provider, and never used.
        #expect(libraries.all.count == 9)
        #expect(libraries.all.first?.requestedTypes == [])
        #expect(libraries.all.dropFirst().allSatisfy { $0.requestedTypes == [.secureElement] })
        #expect(libraries.all.allSatisfy { !$0.wasUsedOnAnotherThread })
        #expect(statuses.all.count == 8)
        #expect(statuses.all.allSatisfy { !$0.passEntriesAvailable && $0.remotePassEntriesAvailable })
    }

    /// Without this test, a broken thread check would let the test above always pass.
    @Test("The stub detects a library used on another thread than the one that created it")
    nonisolated func detectsUseOnAnotherThread() {
        let box = LibraryRegistry()
        let created = DispatchSemaphore(value: 0)
        Thread {
            _ = box.make()
            created.signal()
        }.start()
        created.wait()

        let library = box.all[0]
        _ = library.passes(of: .secureElement)

        #expect(library.wasUsedOnAnotherThread)
    }

    @Test("The documented handler gives Wallet a status")
    func documentedHandler() {
        var received: PKIssuerProvisioningExtensionStatus?

        IssuerExtensionHandler().status { received = $0 }

        #expect(received?.requiresAuthentication == true)
    }

    @Test("The status gives Wallet the same values, and compares by value", arguments: [false, true], [false, true])
    func extensionStatus(onDevice: Bool, onWatch: Bool) {
        for requiresAuthentication in [false, true] {
            let status = ProvisioningStatus(
                passEntriesAvailable: onDevice,
                remotePassEntriesAvailable: onWatch,
                requiresAuthentication: requiresAuthentication
            )

            let extensionStatus = status.extensionStatus

            #expect(extensionStatus.passEntriesAvailable == onDevice)
            #expect(extensionStatus.remotePassEntriesAvailable == onWatch)
            #expect(extensionStatus.requiresAuthentication == requiresAuthentication)
            #expect(status == ProvisioningStatus(
                passEntriesAvailable: onDevice,
                remotePassEntriesAvailable: onWatch,
                requiresAuthentication: requiresAuthentication
            ))
            #expect(status != ProvisioningStatus(
                passEntriesAvailable: !onDevice,
                remotePassEntriesAvailable: onWatch,
                requiresAuthentication: requiresAuthentication
            ))
        }
    }

    @Test("Problems reach the device log, under the subsystem that Troubleshooting documents")
    func deviceLog() throws {
        let start = Date()
        // Tests run in parallel, so the counts make this message unique.
        let lastDigits = ["1234", "5678", "x", "y", "z", "9999", "0000"]

        _ = ProvisioningStatusProvider(passLibrary: { StubPassLibrary() })
            .status(forLastDigits: lastDigits, requiresAuthentication: false)

        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(
            at: store.position(date: start),
            matching: NSPredicate(format: "subsystem == %@", "com.nihedmajdoub.IssuerProvisioning")
        )
        let messages = entries
            .compactMap { $0 as? OSLogEntryLog }
            .filter { $0.composedMessage == "3 of 7 entries ignored: only the digits 0 to 9 are accepted." }
        #expect(messages.map(\.level) == [.error])
    }

    #if targetEnvironment(simulator)
    @Test("With real PassKit, valid digits are a card to add on a simulator, which has no passes")
    func realPassKit() {
        let status = ProvisioningStatusProvider(logLevel: .debug)
            .status(forLastDigits: ["1234"], requiresAuthentication: true)

        #expect(status.passEntriesAvailable)
        #expect(!status.remotePassEntriesAvailable)
        #expect(status.requiresAuthentication)
    }

    @Test("With real PassKit on a simulator, a request takes less than 100 ms once PassKit has started")
    func realPassKitTime() throws {
        let provider = ProvisioningStatusProvider()
        // The first request of a process can take much longer, especially on a simulator that has just
        // started.
        _ = provider.status(forLastDigits: ["1234"], requiresAuthentication: true)

        let durations = (1...5).map { _ in
            let start = DispatchTime.now().uptimeNanoseconds
            _ = provider.status(forLastDigits: ["1234"], requiresAuthentication: true)
            return DispatchTime.now().uptimeNanoseconds - start
        }

        #expect(try #require(durations.min()) < 100_000_000)
    }
    #endif
}

/// Creates the pass libraries of a provider, and keeps them to check how they were used.
nonisolated final class LibraryRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var libraries: [StubPassLibrary] = []

    var all: [StubPassLibrary] {
        lock.lock()
        defer { lock.unlock() }
        return libraries
    }

    func make() -> StubPassLibrary {
        let library = StubPassLibrary(passes: [StubPass(StubSecureElementPass())], addableIdentifiers: ["A"], readDelay: 0.005)
        lock.lock()
        defer { lock.unlock() }
        libraries.append(library)
        return library
    }
}

nonisolated final class StatusRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var statuses: [ProvisioningStatus] = []

    var all: [ProvisioningStatus] {
        lock.lock()
        defer { lock.unlock() }
        return statuses
    }

    func append(_ status: ProvisioningStatus) {
        lock.lock()
        defer { lock.unlock() }
        statuses.append(status)
    }
}
