import Combine
import IssuerProvisioning
import PassKit

/// Uses the framework the way a Wallet extension does: one provider, kept as a property, and one call
/// per request.
///
/// A real issuer makes this call in `PKIssuerProvisioningExtensionHandler.status(completion:)`, which
/// the system does not call on the main thread. That extension needs an entitlement from Apple, so
/// this app calls the framework directly, away from the main thread too.
@MainActor
final class StatusModel: ObservableObject {
    /// The values of a status, which can leave the task that computed it.
    struct Status: Sendable {
        let passEntriesAvailable: Bool
        let remotePassEntriesAvailable: Bool
        let requiresAuthentication: Bool
    }

    // A change to the input hides the previous answer, which no longer matches it. The text field also
    // writes its unchanged text when it loses focus, which must not count as a change.
    @Published var lastDigits = "1234, 5678" {
        didSet { if lastDigits != oldValue { inputChanged() } }
    }
    @Published var requiresAuthentication = true {
        didSet { if requiresAuthentication != oldValue { inputChanged() } }
    }
    @Published private(set) var status: Status?
    @Published private(set) var isWorking = false

    // PassKit can take seconds to answer the first time on a simulator that has just started, so it is
    // never used on the main thread. Even creating the provider takes several milliseconds.
    private let provider = Task.detached { ProvisioningStatusProvider(logLevel: .debug) }
    private var request = 0

    func getStatus() {
        request += 1
        let request = request
        let lastDigits = lastDigits.split(separator: ",").map(String.init)
        let requiresAuthentication = requiresAuthentication
        isWorking = true

        Task {
            let provider = await provider.value
            let status = await Task.detached {
                let status = provider.status(forLastDigits: lastDigits, requiresAuthentication: requiresAuthentication)
                return Status(
                    passEntriesAvailable: status.passEntriesAvailable,
                    remotePassEntriesAvailable: status.remotePassEntriesAvailable,
                    requiresAuthentication: status.requiresAuthentication
                )
            }.value

            // An answer to an older input or request is dropped.
            guard request == self.request else { return }
            self.status = status
            isWorking = false
        }
    }

    private func inputChanged() {
        request += 1
        status = nil
        isWorking = false
    }
}
