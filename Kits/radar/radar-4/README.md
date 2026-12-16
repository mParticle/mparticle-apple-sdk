# mParticle Radar Kit

This is the [Radar](https://radar.com) integration for the [mParticle Apple SDK](https://github.com/mParticle/mparticle-apple-sdk), built against the [Radar iOS SDK 4.x](https://github.com/radarlabs/radar-sdk-ios).

## Installation

### Swift Package Manager

Add the Radar kit package dependency in Xcode or in your `Package.swift`.
Swift Package Manager resolves the `mParticle` SDK automatically as a transitive dependency, so you do not need a separate `.package` entry for `mparticle-apple-sdk`.

```swift
let mParticleVersion: Version = "9.0.0"

.package(
    url: "https://github.com/mparticle-integrations/mparticle-apple-integration-radar-4",
    .upToNextMajor(from: mParticleVersion)
),
```

Then add `mParticle-Radar` as a dependency of your target.

### CocoaPods

New releases retain podspecs but are no longer published to CocoaPods Trunk. Point your app's Podfile directly at the Git repositories for both the core SDK pods and the kit mirror, replacing the tag with the target release version:

```ruby
pod 'mParticle-Apple-SDK', :git => 'https://github.com/mParticle/mparticle-apple-sdk.git', :tag => 'v9.8.2'
pod 'mParticle-Apple-SDK-ObjC', :git => 'https://github.com/mParticle/mparticle-apple-sdk.git', :tag => 'v9.8.2'
pod 'mParticle-Apple-SDK-Swift', :git => 'https://github.com/mParticle/mparticle-apple-sdk.git', :tag => 'v9.8.2'
pod 'mParticle-Radar-4', :git => 'https://github.com/mparticle-integrations/mparticle-apple-integration-radar-4.git', :tag => 'v9.8.2'
```

## Verifying the Integration

After installing, rebuild and launch your app. With the mParticle log level set to Debug or higher, you should see the following in your Xcode console:

```bash
Included kits: { Radar }
```

## Opt-Out and Tracking Behavior

When mParticle opt-out is enabled (`setOptOut(true)`), the kit stops Radar tracking if automatic tracking (`runAutomatically`) is enabled or if the kit started tracking, and clears the `mParticleId` metadata and any Radar user ID set by the kit. Opting back in (`setOptOut(false)`) restarts automatic tracking only when `runAutomatically` is enabled and the kit passes mParticle's active and consent gates; opting back in does not restore tracking that the host app started directly on the Radar SDK.

## Platform Support

| Platform | Minimum Version |
| -------- | --------------- |
| iOS      | 15.0            |

## Documentation

- [mParticle Radar Integration Guide](https://docs.mparticle.com/integrations/radar/event/)
- [mParticle iOS SDK Documentation](https://docs.mparticle.com/developers/sdk/ios/)
- [Radar iOS SDK Documentation](https://radar.com/documentation/sdk/ios)

## Issues

Please report bugs and feature requests to the [mparticle-apple-sdk](https://github.com/mParticle/mparticle-apple-sdk/issues) repository. This mirror repository is not actively monitored for issues.

## License

[Apache License 2.0](http://www.apache.org/licenses/LICENSE-2.0)
