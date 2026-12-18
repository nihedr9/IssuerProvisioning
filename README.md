# IssuerProvisioning

A small iOS framework that helps card issuers answer `status(completion:)` in their Wallet extension (`PKIssuerProvisioningExtensionHandler`).

It compares the last digits of the issuer's cards with the passes already in Wallet, and returns a `PKIssuerProvisioningExtensionStatus` that says whether a card can be added to the iPhone or iPad, and to the Apple Watch.

The extension itself is not part of this project.

## Install

Your project needs an app target and a Wallet extension target.

### Swift Package Manager

In Xcode, choose File > Add Package Dependencies, enter the URL of this repository and choose version 1.0.0 or later. Add the `IssuerProvisioning` library to the extension target, and to the app target if the app calls it too. Xcode chooses how to link it.

### XCFramework or Xcode project

1. Drag `IssuerProvisioning.xcframework` (signed binary) or `IssuerProvisioning.xcodeproj` (sources) into your Xcode project.
2. In the **app** target, under General > Frameworks, Libraries, and Embedded Content, add the framework and choose **Embed & Sign**.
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

Requirements:

- iOS 15 or later. Developed with Xcode 27.3 beta 2.
- Swift only. The framework cannot be called from Objective-C.
- The binary needs the Xcode version it was built with, or a newer one.
- Apps that enable pointer authentication (`arm64e`) are supported.

## Documentation

The framework has DocC documentation: how to integrate it, how the status is decided, the 100 ms limit and troubleshooting. To read it:

- In Xcode, choose Product > Build Documentation.
- Each release contains it as a `.doccarchive`, which opens in Xcode.
- [docs.yml](.github/workflows/docs.yml) publishes it on GitHub Pages for each version tag. Enable it once in the repository: Settings > Pages > Source: GitHub Actions.
- `Scripts/build-documentation.sh` builds it on your Mac.

## Sample app

`Sample/IssuerSample.xcodeproj` is a small app that embeds the framework from its sources. Enter the last digits of some cards to see the status the framework returns.

1. Close `IssuerProvisioning.xcodeproj` if it is open. Xcode loads a project in one window at a time.
2. Open `Sample/IssuerSample.xcodeproj` and run it in a simulator. For a device, first choose your team under Signing & Capabilities.

The app has no Wallet extension, because an extension needs Apple's entitlement. Without the entitlement, PassKit shows no card to the app either: valid digits always count as a card to add, and the Watch is never checked. The other rules are covered by the [tests](#tests).

## If a card is missing or offered twice

The framework ignores entries it cannot use and says why in the device log. Open the Console app and filter by the subsystem `com.nihedmajdoub.IssuerProvisioning`. For example:

```
1 of 4 entries ignored: as long as a full card number. Pass only the last digits.
```

When Wallet is slow, the log can also say that some cards were not checked for the Apple Watch. See [The 100 ms limit](#the-100-ms-limit).

You choose how much is written when you create the provider, for example `ProvisioningStatusProvider(logLevel: .debug)`:

| Level | What it adds |
|---|---|
| `off` | Nothing is written |
| `error` (default) | Problems, such as an ignored entry |
| `info` | The answer to each call, and the time it took |
| `debug` | The number of passes the extension can see, and each Watch check |

If a card in Wallet is offered again and the `debug` level says `Passes this extension can see: 0`, check the entitlement and `associatedApplicationIdentifiers`. To see the levels `info` and `debug` in Console, choose Action > Include Info Messages and Action > Include Debug Messages. Start Console before you open Wallet, because iOS does not keep these messages.

## Privacy

The framework collects and stores no data and does not use the network. Its log messages contain counts, results and durations, never digits or identifiers. It includes a privacy manifest that says the same.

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
- **Input:** surrounding spaces are removed and duplicates are ignored. Empty values, values with anything other than 0 to 9, and values of 12 digits or more (a full card number) are ignored with a message in the log. Otherwise they would look like cards missing from Wallet.
- **Fewer than four digits:** the value is used, with a message in the log, because a leading zero may have been lost (`0123` stored as a number becomes `123`).
- **Matching is exact:** `51234` does not match `1234`. Apple says the suffix usually has four or five digits and varies by issuer.
- **Empty list or pass library unavailable:** nothing can be added.
- **Empty `primaryAccountIdentifier`:** the card is present on the iPhone and the Watch is not checked.

## Design

| Type | Role |
|---|---|
| `ProvisioningStatusProvider` | The public API, with its nested `LogLevel`. Builds the status |
| `StatusLog` | Writes the messages of the level chosen by the customer |
| `ValidatedLastDigits` | Cleans the input and describes what is wrong with it |
| `ProvisioningEvaluator` | The rules, without PassKit |
| `PassLibraryReading` | Internal protocol, replaced by a fake in the tests |
| `PassKitLibrary` | Calls `PKPassLibrary`, without any rule |

The API is synchronous because the PassKit calls it uses are synchronous. The provider is not `Sendable` because a `PKPassLibrary` instance must stay on a single thread.

PassKit is an internal import everywhere except in the file of the public API, which returns Apple's status type. A type of our own would hide PassKit completely, but customers would have to convert it, and they need PassKit anyway to subclass `PKIssuerProvisioningExtensionHandler`.

### Why a dynamic framework in an XCFramework

- **XCFramework:** Apple's format for distributing a binary. One bundle covers devices and simulators, and it can be signed.
- **Dynamic:** an issuer SDK tends to grow and serve the app, the Wallet extension and the login UI extension. They can then share the copy embedded in the app, without any change to the customer's embedding setup. The framework also keeps its own name in crash reports, and its own debug symbols.
- **The cost:** today only the Wallet extension calls the framework. For this use alone, a static framework would be smaller, would have nothing to load at launch, and could not crash because a customer forgot to embed it.

Customers who use the Swift package get a static link by default, because Xcode chooses it for them. Switching the XCFramework to static would not change the code or the public API, only how customers add the framework. If launch time became a problem, it could also be built as a mergeable library, so that each customer chooses whether to merge it into their own binary.

## The 100 ms limit

Almost all the time is spent in PassKit, so the framework limits the calls:

- the pass library is read once, and not at all without valid input;
- the Watch check runs once per account, only for present cards, and stops at the first `true`;
- no Watch check starts after 50 ms. The other 50 ms are for the check in progress and for the customer's own code.

When the 50 ms are used, the Watch value can be `false` although a card could be added, and the log says so. This is the better of two imperfect answers: after 100 ms, Wallet would not offer the issuer at all. The value for the iPhone or iPad is not affected.

The tests check these call counts, that the Watch checks stop in time, and that the completion handler is called within 100 ms with 100 cards in the worst case. That test keeps the fastest of five attempts, because a busy machine can pause it.

A second test uses a slow fake to confirm that the time check can fail.

These tests use a fake library, so they do **not** prove how fast PassKit answers on a real device. That needs a device with the entitlement and real cards. A PassKit call cannot be interrupted either, so a single slow call can still make the answer late.

## Tests

| Requirement | Test |
|---|---|
| No match: the card can be added | `mainRules`: "No card in Wallet", "Only unrelated passes in Wallet" |
| Match, not `deactivated`: the card is present | `activationStates`, one case per PassKit state |
| Present card: check the Watch with its `primaryAccountIdentifier` | `mainRules`: "Present, can be added to the Watch", "Present, cannot be added to the Watch" |
| iPhone and Watch values are separate | `mainRules`: "One absent, one present..." |
| Passes are read with the type `.secureElement` | `activationStates` |
| The customer chooses `requiresAuthentication` | Every scenario runs with `true` and `false` |
| Answer within 100 ms | `answersWithinWalletLimit`, `stopsWhenOutOfTime`, `detectsSlowAnswer`, `stopsAtFirstAddableCard` |
| Last digits are strings: `0123` is not `123` | `inputAndAvailability`: "The leading zero matters" |
| Log levels, and no digits in any message | `StatusLogTests` |
| Cases left open by the exercise | `specialPasses`, `inputAndAvailability`, `ValidatedLastDigitsTests` |

Open `IssuerProvisioning.xcodeproj` and press `Cmd+U` with an iOS 17 or later simulator, or run:

```bash
xcodebuild test -project IssuerProvisioning.xcodeproj -scheme IssuerProvisioning -destination 'platform=iOS Simulator,name=iPhone 17'
```

GitHub Actions runs the tests, rehearses the release, and builds the Swift package and the sample app on two major versions of Xcode, for every push to `main` and every pull request. See [ci.yml](.github/workflows/ci.yml).

## Versions

The current version is 1.0.0. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Version numbers follow [Semantic Versioning](https://semver.org):

- **Major:** a change that breaks the public API or changes the rules above.
- **Minor:** an addition that does not affect existing code.
- **Patch:** a bug fix.

## Release

1. Set `MARKETING_VERSION`, describe the version in `CHANGELOG.md`, commit, and tag the commit with the version number.
2. Run the script with your signing certificate:

```bash
Scripts/build-xcframework.sh --identity "<certificate name or SHA-1>"
```

3. Push the commit and the tag. Swift Package Manager finds the new version by its tag, and [docs.yml](.github/workflows/docs.yml) publishes its documentation.

The script runs the tests, builds for devices and simulators, checks the result, signs it, and writes the XCFramework, a ZIP with its SHA-256 checksum, and the documentation to `build/release/<version>`. It refuses a beta Xcode, uncommitted changes, a missing tag and a version that was already built.

Sign every version with the same team: Xcode stops a customer's build when the signer changes.

To try the script without releasing anything, use `--rehearsal`.
