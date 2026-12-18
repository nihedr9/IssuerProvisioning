internal import Dispatch
public import PassKit // For the status type that Wallet expects.

/// Computes the status a Wallet extension returns from
/// `PKIssuerProvisioningExtensionHandler.status(completion:)`.
///
/// Create one provider with the extension handler and keep it. Creating it also creates the
/// `PKPassLibrary`, which is better done before Wallet starts waiting for the answer.
///
/// The provider is deliberately not `Sendable`: Apple requires each `PKPassLibrary` instance to be
/// used on a single thread.
public final class ProvisioningStatusProvider {
    /// No Watch check starts after this time. Wallet ignores the issuer after 100 ms. The rest is left
    /// for the check in progress, which cannot be interrupted, and for the customer's own code.
    private static let watchCheckBudget = DispatchTimeInterval.milliseconds(50)

    private let library: any PassLibraryReading
    private let now: () -> DispatchTime
    private let log: StatusLog

    /// Creates a provider that reads the device's pass library.
    ///
    /// - Parameter logLevel: How much to write to the device log. By default, only problems. Use
    ///   ``LogLevel/debug`` while you integrate the framework.
    public convenience init(logLevel: LogLevel = .error) {
        self.init(library: PassKitLibrary(), now: DispatchTime.now, log: StatusLog(level: logLevel))
    }

    init(library: any PassLibraryReading, now: @escaping () -> DispatchTime, log: StatusLog) {
        self.library = library
        self.now = now
        self.log = log
    }

    /// Returns the status to pass to Wallet's completion handler.
    ///
    /// The call is synchronous. Wallet expects an answer within 100 ms, so `lastDigits` should come
    /// from a local cache and never from the network.
    ///
    /// To protect this limit, no new Apple Watch check starts after 50 ms. The remaining cards are then
    /// not counted for the Watch, and the device log says so.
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
        let start = now()
        let availability = availability(forLastDigits: lastDigits, deadline: start + Self.watchCheckBudget)
        log.info("""
        Answered in \(milliseconds(since: start)) ms. Card to add on this device: \(availability.onDevice), \
        on Apple Watch: \(availability.onWatch).
        """)

        let status = PKIssuerProvisioningExtensionStatus()
        status.requiresAuthentication = requiresAuthentication
        status.passEntriesAvailable = availability.onDevice
        status.remotePassEntriesAvailable = availability.onWatch
        return status
    }

    private func availability(
        forLastDigits lastDigits: [String],
        deadline: DispatchTime
    ) -> ProvisioningAvailability {
        let input = ValidatedLastDigits(lastDigits)
        input.warnings.forEach { log.error($0) }

        // Without these checks, an invalid entry or an unavailable library would look like
        // a card that is missing from the device.
        guard !input.suffixes.isEmpty else {
            log.debug("No usable entry, so there is nothing to add.")
            return .none
        }
        guard library.isAvailable else {
            log.error("This device has no pass library, so there is nothing to add.")
            return .none
        }

        let passes = library.secureElementPasses()
        // Zero passes for a user who has cards in Wallet is the sign of a missing entitlement.
        log.debug("Cards to look for: \(input.suffixes.count). Passes this extension can see: \(passes.count).")

        return ProvisioningEvaluator.evaluate(
            suffixes: input.suffixes,
            passes: passes,
            hasTimeLeft: {
                if now() < deadline { return true }
                log.error("Out of time: some cards were not checked for the Apple Watch.")
                return false
            },
            canAddToWatch: { identifier in
                let start = now()
                let canAdd = library.canAddPass(primaryAccountIdentifier: identifier)
                log.debug("Watch check in \(milliseconds(since: start)) ms. Can be added: \(canAdd).")
                return canAdd
            }
        )
    }

    private func milliseconds(since start: DispatchTime) -> UInt64 {
        (now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
    }
}
