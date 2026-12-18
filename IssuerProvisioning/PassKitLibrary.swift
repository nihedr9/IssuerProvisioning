internal import PassKit

/// Connects the framework to `PKPassLibrary`. It contains no decision rules.
struct PassKitLibrary: PassLibraryReading {
    private let library: PKPassLibrary

    init(library: PKPassLibrary = PKPassLibrary()) {
        self.library = library
    }

    var isAvailable: Bool {
        PKPassLibrary.isPassLibraryAvailable()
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
