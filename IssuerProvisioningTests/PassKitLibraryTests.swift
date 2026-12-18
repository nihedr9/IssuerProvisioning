import Dispatch
import PassKit
import Testing
@testable import IssuerProvisioning

/// Checks the connection to PassKit with subclasses of its types.
struct PassKitLibraryTests {
    @Test("Only a deactivated pass counts as absent from the device", arguments: [
        (PKSecureElementPass.PassActivationState.activated, false),
        (.requiresActivation, false),
        (.activating, false),
        (.suspended, false),
        (.deactivated, true),
    ])
    func activationStates(state: PKSecureElementPass.PassActivationState, isAbsent: Bool) {
        let library = StubPKPassLibrary(pass: StubPass(StubSecureElementPass(state: state)))
        let start = DispatchTime.now()
        let provider = ProvisioningStatusProvider(
            library: PassKitLibrary(library: library),
            now: { start },
            log: StatusLog(level: .off)
        )

        let status = provider.status(forLastDigits: ["1111"], requiresAuthentication: false)

        #expect(status.passEntriesAvailable == isAbsent)
        #expect(status.remotePassEntriesAvailable == !isAbsent)
        #expect(library.requestedTypes == [.secureElement])
        #expect(library.checkedIdentifiers == (isAbsent ? [] : ["A"]))
    }

    @Test("Passes without Secure Element data are ignored")
    func ignoresOtherPasses() {
        let library = PassKitLibrary(library: StubPKPassLibrary(pass: StubPass(nil)))

        #expect(library.secureElementPasses().isEmpty)
    }
}

private final class StubPKPassLibrary: PKPassLibrary {
    private let pass: PKPass
    private(set) var requestedTypes: [PKPassType] = []
    private(set) var checkedIdentifiers: [String] = []

    init(pass: PKPass) {
        self.pass = pass
        super.init()
    }

    override func passes(of passType: PKPassType) -> [PKPass] {
        requestedTypes.append(passType)
        return [pass]
    }

    override func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {
        checkedIdentifiers.append(primaryAccountIdentifier)
        return true
    }
}

private final class StubPass: PKPass {
    private let stub: PKSecureElementPass?

    init(_ stub: PKSecureElementPass?) {
        self.stub = stub
        super.init()
    }

    override var secureElementPass: PKSecureElementPass? { stub }
}

private final class StubSecureElementPass: PKSecureElementPass {
    private let state: PKSecureElementPass.PassActivationState

    init(state: PKSecureElementPass.PassActivationState) {
        self.state = state
        super.init()
    }

    override var primaryAccountNumberSuffix: String { "1111" }
    override var primaryAccountIdentifier: String { "A" }
    override var passActivationState: PKSecureElementPass.PassActivationState { state }
}
