import Foundation
import PassKit

/// Computes the status a Wallet extension returns from
/// `PKIssuerProvisioningExtensionHandler.status(completion:)`.
///
/// Create one provider with the extension handler and keep it. Creating it also creates the
/// `PKPassLibrary`, which is better done before Wallet starts waiting for the answer.
///
/// The provider is deliberately not `Sendable`: Apple requires each `PKPassLibrary` instance to be
/// used on a single thread.
public final class ProvisioningStatusProvider {
    private let library: any PassLibraryReading

    /// Creates a provider that reads the device's pass library.
    public convenience init() {
        self.init(library: PassKitLibrary())
    }

    init(library: any PassLibraryReading) {
        self.library = library
    }

    /// Returns the status to pass to Wallet's completion handler.
    ///
    /// The call is synchronous. Wallet expects an answer within 100 ms, so `lastDigits` should come
    /// from a local cache and never from the network.
    ///
    /// - Parameters:
    ///   - lastDigits: The last digits of each card the issuer can provision, in the same format as
    ///     `PKSecureElementPass.primaryAccountNumberSuffix`. Surrounding spaces are removed.
    ///     Duplicates and entries that are not made of the digits 0 to 9 are ignored.
    ///   - requiresAuthentication: Whether the user must log in before adding a card. Copied to the
    ///     returned status without any change. When it is `true`, Apple requires the app to provide
    ///     a `PKIssuerProvisioningExtensionAuthorizationProviding` UI extension.
    /// - Returns: A status whose availability values are true when at least one card can be added.
    public func status(
        forLastDigits lastDigits: [String],
        requiresAuthentication: Bool
    ) -> PKIssuerProvisioningExtensionStatus {
        let availability = availability(forLastDigits: lastDigits)

        let status = PKIssuerProvisioningExtensionStatus()
        status.requiresAuthentication = requiresAuthentication
        status.passEntriesAvailable = availability.onDevice
        status.remotePassEntriesAvailable = availability.onWatch
        return status
    }

    private func availability(forLastDigits lastDigits: [String]) -> ProvisioningAvailability {
        let suffixes = Set(lastDigits.compactMap(Self.normalized))

        // Without these checks, an invalid entry or an unavailable library would look like
        // a card that is missing from the device.
        guard !suffixes.isEmpty, library.isAvailable else { return .none }

        return ProvisioningEvaluator.evaluate(
            suffixes: suffixes,
            passes: library.secureElementPasses(),
            canAddToWatch: library.canAddPass(primaryAccountIdentifier:)
        )
    }

    private static func normalized(_ lastDigits: String) -> String? {
        let trimmed = lastDigits.trimmingCharacters(in: .whitespacesAndNewlines)
        let isValid = !trimmed.isEmpty && trimmed.allSatisfy { ("0"..."9").contains($0) }
        return isValid ? trimmed : nil
    }
}
