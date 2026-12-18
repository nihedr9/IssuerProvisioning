# Getting started

Add the framework to your project and answer Wallet from your extension.

## Overview

Your project needs an app target and a Wallet extension target. The extension calls the framework, and the app carries it.

### Add the framework

With Swift Package Manager, choose File > Add Package Dependencies in Xcode and enter the URL of the framework's repository. Add the `IssuerProvisioning` library to the extension target, and to the app target if the app calls it too.

Otherwise, download the signed XCFramework from the release page of the repository:

- `IssuerProvisioning-<version>.xcframework.zip` for most apps.
- `IssuerProvisioning-arm64e-<version>.xcframework.zip` only if your app enables pointer authentication (`arm64e`). The App Store can refuse an `arm64e` framework in an app that does not have `arm64e` itself.

Check the download with `shasum -a 256 -c SHA256SUMS`, then:

1. Drag the XCFramework into your Xcode project. You can also drag `IssuerProvisioning.xcodeproj` to build it from its sources; if your app enables pointer authentication, then also set `ENABLE_POINTER_AUTHENTICATION` to `YES` for the framework target.
2. In the **app** target, under General > Frameworks, Libraries, and Embedded Content, add the framework and choose **Embed & Sign**.
3. In the **extension** target, add the same framework and choose **Do Not Embed**. The extension uses the copy embedded in the app.

### Answer Wallet

Create one ``ProvisioningStatusProvider`` with your handler, and call it when Wallet asks for the status:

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

Reading the time first lets the framework count your own work in the time Wallet allows. See <doc:AnsweringInTime>.

If your target isolates its types to the main actor by default (the build setting Default Actor Isolation is `MainActor`), Xcode reports that `status(completion:)` has a different actor isolation from the method it overrides. Declare the class as `nonisolated final class`.

The provider can be called from any thread, including several at once.

### See what the framework does

While you integrate, ask for every message:

```swift
private let provider = ProvisioningStatusProvider(logLevel: .debug)
```

By default, the framework only reports problems. See <doc:Troubleshooting>.

### Prepare the card list

- Save the last digits from your app, for example in an App Group, each time the user's cards change. The extension has no time to ask your server.
- Keep the digits as strings. Stored as a number, `0123` becomes `123` and no longer matches the card.
- Send only the last digits, in the same format as the `primaryAccountNumberSuffix` of your passes. This is usually four or five digits. Never send a full card number.

### Decide whether the user must log in

You choose `requiresAuthentication` for each call, and the framework copies it to the status without any change.

> Important: When it is `true`, Apple requires your app to also provide a login UI extension that adopts [`PKIssuerProvisioningExtensionAuthorizationProviding`](https://developer.apple.com/documentation/passkit/pkissuerprovisioningextensionauthorizationproviding).

### Let your extension see your passes

List the App ID of your extension in the `associatedApplicationIdentifiers` of your passes. Without it, PassKit hides your existing cards from the extension, and the framework reports them as available to add. The framework cannot detect this.

### Test it

- In your unit tests, give the provider passes of your own. See <doc:TestingYourExtension>.
- The sample app in `Sample/IssuerSample.xcodeproj`, next to the sources, shows the status for the digits you enter. Without Apple's entitlement, PassKit shows it no card, so valid digits always count as a card to add.
