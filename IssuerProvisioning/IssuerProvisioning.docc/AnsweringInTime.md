# Answering in time

Keep your extension under the 100 ms that Wallet allows.

## Overview

Wallet waits 100 ms for the status. After that, it does not offer your cards at all. Your own code and the framework share this time.

### What the framework does

- It reads the pass library once, and not at all when there is no usable card.
- It checks the Apple Watch only for cards already on the device, once per account, and stops at the first card that can be added.
- It starts no new Watch check after 50 ms. The remaining cards are then not counted for the Watch, and the log says so. The value for the iPhone or iPad is not affected.

### What you need to do

- Keep one ``ProvisioningStatusProvider`` as a property of your handler. Do not create one per call.
- Read the card list from a local cache, never from the network.
- Call ``ProvisioningStatusProvider/status(forLastDigits:requiresAuthentication:)`` first, and leave other work for later.

### What nobody can control

A PassKit call cannot be interrupted, so a single slow call can still make the answer late. Measure your extension on a real device with several cards. The simulator has no payment passes.
