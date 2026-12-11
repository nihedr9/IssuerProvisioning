# Changelog

Versions follow [Semantic Versioning](https://semver.org).

## 1.0.0 - 2026-12-11

First version.

- `ProvisioningStatusProvider` returns the status of a Wallet extension from the last digits of the issuer's cards.
- Separate answers for the iPhone or iPad, and for the Apple Watch.
- Entries that cannot be used, such as a full card number, are ignored and reported in the device log without their digits.
- Privacy manifest: no data collected, no tracking.
- iOS 15 or later. Can be used in app extensions, and in apps that enable pointer authentication (`arm64e`).
