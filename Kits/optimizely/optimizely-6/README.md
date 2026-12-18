# mParticle Optimizely Kit (Optimizely Swift SDK 6.x)

This is the [Optimizely](https://www.optimizely.com) integration for the [mParticle Apple SDK](https://github.com/mParticle/mparticle-apple-sdk), built against the [Optimizely Swift SDK 6.x](https://github.com/optimizely/swift-sdk).

## Installation

> **Note:** Track 6 (`optimizely-6`) is **Swift Package Manager only** and drops CocoaPods support compared to track 5 (`optimizely-5`), because Optimizely Swift SDK 6.x is distributed exclusively via Swift Package Manager.

### Swift Package Manager

Add the Optimizely kit package dependency in Xcode or in your `Package.swift`:

```swift
.package(
    url: "https://github.com/mparticle-integrations/mparticle-apple-integration-optimizely-6",
    .upToNextMajor(from: "9.0.0")
),
```

Then add `mParticle-Optimizely` as a dependency of your target.

## Verifying the Integration

After installing, rebuild and launch your app. With the mParticle log level set to Debug or higher, you should see the following in your Xcode console:

```bash
Included kits: { Optimizely }
```

## Platform Support

| Platform | Minimum Version |
| -------- | --------------- |
| iOS      | 15.0            |
| tvOS     | 15.0            |

## Upgrading from Track 5

Compared to `optimizely-5`:

- **Distribution:** Swift Package Manager only; CocoaPods support is dropped.
- **Minimum platforms:** iOS 15.0 and tvOS 15.0.
- **Revenue rounding:** Purchase revenue is converted to integer cents using `NSDecimalNumber` with `NSRoundPlain` rounding instead of track 5's `floatValue * 100` truncation.
- **`Optimizely.Value` parsing:** Custom event `Optimizely.Value` parses the first flag value with the current locale's `NSNumberFormatterDecimalStyle` and falls back to an `en_US_POSIX` decimal formatter (`usesGroupingSeparator = NO`) only when the current-locale parse returns `nil` (track 5 used only the current-locale formatter, so values it rejected as `nil` were omitted).
- **Tracking error reporting:** `routeCommerceEvent:` and `routeEvent:` check the `BOOL` return value and `NSError` from `trackWithEventKey:userId:attributes:eventTags:error:`, increment `forwardCount` only when tracking succeeds, and return `MPKitReturnCodeFail` on error (track 5 ignored errors and always returned `MPKitReturnCodeSuccess`).
- **Client lifecycle:**
  - A configuration refresh (`setConfiguration:`) without a valid `projectId` clears the kit-managed `OptimizelyClient` and marks the kit stopped (manually configured clients set via `+setOptimizelyClient:` are preserved).
  - When a configuration refresh or launch supplies a different valid `projectId` (or recreates a cleared kit-managed client), the kit stops forwarding immediately so already-queued main-queue payloads for the old project cannot reach the new destination, then creates and starts a replacement kit-managed `OptimizelyClient` via `startWithCompletion:` (with bounded exponential backoff retries on transient startup errors) once queued main-queue deliveries drain, publishing the client and marking the kit started only after startup succeeds, and posting `mParticleKitDidBecomeActiveNotification` when eligible (host-injected clients set via `+setOptimizelyClient:` remain host-managed).
  - When a transient filter (such as consent, bracket, or `excludesAnonymousUsers`) makes `isKitActive:` return `NO`, `activateWithExperimentKey:customUserId:` and `providerKitInstance` return `nil`, while the shared `OptimizelyClient` and `started` state are kept intact so tracking resumes when the user becomes eligible again.
  - A queued `didFinishLaunchingWithConfiguration:` call on a kit instance superseded by a newer instance returns `MPKitReturnCodeUnavailable`.

## Documentation

- [mParticle Optimizely Integration Guide](https://docs.mparticle.com/integrations/optimizely/event/)
- [mParticle iOS SDK Documentation](https://docs.mparticle.com/developers/client-sdks/ios/)
- [Optimizely Swift SDK Documentation](https://docs.developers.optimizely.com/full-stack/docs/swift-sdk)

## Issues

Please report bugs and feature requests to the [mparticle-apple-sdk](https://github.com/mParticle/mparticle-apple-sdk/issues) repository. This mirror repository is not actively monitored for issues.

## License

[Apache License 2.0](http://www.apache.org/licenses/LICENSE-2.0)
