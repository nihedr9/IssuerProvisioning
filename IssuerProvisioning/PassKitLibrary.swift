internal import PassKit

/// Connects the framework to `PKPassLibrary`. It contains no decision rules.
///
/// Apple requires each `PKPassLibrary` to be used on a single thread, so the provider creates one
/// for each request and drops it at the end.
struct PassKitLibrary: PassLibraryReading {
    private let library: PKPassLibrary

    init(library: PKPassLibrary) {
        self.library = library
    }

    var isAvailable: Bool {
        // Asked of the library's own class, so that a subclass in a customer's tests can answer.
        type(of: library).isPassLibraryAvailable()
    }

    func secureElementPasses() -> [SecureElementPassSnapshot] {
        library.passes(of: .secureElement)
            .compactMap(\.secureElementPass)
            .map(SecureElementPassSnapshot.init)
    }

    func canAddPass(primaryAccountIdentifier: String) -> Bool {
        library.canAddSecureElementPass(primaryAccountIdentifier: primaryAccountIdentifier)
    }
}

extension SecureElementPassSnapshot {
    init(_ pass: PKSecureElementPass) {
        self.init(
            primaryAccountNumberSuffix: pass.primaryAccountNumberSuffix,
            primaryAccountIdentifier: pass.primaryAccountIdentifier,
            isDeactivated: pass.passActivationState == .deactivated
        )
    }
}
