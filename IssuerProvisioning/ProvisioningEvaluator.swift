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
    ///   - hasTimeLeft: Asked before each Watch check. When it is false, no other check starts.
    ///   - canAddToWatch: Receives the account identifier of a card that is present on the device.
    ///     It can be slow, so it is called as few times as possible.
    static func evaluate(
        suffixes: Set<String>,
        passes: [SecureElementPassSnapshot],
        hasTimeLeft: () -> Bool,
        canAddToWatch: (String) -> Bool
    ) -> ProvisioningAvailability {
        let presentPasses = passes.filter { pass in
            !pass.isDeactivated && suffixes.contains(pass.primaryAccountNumberSuffix)
        }
        let presentSuffixes = Set(presentPasses.map(\.primaryAccountNumberSuffix))

        // Passes are checked in order, once per account, until one can be added or time runs out.
        var onWatch = false
        var checkedIdentifiers: Set<String> = []
        for identifier in presentPasses.map(\.primaryAccountIdentifier) where !onWatch {
            guard !identifier.isEmpty, checkedIdentifiers.insert(identifier).inserted else { continue }
            guard hasTimeLeft() else { break }
            onWatch = canAddToWatch(identifier)
        }

        return ProvisioningAvailability(
            onDevice: !suffixes.isSubset(of: presentSuffixes),
            onWatch: onWatch
        )
    }
}
