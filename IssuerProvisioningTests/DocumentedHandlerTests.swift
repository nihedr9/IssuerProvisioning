import IssuerProvisioning
import PassKit
import Testing

/// The handler of the README and Getting Started, as written there. This target does not isolate its
/// types to the main actor. `PublicAPITests` compiles the variant for targets that do.
final class IssuerExtensionHandler: PKIssuerProvisioningExtensionHandler {
    private let provider = ProvisioningStatusProvider()

    override func status(completion: @escaping (PKIssuerProvisioningExtensionStatus) -> Void) {
        let requestedAt = DispatchTime.now()
        let lastDigits = ["1234", "5678"] // Read these from your local cache.
        let status = provider.status(
            forLastDigits: lastDigits,
            requiresAuthentication: true,
            requestedAt: requestedAt
        )
        completion(status.extensionStatus)
    }
}

struct DocumentedHandlerTests {
    @Test("The documented handler gives Wallet a status")
    func documentedHandler() {
        var received: PKIssuerProvisioningExtensionStatus?

        IssuerExtensionHandler().status { received = $0 }

        #expect(received?.requiresAuthentication == true)
    }
}
