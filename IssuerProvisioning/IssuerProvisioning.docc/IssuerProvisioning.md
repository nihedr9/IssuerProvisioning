# ``IssuerProvisioning``

Tell Wallet whether your users have cards to add to their iPhone, iPad or Apple Watch.

## Overview

Before Wallet offers your app as a source of cards, it asks your Wallet extension one question: are there cards to add? Your extension answers with a [`PKIssuerProvisioningExtensionStatus`](https://developer.apple.com/documentation/passkit/pkissuerprovisioningextensionstatus).

This framework prepares that answer. You give it the last digits of the user's cards. It compares them with the passes already in Wallet and returns a ``ProvisioningStatus``, whose ``ProvisioningStatus/extensionStatus`` is the type that Wallet expects.

```swift
let provider = ProvisioningStatusProvider()
let status = provider.status(forLastDigits: ["1234", "5678"], requiresAuthentication: true)
```

The framework only answers this first question. Your extension still lists the cards and provides the data to add them.

### Requirements

- iOS 15 or later, on iPhone and iPad.
- Swift. The framework cannot be called from Objective-C.
- For the XCFramework, the Xcode version it was built with, or a newer one. Each release says which version it was built with.
- For apps that enable pointer authentication (`arm64e`), the separate `arm64e` XCFramework.
- In your extension, the Wallet capability and Apple's provisioning entitlement.

### Privacy

The framework collects and stores no data and does not use the network. Its log messages contain counts, results and durations, never digits or identifiers. It includes a privacy manifest that says the same.

## Topics

### Essentials

- <doc:GettingStarted>
- ``ProvisioningStatusProvider``
- ``ProvisioningStatus``

### Understanding the answer

- <doc:HowTheStatusIsDecided>
- <doc:AnsweringInTime>

### Testing and solving problems

- <doc:TestingYourExtension>
- <doc:Troubleshooting>
