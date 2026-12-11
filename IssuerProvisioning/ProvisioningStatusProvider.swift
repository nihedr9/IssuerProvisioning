internal import os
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
    private static let logger = Logger(subsystem: "com.nihedmajdoub.IssuerProvisioning", category: "Input")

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
    ///     Duplicates are ignored. Entries that contain anything other than the digits 0 to 9, or that
    ///     are as long as a full card number, are also ignored and reported in the device log. The
    ///     log never contains the digits.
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
        let input = ValidatedLastDigits(lastDigits)
        for warning in input.warnings {
            Self.logger.error("\(warning, privacy: .public)")
        }

        // Without these checks, an invalid entry or an unavailable library would look like
        // a card that is missing from the device.
        guard !input.suffixes.isEmpty, library.isAvailable else { return .none }

        return ProvisioningEvaluator.evaluate(
            suffixes: input.suffixes,
            passes: library.secureElementPasses(),
            canAddToWatch: library.canAddPass(primaryAccountIdentifier:)
        )
    }
}
