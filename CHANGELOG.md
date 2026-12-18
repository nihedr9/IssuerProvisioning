# Changelog

Versions follow [Semantic Versioning](https://semver.org).

## 1.0.0 - 2026-12-18

First version.

- `ProvisioningStatusProvider` returns a `ProvisioningStatus` from the last digits of the issuer's cards. It is a `Sendable` value, and its `extensionStatus` is the `PKIssuerProvisioningExtensionStatus` that Wallet expects.
- Separate answers for the iPhone or iPad, and for the Apple Watch.
- Entries that cannot be used, such as a full card number, are ignored and reported in the device log without their digits.
- No Apple Watch check starts 50 ms after Wallet's request, to protect Wallet's 100 ms limit. The customer can give the time of the request and change the 50 ms.
- An answer later than 100 ms is reported in the device log.
- The customer chooses how much is written to the device log: `off`, `error`, `info` or `debug`. The steps of each request appear in Instruments.
- The provider can be called from any thread, and uses each pass library on a single thread, as Apple requires.
- The customer can give the provider their own pass library, to test their extension.
- Swift package.
- DocC documentation.
- Privacy manifest: no data collected, no tracking.
- iOS 15 or later. Can be used in app extensions.
- Two signed XCFrameworks: `arm64` for most apps, and `arm64e` for apps that enable pointer authentication. Built with Xcode 27.3.
