# Answering in time

Keep your extension under the 100 ms that Wallet allows.

## Overview

Wallet waits 100 ms for the status. After that, it does not offer your cards at all. Your own code and the framework share this time.

### What the framework does

- It reads the pass library once, and not at all when there is no usable card.
- It checks the Apple Watch only for cards already on the device, once per account, and stops at the first card that can be added.
- It starts no new Watch check 50 ms after Wallet's request. The remaining cards are then not counted for the Watch, and the log says so. The value for the iPhone or iPad is not affected.
- It reports an error in the log when it answers 100 ms or more after the request, at every log level except `off`.

A check that has started cannot be interrupted. The 50 ms left after the last start are for that check and for your own code.

### What you need to do

- Keep one ``ProvisioningStatusProvider`` as a property of your handler. Do not create one per call: the first pass library of a process takes the longest to create, and the provider creates it in advance.
- Read the card list from a local cache, never from the network.
- Read `DispatchTime.now()` first in `status(completion:)` and pass it as `requestedAt`, so that the 50 ms include your own work.
- Call ``ProvisioningStatusProvider/status(forLastDigits:requiresAuthentication:requestedAt:)`` first, and leave other work for later.

### Change the time budget

The 50 ms are an estimate, not a measurement with real cards. Change them when you create the provider:

```swift
let provider = ProvisioningStatusProvider(watchCheckBudget: .milliseconds(40))
```

A shorter budget lowers the risk of a late answer, and counts fewer cards for the Watch. Measure on devices before you change it.

### Measure on a device

The simulator has no payment passes, so only a device with real cards shows how long PassKit takes.

1. Create the provider with ``ProvisioningStatusProvider/LogLevel/debug``.
2. In Instruments, choose the Time Profiler template and record all processes. Open Wallet and start adding a card.
3. The Points of Interest track shows the intervals Status, Read passes and Watch check, under the subsystem `com.nihedmajdoub.IssuerProvisioning`. The device log gives the same durations, and the number of passes.

Repeat it after a restart of the device, when PassKit is the slowest. On a simulator without passes, each first PassKit call of a process took between 4 and 56 ms, and the next ones less than 1 ms. A device with several cards can be slower.
