# mParticle Firebase Kit (Firebase SDK 13.x)

This kit integrates [Firebase Analytics](https://firebase.google.com/docs/analytics) with the [mParticle Apple SDK](https://github.com/mParticle/mparticle-apple-sdk). It targets Firebase SDK major version 13.x.

## Installation

### Swift Package Manager

Add the `mParticle-Firebase` product from this package to your Xcode project or `Package.swift`:

```swift
.package(url: "https://github.com/mparticle-integrations/mparticle-apple-integration-google-analytics-firebase-13", .upToNextMajor(from: "9.0.0"))
```

Then add `mParticle-Firebase` as a dependency of your target.

Configure Firebase (`FirebaseApp.configure()` in Swift or `[FIRApp configure]` in Objective-C) before starting mParticle. An enabled Firebase kit checks `[FIRApp defaultApp]` during launch and fails to start if Firebase has not been configured.

## Upgrading from Firebase 12

Starting with the Firebase 13 kit, the kit persists the names of user properties it forwards to Firebase so it can clear properties belonging only to a previous user on account switch or logout, including across app relaunches. Earlier Firebase 12 kit releases did not record forwarded property names. On an existing installation upgraded from Firebase 12, any user property written solely for a prior account under Firebase 12 that Firebase 13 never forwards is not tracked and will not be automatically cleared on account switch or logout; persisted cleanup covers properties forwarded by Firebase 13.

## Verifying the Integration

After installing, rebuild and launch your app. With the mParticle log level set to Debug or higher, you should see the following in your Xcode console:

```bash
Included kits: { Firebase }
```

## Platform Support

| Platform | Minimum Version |
| -------- | --------------- |
| iOS      | 15.0            |

## Documentation

- [mParticle Google Analytics for Firebase Integration Guide](https://docs.mparticle.com/integrations/google-analytics-firebase/event/)
- [mParticle iOS SDK Documentation](https://docs.mparticle.com/developers/sdk/ios/)
- [Firebase iOS SDK Documentation](https://github.com/firebase/firebase-ios-sdk)

## Issues

Please report bugs and feature requests to the [mparticle-apple-sdk](https://github.com/mParticle/mparticle-apple-sdk/issues) repository. This mirror repository is not actively monitored for issues.

## License

[Apache License 2.0](http://www.apache.org/licenses/LICENSE-2.0)
