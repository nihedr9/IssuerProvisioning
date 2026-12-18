import IssuerProvisioning
import Observation

/// Uses the framework the way a Wallet extension does: one provider, kept as a property, and one call
/// per request.
///
/// A real issuer makes this call in `PKIssuerProvisioningExtensionHandler.status(completion:)`, which
/// the system does not call on the main thread. That extension needs an entitlement from Apple, so
/// this app calls the framework directly, away from the main thread too.
@MainActor
@Observable
final class StatusModel {
    // A change to the input hides the previous answer, which no longer matches it. The text field also
    // writes its unchanged text when it loses focus, which must not count as a change.
    var lastDigits = "1234, 5678" {
        didSet { if lastDigits != oldValue { inputChanged() } }
    }
    var requiresAuthentication = true {
        didSet { if requiresAuthentication != oldValue { inputChanged() } }
    }
    private(set) var status: ProvisioningStatus?
    private(set) var isWorking = false

    // PassKit can take seconds to answer the first time on a simulator that has just started, so it is
    // never used on the main thread. Even creating the provider takes several milliseconds.
    private let provider = Task.detached { ProvisioningStatusProvider(logLevel: .debug) }
    @ObservationIgnored private var request = 0

    func getStatus() {
        request += 1
        let request = request
        let lastDigits = lastDigits.split(separator: ",").map(String.init)
        let requiresAuthentication = requiresAuthentication
        isWorking = true

        Task {
            let provider = await provider.value
            // The status is a value, so it can leave the background task.
            let status = await Task.detached {
                provider.status(forLastDigits: lastDigits, requiresAuthentication: requiresAuthentication)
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
