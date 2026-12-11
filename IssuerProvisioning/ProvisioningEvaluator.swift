/// Where at least one of the issuer's cards can be added.
struct ProvisioningAvailability: Equatable, Sendable {
    let onDevice: Bool
    let onWatch: Bool

    static let none = ProvisioningAvailability(onDevice: false, onWatch: false)
}

/// The decision rules, without any dependency on PassKit.
enum ProvisioningEvaluator {
    /// - Parameters:
    ///   - suffixes: The last digits of the issuer's cards.
    ///   - passes: The passes already on the device.
    ///   - canAddToWatch: Receives the account identifier of a card that is present on the device.
    ///     It can be slow, so it is called as few times as possible.
    static func evaluate(
        suffixes: Set<String>,
        passes: [SecureElementPassSnapshot],
        canAddToWatch: (String) -> Bool
    ) -> ProvisioningAvailability {
        let presentPasses = passes.filter { pass in
            !pass.isDeactivated && suffixes.contains(pass.primaryAccountNumberSuffix)
        }
        let presentSuffixes = Set(presentPasses.map(\.primaryAccountNumberSuffix))

        // Passes are checked in order, once per account, until one can be added.
        var checkedIdentifiers: Set<String> = []
        let onWatch = presentPasses.contains { pass in
            let identifier = pass.primaryAccountIdentifier
            guard !identifier.isEmpty, checkedIdentifiers.insert(identifier).inserted else { return false }
            return canAddToWatch(identifier)
        }

        return ProvisioningAvailability(
            onDevice: !suffixes.isSubset(of: presentSuffixes),
            onWatch: onWatch
        )
    }
}
