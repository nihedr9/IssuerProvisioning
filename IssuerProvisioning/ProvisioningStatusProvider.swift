public import Dispatch // For the times in the public API.
public import PassKit // For the pass library, and the status type that Wallet expects.

/// Computes the status a Wallet extension returns from
/// `PKIssuerProvisioningExtensionHandler.status(completion:)`.
///
/// Create one provider with the extension handler and keep it.
///
/// A provider can be called from any thread, including several at once. Apple requires each
/// `PKPassLibrary` to be used on a single thread, so the provider creates one for each request, on
/// the thread of the request, and drops it at the end.
public final class ProvisioningStatusProvider: Sendable {
    /// Wallet ignores the issuer when the status comes later than this.
    static let walletLimit = DispatchTimeInterval.milliseconds(100)

    private let makeLibrary: @Sendable () -> any PassLibraryReading
    private let watchCheckBudget: DispatchTimeInterval
    private let now: @Sendable () -> DispatchTime
    private let log: StatusLog

    /// Creates a provider.
    ///
    /// - Parameters:
    ///   - passLibrary: Creates the pass library of a request. It is called once now, because the
    ///     first pass library of a process takes the longest to create, then once for each request.
    ///     In your tests, return a subclass of `PKPassLibrary` with your own passes. See
    ///     <doc:TestingYourExtension>.
    ///   - logLevel: How much to write to the device log. By default, only problems. Use
    ///     ``LogLevel/debug`` while you integrate the framework.
    ///   - watchCheckBudget: How long after Wallet's request an Apple Watch check can still start.
    ///     See <doc:AnsweringInTime> before you change it.
    public convenience init(
        passLibrary: @escaping @Sendable () -> PKPassLibrary = { PKPassLibrary() },
        logLevel: LogLevel = .error,
        watchCheckBudget: DispatchTimeInterval = .milliseconds(50)
    ) {
        _ = passLibrary()
        self.init(
            makeLibrary: { PassKitLibrary(library: passLibrary()) },
            watchCheckBudget: watchCheckBudget,
            now: { DispatchTime.now() },
            log: StatusLog(level: logLevel)
        )
    }

    init(
        makeLibrary: @escaping @Sendable () -> any PassLibraryReading,
        watchCheckBudget: DispatchTimeInterval = .milliseconds(50),
        now: @escaping @Sendable () -> DispatchTime,
        log: StatusLog
    ) {
        self.makeLibrary = makeLibrary
        self.watchCheckBudget = watchCheckBudget
        self.now = now
        self.log = log
    }

    /// Returns the status to pass to Wallet's completion handler.
    ///
    /// The call is synchronous. Wallet expects an answer within 100 ms of its request, so
    /// `lastDigits` should come from a local cache and never from the network.
    ///
    /// To protect this limit, no new Apple Watch check starts once the `watchCheckBudget` of the
    /// provider has passed. The remaining cards are then not counted for the Watch, and the device log
    /// says so.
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
    ///   - requestedAt: When Wallet asked for the status. Read `DispatchTime.now()` first in
    ///     `status(completion:)` and pass it here, so that the time budget includes your own work.
    ///     When it is `nil`, the time budget starts with this call.
    /// - Returns: A status whose availability values are true when at least one card can be added.
    public func status(
        forLastDigits lastDigits: [String],
        requiresAuthentication: Bool,
        requestedAt: DispatchTime? = nil
    ) -> PKIssuerProvisioningExtensionStatus {
        let start = requestedAt ?? now()
        let availability = log.interval("Status") {
            availability(forLastDigits: lastDigits, deadline: start + watchCheckBudget)
        }

        let end = now()
        let duration = milliseconds(from: start, to: end)
        log.record(.answered(milliseconds: duration, onDevice: availability.onDevice, onWatch: availability.onWatch))
        if end >= start + Self.walletLimit {
            log.record(.late(milliseconds: duration))
        }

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
        input.problems.forEach { log.record(.inputProblem($0, total: lastDigits.count)) }

        // Without these checks, an invalid entry or an unavailable library would look like
        // a card that is missing from the device.
        guard !input.suffixes.isEmpty else {
            log.record(.noUsableEntry)
            return .none
        }
        // Only used during this call, on this thread.
        let library = makeLibrary()
        guard library.isAvailable else {
            log.record(.noPassLibrary)
            return .none
        }

        let readStart = now()
        let passes = log.interval("Read passes") { library.secureElementPasses() }
        // Zero passes for a user who has cards in Wallet is the sign of a missing entitlement.
        log.record(.passesRead(
            cards: input.suffixes.count,
            visiblePasses: passes.count,
            milliseconds: milliseconds(from: readStart, to: now())
        ))

        return ProvisioningEvaluator.evaluate(
            suffixes: input.suffixes,
            passes: passes,
            hasTimeLeft: {
                if now() < deadline { return true }
                log.record(.outOfTime)
                return false
            },
            canAddToWatch: { identifier in
                let checkStart = now()
                let canAdd = log.interval("Watch check") {
                    library.canAddPass(primaryAccountIdentifier: identifier)
                }
                log.record(.watchCheck(milliseconds: milliseconds(from: checkStart, to: now()), canAdd: canAdd))
                return canAdd
            }
        )
    }

    /// Zero when `end` is before `start`, which happens when a customer passes a later request time.
    private func milliseconds(from start: DispatchTime, to end: DispatchTime) -> UInt64 {
        guard end > start else { return 0 }
        return (end.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
    }
}
