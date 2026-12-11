/// What the framework needs from the pass library. Tests replace it with a fake.
protocol PassLibraryReading {
    var isAvailable: Bool { get }

    /// The Secure Element passes on the current device.
    func secureElementPasses() -> [SecureElementPassSnapshot]

    /// Whether the current device or an attached device can still add this account.
    ///
    /// For a card that is already on the current device, `true` can only concern the attached
    /// device, which is the Apple Watch.
    func canAddPass(primaryAccountIdentifier: String) -> Bool
}

/// The pass values used by the decision rules.
struct SecureElementPassSnapshot: Equatable, Sendable {
    let primaryAccountNumberSuffix: String
    let primaryAccountIdentifier: String
    let isDeactivated: Bool
}
