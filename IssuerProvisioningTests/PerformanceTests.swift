import Dispatch
import PassKit
import Testing
@testable import IssuerProvisioning

/// These tests cover the framework's own work and the number of PassKit calls.
/// The speed of PassKit itself can only be measured on a device with real cards.
struct PerformanceTests {
    private static let walletLimit = Duration.milliseconds(100)

    @Test("The completion handler receives the status within 100 ms in the worst case")
    func answersWithinWalletLimit() throws {
        // Worst case: every card is present and none can be added to the Watch,
        // so every account has to be checked.
        let lastDigits = (1000..<1100).map(String.init)
        // The machine can pause the test at any moment, which only ever adds time. The fastest of
        // several attempts is the closest to the time the framework needs.
        let durations = try (1...5).map { _ in
            let library = FakePassLibrary(passes: lastDigits.map { .pass($0, id: "account-\($0)") })
            let duration = try #require(timeToAnswer(forLastDigits: lastDigits, library: library))

            #expect(library.readCount == 1)
            #expect(library.checkedIdentifiers.count == lastDigits.count)
            return duration
        }

        #expect(try #require(durations.min()) < Self.walletLimit)
    }

    /// Without this test, a broken time measurement would let the test above always pass.
    @Test("The time measurement detects an answer slower than 100 ms")
    func detectsSlowAnswer() throws {
        let library = FakePassLibrary(passes: [.cardA], readDelay: 0.15)

        let duration = try #require(timeToAnswer(forLastDigits: ["1111"], library: library))

        #expect(duration > Self.walletLimit)
    }

    @Test("Watch checks stop at the first card that can be added")
    func stopsAtFirstAddableCard() {
        let library = FakePassLibrary(
            passes: [.cardA, .cardB, .cardC],
            addableIdentifiers: ["A", "B", "C"]
        )

        let status = library.makeProvider().status(
            forLastDigits: ["1111", "2222", "3333"],
            requiresAuthentication: false
        )

        #expect(status.remotePassEntriesAvailable)
        #expect(library.checkedIdentifiers == ["A"])
    }

    @Test("No Watch check starts after 50 ms, and the device answer stays correct", arguments: [
        // readTime, checkTime, expected number of checks
        (0, 1, 10),
        (0, 20, 3), // They start at 0, 20 and 40 ms.
        (30, 15, 2), // They start at 30 and 45 ms.
        (60, 1, 0),
    ])
    func stopsWhenOutOfTime(readTime: Int, checkTime: Int, expectedChecks: Int) {
        let presentCards = (1000..<1010).map(String.init)
        let library = FakePassLibrary(
            passes: presentCards.map { .pass($0, id: "account-\($0)") },
            readTime: .milliseconds(readTime),
            checkTime: .milliseconds(checkTime)
        )
        let walletLimit = library.now + .milliseconds(100)
        let provider = library.makeProvider()

        let status = provider.status(forLastDigits: presentCards + ["9999"], requiresAuthentication: false)

        #expect(library.now < walletLimit)
        #expect(library.checkedIdentifiers.count == expectedChecks)
        #expect(status.passEntriesAvailable)
        #expect(!status.remotePassEntriesAvailable)
    }

    /// The time between Wallet's call and its completion handler, or `nil` if it is never called.
    private func timeToAnswer(forLastDigits lastDigits: [String], library: FakePassLibrary) -> Duration? {
        let provider = library.makeProvider()

        // Same shape as `status(completion:)` in a customer's extension.
        func status(completion: (PKIssuerProvisioningExtensionStatus) -> Void) {
            completion(provider.status(forLastDigits: lastDigits, requiresAuthentication: true))
        }

        let clock = ContinuousClock()
        let start = clock.now
        var duration: Duration?
        status { _ in duration = clock.now - start }
        return duration
    }
}
