# How the status is decided

Understand when a card counts as available for the iPhone, the iPad or the Apple Watch.

## Overview

The status has one value for the current device and one for the Apple Watch. Each is `true` when **at least one** card makes it true.

| Card | `passEntriesAvailable` (iPhone, iPad) | `remotePassEntriesAvailable` (Apple Watch) |
|---|---|---|
| No matching pass | Can be added | Not checked |
| Matching pass, any state except `deactivated` | Already present | Result of `canAddSecureElementPass` |
| Only `deactivated` matching passes | Can be added | Not checked |

A card that is not checked does not count. If no card can be used, or if the pass library is not available, both values are `false`.

### What counts as a match

The digits must be exactly the same as the `primaryAccountNumberSuffix` of a pass: `51234` does not match `1234`.

- Spaces around the digits are removed, and duplicates are ignored.
- An entry is ignored when it is empty, contains anything other than 0 to 9, or has 12 digits or more.
- Two cards with the same last digits cannot be told apart, so they count as one.

### Cards missing from the iPhone

When a card is not on the iPhone, the framework does not say whether it can be added to the Watch. The Watch check needs the `primaryAccountIdentifier` of a pass, and there is no pass to read it from.

A user with no card on the iPhone may therefore not see your app in the Watch app, until one card is added to the iPhone.

### Deactivated passes

A `deactivated` pass counts as missing, because PassKit cannot reactivate it. The user can add the card again.
