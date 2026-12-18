# Testing your extension

Check your handler's answers with your own passes, without Apple's entitlement or a device.

## Overview

The provider reads Wallet through a `PKPassLibrary`. In your tests, give it a subclass that returns passes you create, and the framework applies its real rules to them.

### Create passes

Subclass `PKPassLibrary`, `PKPass` and `PKSecureElementPass`, and return your own values:

```swift
import PassKit

final class StubPassLibrary: PKPassLibrary {
    override func passes(of passType: PKPassType) -> [PKPass] {
        [StubPass(suffix: "1234", identifier: "account-1")]
    }

    override func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {
        false // The card is already on the Apple Watch.
    }
}

final class StubPass: PKPass {
    private let pass: StubSecureElementPass

    init(suffix: String, identifier: String) {
        pass = StubSecureElementPass(suffix: suffix, identifier: identifier)
        super.init()
    }

    override var secureElementPass: PKSecureElementPass? { pass }
}

final class StubSecureElementPass: PKSecureElementPass {
    private let suffix: String
    private let identifier: String

    init(suffix: String, identifier: String) {
        self.suffix = suffix
        self.identifier = identifier
        super.init()
    }

    override var primaryAccountNumberSuffix: String { suffix }
    override var primaryAccountIdentifier: String { identifier }
    override var passActivationState: PKSecureElementPass.PassActivationState { .activated }
}
```

To simulate a device without Wallet, also override the class method `isPassLibraryAvailable()` and return `false`.

If your test target isolates its types to the main actor by default, declare these classes `nonisolated`, because PassKit's classes are not isolated.

### Give them to the provider

The provider creates a pass library for each request, because Apple requires each one to stay on a single thread. Give it a closure that creates yours:

```swift
let provider = ProvisioningStatusProvider(passLibrary: { StubPassLibrary() })

let status = provider.status(forLastDigits: ["1234", "5678"], requiresAuthentication: true)
```

Here `1234` is on the device, and `5678` is not, so `passEntriesAvailable` is `true`. The only matching pass cannot be added to the Watch, so `remotePassEntriesAvailable` is `false`.

The closure can return the same instance each time, if your test makes one request at a time.

### Compare the answer

The status is a value, so compare it whole:

```swift
#expect(status == ProvisioningStatus(
    passEntriesAvailable: true,
    remotePassEntriesAvailable: false,
    requiresAuthentication: true
))
```

### Test your handler

To test your own `status(completion:)`, give the provider to your handler instead of creating it there, then call the method as Wallet does. Your handler gives Apple's `PKIssuerProvisioningExtensionStatus`, which does not compare its values, so check each property:

```swift
var received: PKIssuerProvisioningExtensionStatus?
handler.status { received = $0 }
#expect(received?.passEntriesAvailable == true)
```
