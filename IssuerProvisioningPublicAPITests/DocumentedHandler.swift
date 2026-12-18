import IssuerProvisioning
import PassKit

/// The handler of Getting Started, written as it says for a target that isolates its types to the main
/// actor by default, like this one. If the documented code stops compiling, these tests do too.
nonisolated final class IssuerExtensionHandler: PKIssuerProvisioningExtensionHandler {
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
