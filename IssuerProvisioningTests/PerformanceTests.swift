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
        let library = FakePassLibrary(passes: lastDigits.map { .pass($0, id: "account-\($0)") })

        let duration = try #require(timeToAnswer(forLastDigits: lastDigits, library: library))

        #expect(duration < Self.walletLimit)
        #expect(library.readCount == 1)
        #expect(library.checkedIdentifiers.count == lastDigits.count)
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

        let status = ProvisioningStatusProvider(library: library).status(
            forLastDigits: ["1111", "2222", "3333"],
            requiresAuthentication: false
        )

        #expect(status.remotePassEntriesAvailable)
        #expect(library.checkedIdentifiers == ["A"])
    }

    /// The time between Wallet's call and its completion handler, or `nil` if it is never called.
    private func timeToAnswer(forLastDigits lastDigits: [String], library: FakePassLibrary) -> Duration? {
        let provider = ProvisioningStatusProvider(library: library)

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
