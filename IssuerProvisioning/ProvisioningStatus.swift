public import PassKit // For the status type that Wallet expects.

/// Whether the user has cards to add to this device and to their Apple Watch.
///
/// Pass ``extensionStatus`` to the completion handler of
/// `PKIssuerProvisioningExtensionHandler.status(completion:)`.
///
/// Unlike Apple's `PKIssuerProvisioningExtensionStatus`, a mutable class, this status is a value: it
/// can cross threads and tasks, and two statuses with the same values are equal.
public struct ProvisioningStatus: Equatable, Sendable {
    /// Whether at least one card can be added to this iPhone or iPad.
    public let passEntriesAvailable: Bool

    /// Whether at least one card can be added to the paired Apple Watch.
    public let remotePassEntriesAvailable: Bool

    /// Whether the user must log in before adding a card. It is the value you gave, unchanged.
    public let requiresAuthentication: Bool

    /// Creates a status, for example to compare with the provider's answer in your tests.
    public init(passEntriesAvailable: Bool, remotePassEntriesAvailable: Bool, requiresAuthentication: Bool) {
        self.passEntriesAvailable = passEntriesAvailable
        self.remotePassEntriesAvailable = remotePassEntriesAvailable
        self.requiresAuthentication = requiresAuthentication
    }

    /// The same values in the type that Wallet expects. Each call creates a new instance.
    public var extensionStatus: PKIssuerProvisioningExtensionStatus {
        let status = PKIssuerProvisioningExtensionStatus()
        status.passEntriesAvailable = passEntriesAvailable
        status.remotePassEntriesAvailable = remotePassEntriesAvailable
        status.requiresAuthentication = requiresAuthentication
        return status
    }
}
