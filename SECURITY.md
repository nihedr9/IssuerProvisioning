# Security

## Supported versions

Security fixes are released for the latest minor version of the current major version, 1.x.

## Report a vulnerability

Do not open a public issue. Report it privately on GitHub: open the **Security** tab of this repository and choose **Report a vulnerability**.

Describe the problem, the affected versions and how to reproduce it.

The owner must enable private vulnerability reporting once, in the security settings of the repository.

## What the framework handles

The framework receives the last digits of the issuer's cards, never full card numbers. It stores nothing, does not use the network, and never writes digits or account identifiers to the device log. See the privacy manifest, `IssuerProvisioning/PrivacyInfo.xcprivacy`.
