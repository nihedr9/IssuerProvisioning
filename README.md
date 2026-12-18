# IssuerProvisioning

A small iOS framework that helps card issuers answer `status(completion:)` in their Wallet extension (`PKIssuerProvisioningExtensionHandler`).

It compares the last digits of the issuer's cards with the passes already in Wallet, and returns a `ProvisioningStatus` that says whether a card can be added to the iPhone or iPad, and to the Apple Watch. Its `extensionStatus` is the `PKIssuerProvisioningExtensionStatus` that Wallet expects.

The extension itself is not part of this project.

## Use

```swift
import IssuerProvisioning
import PassKit

final class IssuerExtensionHandler: PKIssuerProvisioningExtensionHandler {
    private let provider = ProvisioningStatusProvider()

    override func status(completion: @escaping (PKIssuerProvisioningExtensionStatus) -> Void) {
        let requestedAt = DispatchTime.now()
        let lastDigits = ["1234", "5678"] // Read these from your local cache.
        let status = provider.status(
            forLastDigits: lastDigits,
            requiresAuthentication: true,
            requestedAt: requestedAt
        )
        completion(status.extensionStatus)
    }
}
```

If your target isolates its types to the main actor by default, declare the class as `nonisolated final class`. The tests compile both versions.

Add the framework with Swift Package Manager, or download the signed XCFramework from the release page. [Getting Started](IssuerProvisioning/IssuerProvisioning.docc/GettingStarted.md) explains how to embed it, prepare the card list and choose `requiresAuthentication`.

Requirements:

- iOS 15 or later, on iPhone and iPad. Swift only.
- For the XCFramework, the Xcode version it was built with, or a newer one. Releases are built with Xcode 27.3.
- Apps that enable pointer authentication (`arm64e`) use the separate `arm64e` XCFramework.

## Documentation

The DocC documentation is the reference for customers:

- [Getting Started](IssuerProvisioning/IssuerProvisioning.docc/GettingStarted.md)
- [How the status is decided](IssuerProvisioning/IssuerProvisioning.docc/HowTheStatusIsDecided.md)
- [Answering in time](IssuerProvisioning/IssuerProvisioning.docc/AnsweringInTime.md)
- [Testing your extension](IssuerProvisioning/IssuerProvisioning.docc/TestingYourExtension.md)
- [Troubleshooting](IssuerProvisioning/IssuerProvisioning.docc/Troubleshooting.md), with the log messages

To read it with its links, choose Product > Build Documentation in Xcode, or open the `.doccarchive` of a release. [docs.yml](.github/workflows/docs.yml) publishes it on GitHub Pages for each version tag, once the repository enables it as the workflow explains. `Scripts/build-documentation.sh` builds it on a Mac.

## Sample app

`Sample/IssuerSample.xcodeproj` is a small SwiftUI app for iOS 17 or later that embeds the framework from its sources. Enter the last digits of some cards to see the status the framework returns.

1. Close `IssuerProvisioning.xcodeproj` if it is open. Xcode loads a project in one window at a time.
2. Open `Sample/IssuerSample.xcodeproj` and run it in a simulator. For a device, first choose your team under Signing & Capabilities.

The app has no Wallet extension, because an extension needs Apple's entitlement. Without the entitlement, PassKit shows no card to the app either: valid digits always count as a card to add, and the Watch is never checked. The other rules are covered by the [tests](#tests). The app calls the framework away from the main thread, as the system does in an extension.

## Design

| Type | Role |
|---|---|
| `ProvisioningStatusProvider` | The entry point, with its nested `LogLevel`. Builds the status |
| `ProvisioningStatus` | The answer, as a value. `extensionStatus` gives Apple's type |
| `StatusLog`, `StatusEvent` | Write the events of the level chosen by the customer, and mark each step for Instruments |
| `ValidatedLastDigits` | Cleans the input and counts what is wrong with it |
| `ProvisioningEvaluator` | The rules, without PassKit |
| `PassLibraryReading` | Internal protocol, replaced by a fake in the tests |
| `PassKitLibrary` | Calls `PKPassLibrary`, without any rule |

**Synchronous.** The PassKit calls the framework uses are synchronous, and Wallet's handler is a completion handler. An `async` API would add a hop for nothing.

**Threads.** Apple's documentation says a `PKPassLibrary` is not thread-safe and must be used on a single thread. The provider creates one for each request, on the thread of the request, and drops it at the end. Creating one takes about 0.3 ms once the process has created its first, which the provider does when it is created. Its other properties are constant, so the provider is `Sendable` without a lock, and can serve several requests at once.

**Our own status type.** `status(...)` returns `ProvisioningStatus`, a `Sendable` and `Equatable` value. Apple's `PKIssuerProvisioningExtensionStatus` is a mutable class that is neither: it cannot safely cross threads or tasks, and two statuses with the same values are not equal. The extension turns the value into Apple's type with `extensionStatus`, so apps and tests use the answer without PassKit, as the sample app does. PassKit stays in the public API only for `extensionStatus` and for the pass library of the initializer, and is an internal import everywhere else.

**Testable by customers.** The initializer accepts the pass library to use, so a bank can test its handler with its own passes. See [Testing your extension](IssuerProvisioning/IssuerProvisioning.docc/TestingYourExtension.md).

**Log events.** The framework logs a closed set of events whose values are counts, durations and booleans. No event can carry text, so card data cannot reach the log, even through a future message. The messages are therefore public in the log.

### Why a dynamic framework in an XCFramework

- **XCFramework:** Apple's format for distributing a binary. One bundle covers devices and simulators, and it can be signed.
- **Dynamic:** an issuer SDK tends to grow and serve the app, the Wallet extension and the login UI extension. They can then share the copy embedded in the app, without any change to the customer's embedding setup. The framework also keeps its own name in crash reports, and its own debug symbols.
- **The cost:** today only the Wallet extension calls the framework. For this use alone, a static framework would be smaller, would have nothing to load at launch, and could not crash because a customer forgot to embed it.

Customers who use the Swift package get a static link by default, because Xcode chooses it for them. Switching the XCFramework to static would not change the code or the public API, only how customers add the framework. If launch time became a problem, it could also be built as a mergeable library, so that each customer chooses whether to merge it into their own binary.

### Why two XCFrameworks

Apps that enable pointer authentication need an `arm64e` slice in every framework they embed. But since Xcode 26, App Store validation reportedly refuses the opposite: an `arm64e` slice in a framework embedded in an app that has none, which is most apps. Sentry made the same split in its version 8.55.0. The default XCFramework is therefore `arm64` only, and a second one adds `arm64e`. No App Store upload has tested either yet.

## Why a card missing from the iPhone does not count for the Watch

Suppose the user has one card, which is not on the iPhone. The framework returns:

- `passEntriesAvailable = true`
- `remotePassEntriesAvailable = false`

This does not mean the Watch already has the card. It means the framework has no basis to say the card can be added there.

**Why**

1. The exercise starts the Watch check from a matching pass on the iPhone.
2. The check needs the `primaryAccountIdentifier` of that pass. The customer only provides the last digits, so without a pass there is nothing to ask PassKit about.
3. `canAddSecureElementPass` answers for the current device **or** an attached one. PassKit's header says so for `canAddPaymentPassWithPrimaryAccountIdentifier:`, the method it replaces. It is only a Watch answer when the card is already on the iPhone, because then `true` can only come from the other device.

**Consequence**

Apple's guide says iOS uses `remotePassEntriesAvailable` when the user adds a card from the Watch app. A user with no card on the iPhone may therefore not see the issuer there until one card is added to the iPhone.

**Alternative**

[Apple's guide](https://applepaydemo.apple.com/in-app-provisioning-extensions) uses another method: it compares the cards with `remoteSecureElementPasses` and checks that an Apple Watch is paired. It covers this case, but it is different from the logic requested here and adds work inside the 100 ms. I would discuss it with the team before changing the rule.

## Assumptions

The exercise leaves these cases open. [How the status is decided](IssuerProvisioning/IssuerProvisioning.docc/HowTheStatusIsDecided.md) gives the resulting rules.

- **Deactivated pass:** the card can be added again, because PassKit cannot reactivate such a pass.
- **Several passes with the same digits:** one active pass is enough for the card to be present. The Watch value is true if any of the active passes can be added.
- **Two cards with the same digits:** they cannot be told apart with this input, so they count as one.
- **Input:** surrounding spaces are removed and duplicates are ignored. Empty values, values with anything other than 0 to 9, and values of 12 digits or more (a full card number) are ignored with a message in the log. Otherwise they would look like cards missing from Wallet.
- **Fewer than four digits:** the value is used, with a message in the log, because a leading zero may have been lost (`0123` stored as a number becomes `123`).
- **Matching is exact:** `51234` does not match `1234`. Apple says the suffix usually has four or five digits and varies by issuer.
- **Empty list or pass library unavailable:** nothing can be added.
- **Empty `primaryAccountIdentifier`:** the card is present on the iPhone and the Watch is not checked.

## The 100 ms limit

Almost all the time is spent in PassKit, so the framework limits the calls:

- the pass library is read once, and not at all without valid input;
- the Watch check runs once per account, only for present cards, and stops at the first `true`;
- no Watch check starts 50 ms after Wallet's request. The other 50 ms are for the check in progress and for the customer's own code.

The 50 ms count from the time the customer passes as `requestedAt`, so they include the customer's own work. Customers can change them, and the log reports an error when an answer comes 100 ms or more after the request.

When the 50 ms are used, the Watch value can be `false` although a card could be added, and the log says so. This is the better of two imperfect answers: after 100 ms, Wallet would not offer the issuer at all. The value for the iPhone or iPad is not affected.

The tests check these call counts, the time budget, and that the completion handler is called within 100 ms with 100 cards in the worst case, with a fake library. Another test times real PassKit on a simulator. On a simulator without passes, each first PassKit call of a process took between 4 and 56 ms, and the next ones less than 1 ms.

Only a device with the entitlement and real cards shows how long PassKit takes there. [Answering in time](IssuerProvisioning/IssuerProvisioning.docc/AnsweringInTime.md) explains how to measure it with Instruments.

## Tests

There are two test targets:

- `IssuerProvisioningTests` checks the rules with a fake pass library, through internal types.
- `IssuerProvisioningPublicAPITests` uses only the public API, as a customer does: PassKit subclasses, real PassKit on the simulator, the device log, the thread rule and the documented handler. It isolates its types to the main actor by default, like many new projects.

| Requirement | Test |
|---|---|
| No match: the card can be added | `mainRules`: "No card in Wallet", "Only unrelated passes in Wallet" |
| Match, not `deactivated`: the card is present | `activationStates`, one case per PassKit state |
| Present card: check the Watch with its `primaryAccountIdentifier` | `mainRules`: "Present, can be added to the Watch", "Present, cannot be added to the Watch" |
| iPhone and Watch values are separate | `mainRules`: "One absent, one present..." |
| Passes are read with the type `.secureElement` | `activationStates` |
| The customer chooses `requiresAuthentication` | Every scenario runs with `true` and `false` |
| Answer within 100 ms | `PerformanceTests`, `realPassKitTime` |
| Last digits are strings: `0123` is not `123` | `inputAndAvailability`: "The leading zero matters" |
| Log levels, and no digits in any message | `StatusLogTests`, `deviceLog` |
| One pass library per request and thread | `oneLibraryPerRequest` |
| Cases left open by the exercise | `specialPasses`, `inputAndAvailability`, `ValidatedLastDigitsTests` |

Open `IssuerProvisioning.xcodeproj` and press `Cmd+U` with an iOS simulator, or run:

```bash
xcodebuild test -project IssuerProvisioning.xcodeproj -scheme IssuerProvisioning -destination "$(Scripts/simulator.sh)"
```

`Scripts/test-package.sh` runs the same tests through the Swift package.

GitHub Actions runs [ci.yml](.github/workflows/ci.yml) for every push to `main` and every pull request, with Xcode 27.3, the version releases are built with. It runs the tests in Debug and in Release, on the newest and the oldest simulator of the runner, through the project and the package. It also rehearses the release and builds the sample app. When a run fails, its logs are attached to it.

The tests target iOS 15, but the runners only have recent simulators. Before a release, run them once on the oldest iOS you can install.

## Versions

The current version is 1.0.0. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Version numbers follow [Semantic Versioning](https://semver.org):

- **Major:** a change that breaks the public API or changes the rules above.
- **Minor:** an addition that does not affect existing code.
- **Patch:** a bug fix.

## Release

1. Set `MARKETING_VERSION`, describe the version in `CHANGELOG.md`, commit and push.
2. Wait for CI to pass on this commit.
3. Tag the commit with the version number, for example `git tag -a 1.0.0 -m 1.0.0`. With a signing key, use `git tag -s` so that customers can check who released it.
4. Select Xcode 27.3 with `xcode-select`, and run the script with your signing certificate:

```bash
Scripts/build-xcframework.sh --identity "<certificate name or SHA-1>"
```

5. Push the tag. Swift Package Manager finds the new version by its tag, and [docs.yml](.github/workflows/docs.yml) publishes its documentation.
6. Create the release page with the files the script wrote:

```bash
gh release create 1.0.0 --verify-tag --notes "See CHANGELOG.md" build/release/1.0.0/*.zip build/release/1.0.0/SHA256SUMS
```

The script refuses to release when CI has not passed on the commit, when the commit has no tag or uncommitted changes, with a beta Xcode or another version than Xcode 27.3, and when the version was already built. It runs the tests in Debug and in Release, builds both XCFrameworks and the documentation, checks their content, signs them and writes them to `build/release/<version>` with their SHA-256 checksums.

Sign every version with the same team: Xcode stops a customer's build when the signer changes.

To try the script without releasing anything, use `--rehearsal`. Its logs are kept in `build/logs`.

## License

The code may be read, built and tested to evaluate this technical test, and for nothing else. See [LICENSE](LICENSE). To report a vulnerability, see [SECURITY.md](SECURITY.md).
