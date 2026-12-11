# IssuerProvisioning

A small iOS framework that helps card issuers answer `status(completion:)` in their Wallet extension (`PKIssuerProvisioningExtensionHandler`).

It compares the last digits of the issuer's cards with the passes already in Wallet, and returns a `PKIssuerProvisioningExtensionStatus` that says whether a card can be added to the iPhone or iPad, and to the Apple Watch.

The extension itself is not part of this project.

## Install

Your project needs an app target and a Wallet extension target.

1. Drag `IssuerProvisioning.xcodeproj` into your Xcode project or workspace.
2. In the **app** target, under General > Frameworks, Libraries, and Embedded Content, add `IssuerProvisioning.framework` and choose **Embed & Sign**.
3. In the **extension** target, add the same framework and choose **Do Not Embed**. The extension uses the copy embedded in the app.

## Use

```swift
import IssuerProvisioning
import PassKit

final class IssuerExtensionHandler: PKIssuerProvisioningExtensionHandler {
    private let provider = ProvisioningStatusProvider()

    override func status(completion: @escaping (PKIssuerProvisioningExtensionStatus) -> Void) {
        let lastDigits = ["1234", "5678"] // read from your local cache
        completion(provider.status(forLastDigits: lastDigits, requiresAuthentication: true))
    }
}
```

Before you integrate:

- Keep one provider as a property of the handler, as above. Do not create one per call.
- Read the card list from a local cache, for example an App Group. Your own code shares Wallet's 100 ms limit.
- Choose `requiresAuthentication` for each call. When it is `true`, Apple requires your app to also provide a login UI extension (`PKIssuerProvisioningExtensionAuthorizationProviding`).
- The extension needs the Wallet capability and Apple's provisioning entitlement.
- The extension's App ID must be listed in the `associatedApplicationIdentifiers` of your passes. Without it, PassKit hides your existing cards and the framework reports them as available to add. The framework cannot detect this.

Requirements: iOS 15 or later, Swift 6. Developed with Xcode 27.3 beta 2.

## Rules

Each value is true when **at least one** card makes it true.

| Card | iPhone / iPad | Apple Watch |
|---|---|---|
| No matching pass | Can be added | Not checked |
| Matching pass, any state except `deactivated` | Already present | Result of `canAddSecureElementPass` |
| Only `deactivated` matching passes | Can be added | Not checked |

`requiresAuthentication` is returned exactly as the customer sets it.

## Why a card missing from the iPhone does not count for the Watch

Suppose the user has one card, which is not on the iPhone. The framework returns:

- `passEntriesAvailable = true`
- `remotePassEntriesAvailable = false`

This does not mean the Watch already has the card. It means the framework has no basis to say the card can be added there.

**Why**

1. The exercise starts the Watch check from a matching pass on the iPhone.
2. The check needs the `primaryAccountIdentifier` of that pass. The customer only provides the last digits, so without a pass there is nothing to ask PassKit about.
3. `canAddSecureElementPass` answers for the current device **or** an attached one. It is only a Watch answer when the card is already on the iPhone, because then `true` can only come from the other device.

**Consequence**

Apple's guide says iOS uses `remotePassEntriesAvailable` when the user adds a card from the Watch app. A user with no card on the iPhone may therefore not see the issuer there until one card is added to the iPhone.

**Alternative**

[Apple's guide](https://applepaydemo.apple.com/in-app-provisioning-extensions) uses another method: it compares the cards with `remoteSecureElementPasses` and checks that a Watch is paired with `WCSession`. It covers this case, but it is different from the logic requested here and adds work inside the 100 ms. I would discuss it with the team before changing the rule.

## Assumptions

The exercise leaves these cases open:

- **Deactivated pass:** the card can be added again, because PassKit cannot reactivate such a pass.
- **Several passes with the same digits:** one active pass is enough for the card to be present. The Watch value is true if any of the active passes can be added.
- **Two cards with the same digits:** they cannot be told apart with this input, so they count as one.
- **Input:** surrounding spaces are removed. Duplicates, empty values and values with anything other than 0 to 9 are ignored.
- **Matching is exact:** `51234` does not match `1234`. Apple says the suffix usually has four or five digits and varies by issuer.
- **Empty list or pass library unavailable:** nothing can be added.
- **Empty `primaryAccountIdentifier`:** the card is present on the iPhone and the Watch is not checked.

## Design

| Type | Role |
|---|---|
| `ProvisioningStatusProvider` | The only public type. Cleans the input and builds the status |
| `ProvisioningEvaluator` | The rules, without PassKit |
| `PassLibraryReading` | Internal protocol, replaced by a fake in the tests |
| `PassKitLibrary` | Calls `PKPassLibrary`, without any rule |

The API is synchronous because the PassKit calls it uses are synchronous. The provider is not `Sendable` because a `PKPassLibrary` instance must stay on a single thread.

## The 100 ms limit

Almost all the time is spent in PassKit, so the framework limits the calls:

- the pass library is read once, and not at all without valid input;
- the Watch check runs once per account, only for present cards, and stops at the first `true`.

The tests check these call counts, and that the completion handler is called within 100 ms with 100 cards in the worst case.

A second test uses a slow fake to confirm that the time check can fail.

These tests use a fake library, so they do **not** prove how fast PassKit answers on a real device. That needs a device with the entitlement and real cards. There is no timeout, because PassKit calls cannot be cancelled. If measurements showed slow Watch checks, the next step would be to stop checking once a time budget is used.

## Tests

| Requirement | Test |
|---|---|
| No match: the card can be added | `mainRules`: "No card in Wallet", "Only unrelated passes in Wallet" |
| Match, not `deactivated`: the card is present | `activationStates`, one case per PassKit state |
| Present card: check the Watch with its `primaryAccountIdentifier` | `mainRules`: "Present, can be added to the Watch", "Present, cannot be added to the Watch" |
| iPhone and Watch values are separate | `mainRules`: "One absent, one present..." |
| Passes are read with the type `.secureElement` | `activationStates` |
| The customer chooses `requiresAuthentication` | Every scenario runs with `true` and `false` |
| Answer within 100 ms | `answersWithinWalletLimit`, `detectsSlowAnswer`, `stopsAtFirstAddableCard` |
| Cases left open by the exercise | `specialPasses`, `inputAndAvailability` |

Open `IssuerProvisioning.xcodeproj` and press `Cmd+U` with an iOS 17 or later simulator, or run:

```bash
xcodebuild test -project IssuerProvisioning.xcodeproj -scheme IssuerProvisioning -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Versions

The current version is 1.0.0. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Version numbers follow [Semantic Versioning](https://semver.org):

- **Major:** a change that breaks the public API or changes the rules above.
- **Minor:** an addition that does not affect existing code.
- **Patch:** a bug fix.
