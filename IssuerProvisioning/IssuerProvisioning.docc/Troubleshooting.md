# Troubleshooting

Find out why a card is missing or offered twice.

## Overview

The framework explains its answers in the device log. The messages never contain digits or identifiers.

1. Create your provider with the level you need, for example `ProvisioningStatusProvider(logLevel: .debug)`.
2. Open the Console app, select your device and filter by the subsystem `com.nihedmajdoub.IssuerProvisioning`.
3. For the levels `info` and `debug`, also choose Action > Include Info Messages and Action > Include Debug Messages. Start Console before you open Wallet, because iOS does not keep these messages.

### Log levels

| Level | What it adds |
|---|---|
| ``ProvisioningStatusProvider/LogLevel/off`` | Nothing is written. |
| ``ProvisioningStatusProvider/LogLevel/error`` (default) | Problems, such as an ignored entry or a late answer. |
| ``ProvisioningStatusProvider/LogLevel/info`` | The answer to each call, and the time it took. |
| ``ProvisioningStatusProvider/LogLevel/debug`` | The number of passes the extension can see, and each Watch check, with their durations. |

Every level except `off` also marks the steps of each request for Instruments. See <doc:AnsweringInTime>.

### Problems reported in the log

| Message contains | What to do |
|---|---|
| `only the digits 0 to 9 are accepted` | Remove empty entries, letters, dashes and masking characters such as `••••`. |
| `as long as a full card number` | Pass only the last digits. |
| `fewer than 4 digits` | Store the digits as strings, so that `0123` does not become `123`. The entry is still used. |
| `no pass library` | Nothing to fix: this device does not have Wallet. |
| `Out of time` | PassKit was slow, so some cards were not checked for the Apple Watch. See <doc:AnsweringInTime>. |
| `later than Wallet's limit` | Wallet probably ignored this answer. Compare the durations at the level `debug`, and see <doc:AnsweringInTime>. |

### Problems without a message

| Problem | Likely cause |
|---|---|
| A card already in Wallet is offered again | The extension cannot see the pass. With the level `debug`, the log then says `Passes this extension can see: 0`. Check the entitlement and the `associatedApplicationIdentifiers` of the pass. |
| Wallet never shows your app | The entitlement is missing, the extension answered too late, or no card can be added. See <doc:AnsweringInTime>. |
| Your app is missing from the Watch app | The card may not be on the iPhone yet. See <doc:HowTheStatusIsDecided>. |
| The extension crashes at launch with `Library not loaded` | The framework is not embedded in the app. See <doc:GettingStarted>. |
| The App Store refuses the upload with `Inconsistent arm64e support` | The app embeds the `arm64e` XCFramework but does not enable pointer authentication. Use the other XCFramework. See <doc:GettingStarted>. |
