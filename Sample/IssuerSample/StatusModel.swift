import Combine
import IssuerProvisioning
import PassKit

/// Uses the framework the way a Wallet extension does: one provider, kept as a property, and one call
/// per request.
///
/// A real issuer makes this call in `PKIssuerProvisioningExtensionHandler.status(completion:)`. That
/// extension needs an entitlement from Apple, so this app calls the framework directly.
@MainActor
final class StatusModel: ObservableObject {
    // A change to the input hides the previous answer, which no longer matches it.
    @Published var lastDigits = "1234, 5678" { didSet { status = nil } }
    @Published var requiresAuthentication = true { didSet { status = nil } }
    @Published private(set) var status: PKIssuerProvisioningExtensionStatus?

    private let provider = ProvisioningStatusProvider(logLevel: .debug)

    func getStatus() {
        status = provider.status(
            forLastDigits: lastDigits.split(separator: ",").map(String.init),
            requiresAuthentication: requiresAuthentication
        )
    }
}
