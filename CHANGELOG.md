<!-- markdownlint-disable MD024 -->

# Changelog

All notable changes to the mParticle Apple SDK (core and integration kits) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
For each release, **Core** (main SDK) changes are listed first, followed by **Kits** (integration-kit–specific changes).

## [Unreleased]

### Core

#### Fixed

- Defer early Rokt offers (`selectPlacements` and `selectShoppableAds`) and install appearance hooks only when `AutoLogPageView` is enabled, or on startup when no cached configuration is available yet
- Early placement screen ID lookups wait for the page view of a SwiftUI `.mpScreen` page that has appeared but is not logged yet, so a page pushed after a tab switch does not get the previous page's ID
- Defer SwiftUI `MPRoktLayout` main-thread early screen ID lookups (capped at 2.0 s) when `AutoLogPageView` is enabled, or on startup when no cached configuration is available yet

### Kits

#### Rokt

##### Added

##### Fixed

- Wait for the core early screen ID lookup in `MPRoktLayout` attribute preparation when `AutoLogPageView` is enabled, keeping synchronous resolution when disabled or on older cores

## [9.11.0] - 2026-12-23

### Core

#### Added

- Add wrapper route SPI and flag observer

#### Fixed

- Guard latch reset in DEBUG and expand SwiftUI sheet tests
- Re-log screen when second iPad scene closes
- Preserve modal veto, detached opt-out key, and manual latch snapshot
- Stabilize audience integration test

#### Changed

- Align SwiftUI docs and excluded-screen test

## [9.10.1] - 2026-12-22

### Core

#### Added

- Add server-controlled automatic UIKit screen tracking
- Add optional SwiftUI screen-tracking module

#### Fixed

- Harden kit queueing, product attributes, and withheld fields
- Buffer pre-unlock writes, retry migration, verify root signatures
- Keep upload settings app-local and discard untrusted queued records
- Re-log screen after dismissing tracked sheet
- Skip unused SwiftPM resolution in dynamic kit archive
- IOS skip-list parity and mpNoTrack return

#### Changed

- Prepare kit configurations off the main thread

### Kits

#### Apptimize

##### Fixed

- Fix Apptimize experiment flag and Localytics user switch

#### Rokt

##### Fixed

- Honor empty selectPlacements attributes and skip empty confirmUser identities

#### Rokt-sdk-plus

##### Fixed

- Use deferred attributes in MPRoktLayout

## [9.10.0] - 2026-12-21

### Core

#### Added

- Add server-controlled automatic UIKit screen tracking
- Add optional SwiftUI screen-tracking module

#### Fixed

- Harden kit queueing, product attributes, and withheld fields
- Buffer pre-unlock writes, retry migration, verify root signatures
- Keep upload settings app-local and discard untrusted queued records
- Re-log screen after dismissing tracked sheet

#### Changed

- Prepare kit configurations off the main thread

### Kits

#### Apptimize

##### Fixed

- Fix Apptimize experiment flag and Localytics user switch

#### Rokt-sdk-plus

##### Fixed

- Use deferred attributes in MPRoktLayout

## [9.9.1] - 2026-12-17

### Kits

#### Kits

##### Added

- Add radar-4 iOS kit track for Radar SDK 4.x

#### Rokt

##### Fixed

- Avoid repeated identify on SwiftUI first render

## [9.9.0] - 2026-12-16

### Kits

#### Kits

##### Added

- Add google-analytics-firebase-13 kit track (SPM-only)
- Add Apple SDK braze-20 kit track (SPM-only)
- Add iOS kit track optimizely-6 (SPM-only)
- Add google-analytics-firebase-ga4-13 kit track (SPM-only)

#### Rokt

##### Added

- Add screen view correlation foundation

##### Fixed

- Report the wrapper type set before the Rokt kit starts, and MAUI

#### Rokt-sdk-plus

##### Added

- Forward the wrapper SDK version to Rokt

## [9.8.2] - 2026-12-11

### Core

#### Fixed

- Honour kit gates in configuration sync and teardown
- Require RoktContracts 2.1.0

### Kits

#### All kits

##### Fixed

- Require core 9.8.2

#### Apptentive

##### Fixed

- Forward iOS commerce events as named triggers

#### Rokt

##### Fixed

- Send payment and order attributes only on the call that passes them
- Require Rokt-Widget 5.6.3 and RoktContracts 2.1.0

#### Rokt SDK+

##### Fixed

- Require RoktPaymentExtension 5.6.3

## [9.8.1] - 2026-12-08

### Core

#### Fixed

- Stop pinning the expired ISRG Root X2 cross-signed certificate ([#1259](https://github.com/mParticle/mparticle-apple-sdk/pull/1259))

### Kits

#### Rokt-sdk-plus

##### Fixed

- Require Rokt iOS SDK 5.6.1 in the Rokt kit and SDK+

## [9.8.0] - 2026-12-03

### Core

#### Fixed

- Withhold filtered commerce fields from kit typed accessors ([#1242](https://github.com/mParticle/mparticle-apple-sdk/pull/1242))
- Keep pending deletions scoped to each user ([#1243](https://github.com/mParticle/mparticle-apple-sdk/pull/1243))
- Keep an empty commerce attribute result when all are blocked ([#1241](https://github.com/mParticle/mparticle-apple-sdk/pull/1241))
- Drop session attributes and crash reports while opted out ([#1240](https://github.com/mParticle/mparticle-apple-sdk/pull/1240))
- Hold back kits that exclude anonymous users until login ([#1239](https://github.com/mParticle/mparticle-apple-sdk/pull/1239))
- Apply error message-type filter to logError and logException ([#1223](https://github.com/mParticle/mparticle-apple-sdk/pull/1223))

### Kits

#### Kits

##### Added

- Add Braze 18 and 19 iOS kit tracks ([#1246](https://github.com/mParticle/mparticle-apple-sdk/pull/1246))

#### Adobe

##### Fixed

- Stop logging the failed request URL with identities ([#1244](https://github.com/mParticle/mparticle-apple-sdk/pull/1244))

#### Apptimize

##### Fixed

- Validate server configuration types ([#1222](https://github.com/mParticle/mparticle-apple-sdk/pull/1222))

#### Braze

##### Fixed

- Stop logging notification payloads Braze declines ([#1245](https://github.com/mParticle/mparticle-apple-sdk/pull/1245))

#### Clevertap

##### Fixed

- Switch the CleverTap profile on logout ([#1224](https://github.com/mParticle/mparticle-apple-sdk/pull/1224))

#### Leanplum

##### Fixed

- Move the Leanplum user off a logged-out user ([#1220](https://github.com/mParticle/mparticle-apple-sdk/pull/1220))

#### Localytics

##### Fixed

- Clear customer ID, email and identifiers on logout ([#1225](https://github.com/mParticle/mparticle-apple-sdk/pull/1225))

#### Rokt

##### Added

- Map GDPR consent to privacy flags ([#1249](https://github.com/mParticle/mparticle-apple-sdk/pull/1249))

##### Fixed

- Remove $NoTargeting like web and sync it on identity changes ([#1232](https://github.com/mParticle/mparticle-apple-sdk/pull/1232))
- Supersede identify privacy syncs per user and privacy key ([#1231](https://github.com/mParticle/mparticle-apple-sdk/pull/1231))
- Keep paypalpayerid off the user profile ([#1217](https://github.com/mParticle/mparticle-apple-sdk/pull/1217))
- Exempt privacy attributes from persistence and filters and sync $NoTargeting ([#1216](https://github.com/mParticle/mparticle-apple-sdk/pull/1216))

#### Urbanairship

##### Fixed

- Clear the Airship named user and identifiers on logout ([#1221](https://github.com/mParticle/mparticle-apple-sdk/pull/1221))

## [9.7.6] - 2026-11-16

### Core

#### Fixed

- Limit the webview bridge to the main frame by default ([#1215](https://github.com/mParticle/mparticle-apple-sdk/pull/1215))
- Default event type 0 to Other in setType ([#1208](https://github.com/mParticle/mparticle-apple-sdk/pull/1208))
- Initialize and synchronize MParticle.identity to prevent a startup race ([#1209](https://github.com/mParticle/mparticle-apple-sdk/pull/1209))
- Keep webview product attributes out of key-value coding ([#1207](https://github.com/mParticle/mparticle-apple-sdk/pull/1207))
- Protect the event database until the first unlock ([#1196](https://github.com/mParticle/mparticle-apple-sdk/pull/1196))
- Re-check for batching kits after kits start ([#1191](https://github.com/mParticle/mparticle-apple-sdk/pull/1191))
- Forward kit batches that contain non-ASCII text ([#1190](https://github.com/mParticle/mparticle-apple-sdk/pull/1190))

### Kits

#### Kits

##### Added

- Add Kochava SDK 11 kits ([#1213](https://github.com/mParticle/mparticle-apple-sdk/pull/1213))

## [9.7.5] - 2026-11-05

### Core

#### Fixed

- Hand placements to the kit without waiting on the message queue ([#1200](https://github.com/mParticle/mparticle-apple-sdk/pull/1200))
- Persist the push token a registration set, not the store's value ([#1185](https://github.com/mParticle/mparticle-apple-sdk/pull/1185))
- Contain kit exceptions in notification-center forwarding ([#1165](https://github.com/mParticle/mparticle-apple-sdk/pull/1165))
- Report the app binary's architecture in application info again ([#1159](https://github.com/mParticle/mparticle-apple-sdk/pull/1159))
- Stop forwarding a refused user attribute increment to kits ([#1147](https://github.com/mParticle/mparticle-apple-sdk/pull/1147))

#### Changed

- Delete unreferenced Objective-C constants ([#1194](https://github.com/mParticle/mparticle-apple-sdk/pull/1194))
- Remove dead Objective-C methods ([#1193](https://github.com/mParticle/mparticle-apple-sdk/pull/1193))
- Move internal MParticle members and stray exports out of the public headers ([#1192](https://github.com/mParticle/mparticle-apple-sdk/pull/1192))
- Make the connector, persistence-utilities and upload-settings headers internal ([#1189](https://github.com/mParticle/mparticle-apple-sdk/pull/1189))
- Move the app notification handler to Swift ([#1179](https://github.com/mParticle/mparticle-apple-sdk/pull/1179))
- Track kit activity in Swift ([#1169](https://github.com/mParticle/mparticle-apple-sdk/pull/1169))
- Move kit configuration to Swift ([#1172](https://github.com/mParticle/mparticle-apple-sdk/pull/1172))
- Serialize consent state in Swift only ([#1170](https://github.com/mParticle/mparticle-apple-sdk/pull/1170))
- Tidy the network layer after its move to Swift ([#1182](https://github.com/mParticle/mparticle-apple-sdk/pull/1182))
- Move the identity entry points to Swift ([#1181](https://github.com/mParticle/mparticle-apple-sdk/pull/1181))
- Send identity requests from Swift ([#1180](https://github.com/mParticle/mparticle-apple-sdk/pull/1180))
- Send uploads from Swift ([#1178](https://github.com/mParticle/mparticle-apple-sdk/pull/1178))
- Send the config and audience requests from Swift ([#1177](https://github.com/mParticle/mparticle-apple-sdk/pull/1177))
- Set up the network layer's connections in Swift ([#1176](https://github.com/mParticle/mparticle-apple-sdk/pull/1176))
- Make the network layer a Swift class ([#1175](https://github.com/mParticle/mparticle-apple-sdk/pull/1175))
- Move the device-token controller to Swift ([#1174](https://github.com/mParticle/mparticle-apple-sdk/pull/1174))
- Move the persistence adapter to Swift ([#1173](https://github.com/mParticle/mparticle-apple-sdk/pull/1173))
- Give the network layer a Swift view of the SDK ([#1171](https://github.com/mParticle/mparticle-apple-sdk/pull/1171))
- Call the network layer directly from the identity API ([#1168](https://github.com/mParticle/mparticle-apple-sdk/pull/1168))
- Make the network, device-token and persistence-adapter headers internal ([#1167](https://github.com/mParticle/mparticle-apple-sdk/pull/1167))
- Remove unused app-notification handler members ([#1166](https://github.com/mParticle/mparticle-apple-sdk/pull/1166))
- Move the backend controller to Swift ([#1156](https://github.com/mParticle/mparticle-apple-sdk/pull/1156))
- Move the backend's Objective-C-typed entry points into a boundary category ([#1155](https://github.com/mParticle/mparticle-apple-sdk/pull/1155))
- Build backend event messages in Swift ([#1154](https://github.com/mParticle/mparticle-apple-sdk/pull/1154))
- Log push, opt-out and network-performance messages in Swift ([#1153](https://github.com/mParticle/mparticle-apple-sdk/pull/1153))
- Run backend start-up and launch handling in Swift ([#1152](https://github.com/mParticle/mparticle-apple-sdk/pull/1152))
- Request Search Ads attribution in Swift ([#1151](https://github.com/mParticle/mparticle-apple-sdk/pull/1151))
- Validate attributes and session attributes in Swift ([#1150](https://github.com/mParticle/mparticle-apple-sdk/pull/1150))
- Write backend user identities in Swift ([#1149](https://github.com/mParticle/mparticle-apple-sdk/pull/1149))
- Build the backend's collaborator graph eagerly in Swift ([#1109](https://github.com/mParticle/mparticle-apple-sdk/pull/1109))
- Give the backend a Swift view of the SDK instance ([#1108](https://github.com/mParticle/mparticle-apple-sdk/pull/1108))

### Kits

#### Branchmetrics

##### Added

- Send the mParticle session ID to Branch ([#1157](https://github.com/mParticle/mparticle-apple-sdk/pull/1157))

#### Google-analytics-firebase-ga4

##### Fixed

- Use the consent state the kit is given at launch ([#1158](https://github.com/mParticle/mparticle-apple-sdk/pull/1158))

#### Leanplum

##### Fixed

- Hold CleverTap below 7.9.1 so the kit builds again ([#1202](https://github.com/mParticle/mparticle-apple-sdk/pull/1202))

#### Rokt

##### Fixed

- Restore example app launches on iOS 27 ([#1146](https://github.com/mParticle/mparticle-apple-sdk/pull/1146))

#### Rokt-sdk-plus

##### Fixed

- Require RoktPaymentExtension 5.x in Rokt SDK+ ([#1162](https://github.com/mParticle/mparticle-apple-sdk/pull/1162))

## [9.7.4] - 2026-10-19

### Core

#### Added

- Expose kit-filtered effective consent on the user wrapper ([#1135](https://github.com/mParticle/mparticle-apple-sdk/pull/1135))

#### Fixed

- Read a webview bridge attribute key only when it is a string ([#1111](https://github.com/mParticle/mparticle-apple-sdk/pull/1111))
- Let an app name the hosts whose frames may use the webview bridge ([#1110](https://github.com/mParticle/mparticle-apple-sdk/pull/1110))
- Keep a modify change only when its modified mpid is a number ([#1125](https://github.com/mParticle/mparticle-apple-sdk/pull/1125))
- Cap the response buffer a declared content length reserves ([#1124](https://github.com/mParticle/mparticle-apple-sdk/pull/1124))
- Reject device and unknown identity types in webview identity requests ([#1131](https://github.com/mParticle/mparticle-apple-sdk/pull/1131))
- Read a persisted consent state holding text outside ASCII instead of discarding it ([#1119](https://github.com/mParticle/mparticle-apple-sdk/pull/1119))
- Clamp on-disk integers at the unsigned conversions instead of trapping ([#1118](https://github.com/mParticle/mparticle-apple-sdk/pull/1118))
- Correct the consented property's doc comment in MPCCPAConsent ([#1134](https://github.com/mParticle/mparticle-apple-sdk/pull/1134))
- Apply a kit's identity filter to the identities forwarded when it is configured ([#1117](https://github.com/mParticle/mparticle-apple-sdk/pull/1117))
- Write a sideloaded kit's app family attribute filter in the shape and polarity the engine reads ([#1116](https://github.com/mParticle/mparticle-apple-sdk/pull/1116))
- Activate a sideloaded kit's conditional forwarding by lifting its filter to the configuration ([#1115](https://github.com/mParticle/mparticle-apple-sdk/pull/1115))
- Write a sideloaded kit's screen filters to the dictionaries the filter engine reads ([#1114](https://github.com/mParticle/mparticle-apple-sdk/pull/1114))
- Ignore a server kit configuration that carries a sideloaded kit's code, live or cached ([#1113](https://github.com/mParticle/mparticle-apple-sdk/pull/1113))
- Look up a kit's filters by the code the container registered it under ([#1112](https://github.com/mParticle/mparticle-apple-sdk/pull/1112))
- Defer kit configuration when any kit carries a consent filter, not only the last ([#1127](https://github.com/mParticle/mparticle-apple-sdk/pull/1127))
- Cap the background hold at 5 seconds when background time is finite ([#1138](https://github.com/mParticle/mparticle-apple-sdk/pull/1138))
- Keep the port of customBaseURL in request URLs ([#1107](https://github.com/mParticle/mparticle-apple-sdk/pull/1107))
- Pin certificates for every host the SDK connects to ([#1106](https://github.com/mParticle/mparticle-apple-sdk/pull/1106))
- Stop a replaced backend controller publishing its session ([#1075](https://github.com/mParticle/mparticle-apple-sdk/pull/1075))
- Run onKitsInitialized blocks after kit configuration releases its lock ([#1103](https://github.com/mParticle/mparticle-apple-sdk/pull/1103))
- Keep the alias window from server configuration in a usable range ([#1102](https://github.com/mParticle/mparticle-apple-sdk/pull/1102))
- Stop a negative Age header keeping the cached configuration from expiring ([#1101](https://github.com/mParticle/mparticle-apple-sdk/pull/1101))
- Pin certificates for ATT tracking host overrides ([#1093](https://github.com/mParticle/mparticle-apple-sdk/pull/1093))
- Ignore non-numeric values in commerce attribute filters ([#1092](https://github.com/mParticle/mparticle-apple-sdk/pull/1092))
- Stop reconfigureKits deadlocking when a kit sets consent during launch ([#1088](https://github.com/mParticle/mparticle-apple-sdk/pull/1088))
- Keep a kit exception from leaving kitsSemaphore held ([#1091](https://github.com/mParticle/mparticle-apple-sdk/pull/1091))
- Run pending kit instance handlers after kit configuration ([#1089](https://github.com/mParticle/mparticle-apple-sdk/pull/1089))
- Stop the data plan filter crashing on unconstrained events ([#1086](https://github.com/mParticle/mparticle-apple-sdk/pull/1086))
- Ignore a negative crash report size limit ([#1085](https://github.com/mParticle/mparticle-apple-sdk/pull/1085))

#### Changed

- Make the backend controller header internal ([#1076](https://github.com/mParticle/mparticle-apple-sdk/pull/1076))

### Kits

#### Adjust

##### Fixed

- Treat a non-string or empty app token as missing instead of raising in dispatch_once ([#1122](https://github.com/mParticle/mparticle-apple-sdk/pull/1122))

#### Adobe

##### Fixed

- Read the persisted marketing cloud id only when it is a string ([#1123](https://github.com/mParticle/mparticle-apple-sdk/pull/1123))
- Validate the Audience Manager server hostname in the Adobe kit ([#1097](https://github.com/mParticle/mparticle-apple-sdk/pull/1097))
- Validate server configuration types in the Adobe kit ([#1090](https://github.com/mParticle/mparticle-apple-sdk/pull/1090))

#### Appsflyer

##### Fixed

- Use the consent state the kit is given ([#1136](https://github.com/mParticle/mparticle-apple-sdk/pull/1136))

#### Apptentive

##### Fixed

- Validate server configuration types in the Apptentive kit ([#1105](https://github.com/mParticle/mparticle-apple-sdk/pull/1105))

#### Clevertap

##### Fixed

- Validate server configuration types before they reach CleverTap ([#1121](https://github.com/mParticle/mparticle-apple-sdk/pull/1121))

#### Google-analytics-firebase

##### Fixed

- Do not raise on a key with no allowed characters ([#1120](https://github.com/mParticle/mparticle-apple-sdk/pull/1120))

#### Iterable

##### Fixed

- Validate server configuration types in the Iterable kit ([#1087](https://github.com/mParticle/mparticle-apple-sdk/pull/1087))

#### Kochava

##### Fixed

- Validate server configuration types in the Kochava kit ([#1098](https://github.com/mParticle/mparticle-apple-sdk/pull/1098))

#### Leanplum

##### Fixed

- Validate server configuration types in the Leanplum kit ([#1095](https://github.com/mParticle/mparticle-apple-sdk/pull/1095))

#### Onetrust

##### Fixed

- Refresh OneTrust consent when the current user changes ([#1132](https://github.com/mParticle/mparticle-apple-sdk/pull/1132))

#### Optimizely

##### Fixed

- Validate server configuration types in the Optimizely kit ([#1104](https://github.com/mParticle/mparticle-apple-sdk/pull/1104))

#### Rokt

##### Fixed

- Log the placement event with no custom attributes ([#1126](https://github.com/mParticle/mparticle-apple-sdk/pull/1126))

#### Urbanairship

##### Fixed

- Validate server configuration types in the Urban Airship 19 kit ([#1100](https://github.com/mParticle/mparticle-apple-sdk/pull/1100))
- Validate server configuration types in the Urban Airship kit ([#1094](https://github.com/mParticle/mparticle-apple-sdk/pull/1094))

## [9.7.3] - 2026-10-12

### Kits

#### Rokt

##### Fixed

- Clear the Rokt session when the Rokt kit stops ([#1079](https://github.com/mParticle/mparticle-apple-sdk/pull/1079))

## [9.7.2] - 2026-10-09

### Core

#### Changed

- Write backend user attributes in Swift ([#1060](https://github.com/mParticle/mparticle-apple-sdk/pull/1060))
- Add public repository confidentiality rules for agents ([#1074](https://github.com/mParticle/mparticle-apple-sdk/pull/1074))

### Kits

#### Rokt

##### Fixed

- Identify in the background instead of delaying placements ([#1080](https://github.com/mParticle/mparticle-apple-sdk/pull/1080))

## [9.7.1] - 2026-10-07

### Core

#### Fixed

- Ship mParticle_Apple_SDK_Swift as its own xcframework; embed both ([#1067](https://github.com/mParticle/mparticle-apple-sdk/pull/1067))

### Kits

#### Rokt

##### Fixed

- Route Rokt kit diagnostics to native logging ([#1066](https://github.com/mParticle/mparticle-apple-sdk/pull/1066))

## [9.7.0] - 2026-10-02

### Core

#### Fixed

- Require system trust evaluation when certificate pinning is disabled ([#1057](https://github.com/mParticle/mparticle-apple-sdk/pull/1057))
- Bound the preferences custom modules may read from the host app ([#1053](https://github.com/mParticle/mparticle-apple-sdk/pull/1053))
- Keep kit projection arrays index-aligned across the message type range ([#1050](https://github.com/mParticle/mparticle-apple-sdk/pull/1050))
- Reject malformed identity responses instead of crashing ([#1046](https://github.com/mParticle/mparticle-apple-sdk/pull/1046))
- Drop unusable kit entries before caching configuration ([#1040](https://github.com/mParticle/mparticle-apple-sdk/pull/1040))

#### Changed

- Report backend errors and crashes in Swift ([#1038](https://github.com/mParticle/mparticle-apple-sdk/pull/1038))

### Kits

#### Appsflyer

##### Added

- Add startAppsFlyer to safely resume a withheld start() ([#1064](https://github.com/mParticle/mparticle-apple-sdk/pull/1064))

#### Branchmetrics

##### Fixed

- Validate server configuration types in Branch, Radar and Singular kits ([#1024](https://github.com/mParticle/mparticle-apple-sdk/pull/1024))

## [9.6.1] - 2026-09-24

### Core

#### Fixed

- Prevent a first-launch hang when a kit reads consent while it starts ([#1051](https://github.com/mParticle/mparticle-apple-sdk/pull/1051))
- Validate kit configuration value types before use ([#1039](https://github.com/mParticle/mparticle-apple-sdk/pull/1039))

### Kits

#### Adobe

##### Fixed

- Validate Audience Manager response shape in the Adobe kit ([#1033](https://github.com/mParticle/mparticle-apple-sdk/pull/1033))

#### Appsflyer

##### Fixed

- Validate server consent mapping in OneTrust and AppsFlyer kits ([#1026](https://github.com/mParticle/mparticle-apple-sdk/pull/1026))

#### Braze

##### Fixed

- Forward only filtered product attributes from the Braze kits ([#1048](https://github.com/mParticle/mparticle-apple-sdk/pull/1048))

#### Rokt-sdk-plus

##### Changed

- Note Swift Package Registry alternative for dependency resolution ([#1037](https://github.com/mParticle/mparticle-apple-sdk/pull/1037))

## [9.6.0] - 2026-09-22

### Core

#### Fixed

- Prevent kit event projection crashes on non-string attribute values ([#1011](https://github.com/mParticle/mparticle-apple-sdk/pull/1011))
- Validate custom-module and data-plan server configuration types ([#1010](https://github.com/mParticle/mparticle-apple-sdk/pull/1010))

### Kits

#### Braze

##### Fixed

- Prevent Braze crashes and preserve consent choices ([#1009](https://github.com/mParticle/mparticle-apple-sdk/pull/1009))

#### Google-analytics-firebase-ga4

##### Fixed

- Validate server configuration types in Firebase and GA4 kits ([#1008](https://github.com/mParticle/mparticle-apple-sdk/pull/1008))

#### Rokt

##### Fixed

- Resolve the SDK from this checkout in the Rokt Swift example ([#1035](https://github.com/mParticle/mparticle-apple-sdk/pull/1035))
- Prevent configuration crashes and identity disclosure ([#1012](https://github.com/mParticle/mparticle-apple-sdk/pull/1012))

## [9.5.1] - 2026-09-14

### Kits

#### Rokt

##### Fixed

- Correct Dependency Pinning for Rokt Cocoaopods ([#993](https://github.com/mParticle/mparticle-apple-sdk/pull/993))

## [9.5.0] - 2026-09-11

### Core

#### Fixed

- Publish correct release notes and report signing status ([#960](https://github.com/mParticle/mparticle-apple-sdk/pull/960))

### Kits

#### Rokt

##### Added

- Add setSession/getSession with optional sessionToken ([#816](https://github.com/mParticle/mparticle-apple-sdk/pull/816))

## [9.4.3] - 2026-09-04

### Core

#### Fixed

- Code-sign the nested Swift framework inside the release XCFramework ([#948](https://github.com/mParticle/mparticle-apple-sdk/pull/948))

## [9.4.2] - 2026-09-04

### Core

#### Fixed

- Code-sign the nested Swift framework inside the release XCFramework ([#948](https://github.com/mParticle/mparticle-apple-sdk/pull/948))

## [9.4.1] - 2026-08-28

### Core

#### Added

- Accept native GoDaddy R1 certificate chains ([#879](https://github.com/mParticle/mparticle-apple-sdk/pull/879))

## [9.4.0] - 2026-08-21

### Core

#### Added

- Add MPRokt clearSession passthrough ([#818](https://github.com/mParticle/mparticle-apple-sdk/pull/818))

#### Fixed

- Mapping should not gate forwardSDKCall ([#822](https://github.com/mParticle/mparticle-apple-sdk/pull/822))

### Kits

#### Rokt

##### Added

- Forward MPRokt.clearSession to the Rokt SDK ([#819](https://github.com/mParticle/mparticle-apple-sdk/pull/819))

##### Fixed

- Map the alias user identity so placements are not dropped ([#823](https://github.com/mParticle/mparticle-apple-sdk/pull/823))

##### Changed

- Session management guidance for the kit ([#821](https://github.com/mParticle/mparticle-apple-sdk/pull/821))

## [9.3.5] - 2026-08-14

### Core

#### Fixed

- Notify callers when a Rokt placement cannot be requested ([#814](https://github.com/mParticle/mparticle-apple-sdk/pull/814))
- Prevent mixed SDK component versions ([#811](https://github.com/mParticle/mparticle-apple-sdk/pull/811))
- Store event queue DB outside Documents and exclude from backup ([#810](https://github.com/mParticle/mparticle-apple-sdk/pull/810))

### Kits

#### Kits

##### Added

- Apptentive V7 Support ([#809](https://github.com/mParticle/mparticle-apple-sdk/pull/809))

#### Apptentive

##### Added

- Support Apptentive Region Settings ([#812](https://github.com/mParticle/mparticle-apple-sdk/pull/812))

#### Rokt

##### Added

- Report mParticle API usage through the Rokt kit ([#813](https://github.com/mParticle/mparticle-apple-sdk/pull/813))

## [9.3.4] - 2026-08-07

### Kits

#### Appsflyer

##### Fixed

- Update Binary Framework Generation to Dynamic for Appsflyer Kit ([#805](https://github.com/mParticle/mparticle-apple-sdk/pull/805))

## [9.3.3] - 2026-08-05

### Kits

#### Kits

##### Added

- Add Braze 17 Support ([#803](https://github.com/mParticle/mparticle-apple-sdk/pull/803))

## [9.3.2] - 2026-07-27

### Core

#### Added

- Add `MParticleOptions.compressConfigurationStorage` (default `NO`) to optionally gzip-compress the archived configuration blob before storing it in `NSUserDefaults`. Intended as an opt-in tvOS workaround for the platform's 1 MB local defaults limit. Existing uncompressed configuration is migrated to compressed storage on read when the option is enabled. ([#801](https://github.com/mParticle/mparticle-apple-sdk/pull/801))

## [9.3.1] - 2026-07-21

### Kits

#### Kits

##### Changed

- Align kit README platform support with iOS/tvOS 15.0 ([#794](https://github.com/mParticle/mparticle-apple-sdk/pull/794))

#### Adobe

##### Added

- Add tvOS Support to Adobe ([#795](https://github.com/mParticle/mparticle-apple-sdk/pull/795))

#### Rokt

##### Changed

- Bump Rokt SDK dependency (`Rokt-Widget`) to 5.3.0 for SwiftPM and CocoaPods ([#796](https://github.com/mParticle/mparticle-apple-sdk/pull/796))

##### Removed

- Remove unused no-op `MPKitProtocol` stubs from the Rokt kit ([#798](https://github.com/mParticle/mparticle-apple-sdk/pull/798))

## [9.3.0] - 2026-07-01

### Core

#### Fixed

- Persist event batches and delete source messages atomically ([#787](https://github.com/mParticle/mparticle-apple-sdk/pull/787))

### Kits

#### Adjust

##### Removed

- Roll back minimum iOS/tvOS deployment target to 15.0 ([#791](https://github.com/mParticle/mparticle-apple-sdk/pull/791))

##### Fixed

- Fix Kit Imports for Manual xcframeworks ([#790](https://github.com/mParticle/mparticle-apple-sdk/pull/790))

#### Rokt

##### Added

- Add Workspace Switching Support to Rokt Kit ([#789](https://github.com/mParticle/mparticle-apple-sdk/pull/789))

## [9.2.2] - 2026-06-25

### Core

#### Added

- Device-based consent ([#784](https://github.com/mParticle/mparticle-apple-sdk/pull/784))

#### Fixed

- Align identity.deviceApplicationStamp with wire value (TRIAGE-713) ([#781](https://github.com/mParticle/mparticle-apple-sdk/pull/781))

### Kits

#### Kits

##### Added

- Add PaymentExtension-to-Mono-Repo ([#776](https://github.com/mParticle/mparticle-apple-sdk/pull/776))

##### Changed

- Revert "feat: Add PaymentExtension-to-Mono-Repo" ([#777](https://github.com/mParticle/mparticle-apple-sdk/pull/777))

#### Adjust

##### Fixed

- Align minimum OS deployment target to 15.6 across the monorepo ([#779](https://github.com/mParticle/mparticle-apple-sdk/pull/779))

## [9.2.1] - 2026-05-26

### Core

#### Fixed

- Call start on kits configured from cache ([#774](https://github.com/mParticle/mparticle-apple-sdk/pull/774))
- Throttle retriable transport upload failures ([#770](https://github.com/mParticle/mparticle-apple-sdk/pull/770))

### Kits

#### Onetrust

##### Fixed

- Cap OneTrust SDK versions to avoid ObjC selector mismatch ([#773](https://github.com/mParticle/mparticle-apple-sdk/pull/773))

## [9.2.0] - 2026-05-13

### Kits

#### Kits

##### Added

- Add Rokt SDK+ repo to mono repo ([#766](https://github.com/mParticle/mparticle-apple-sdk/pull/766))

#### Rokt

##### Added

- Global CNAME support and Rokt Kit passthrough ([#760](https://github.com/mParticle/mparticle-apple-sdk/pull/760))

## [9.1.0] - 2026-05-04

### Core

#### Added

- Simplify collection of email and mobile sha256 ([#756](https://github.com/mParticle/mparticle-apple-sdk/pull/756))

#### Fixed

- Map mobileSha256 to MPIdentityOther2 instead of MPIdentityOther ([#761](https://github.com/mParticle/mparticle-apple-sdk/pull/761))

### Kits

#### Adobe

##### Fixed

- Add startup logging for OneTrust and Adobe kits ([#762](https://github.com/mParticle/mparticle-apple-sdk/pull/762))

#### Rokt

##### Added

- Adopt Rokt SDK 5.1.0 and add MPRokt.handleURLCallback ([#759](https://github.com/mParticle/mparticle-apple-sdk/pull/759))

## [9.0.1] - 2026-04-22

### Core

#### Changed

- Update Apple SDK installation and kit docs ([#741](https://github.com/mParticle/mparticle-apple-sdk/pull/741))

### Kits

#### Adjust

##### Fixed

- Point kit podspec source URLs to mirror repos ([#740](https://github.com/mParticle/mparticle-apple-sdk/pull/740))
- Add "v" prefix to git tag in all kit podspecs ([#739](https://github.com/mParticle/mparticle-apple-sdk/pull/739))

##### Changed

- Add issues redirect notice to all kit READMEs ([#750](https://github.com/mParticle/mparticle-apple-sdk/pull/750))

#### Adobe

##### Fixed

- Prevent use-after-free crash in Adobe kit \_midOverride ([#755](https://github.com/mParticle/mparticle-apple-sdk/pull/755))

#### Braze

##### Fixed

- Replace real Braze instances with OCMClassMock in SPM tests ([#751](https://github.com/mParticle/mparticle-apple-sdk/pull/751))

#### Google-analytics-firebase-ga4

##### Fixed

- Replace non-modular header imports in Firebase kit headers ([#742](https://github.com/mParticle/mparticle-apple-sdk/pull/742))

## [9.0.0] - 2026-04-07

### Core

Refer the [MIGRATING.md](./MIGRATING.md) for the migration guide from version 8.x to 9.x

#### Fixed

- Replace mapfile with bash 3.2-compatible read loop in release-draft ([#711](https://github.com/mParticle/mparticle-apple-sdk/pull/711))

#### Changed

- Normalize CHANGELOG.md to Keep a Changelog format ([#715](https://github.com/mParticle/mparticle-apple-sdk/pull/715))
- Update MIGRATING.md and remove unwanted note ([#707](https://github.com/mParticle/mparticle-apple-sdk/pull/707))
- Document MPRoktEvent → RoktEvent type change in events method migration ([#704](https://github.com/mParticle/mparticle-apple-sdk/pull/704))

### Kits

#### Urban Airship

##### Added

- feat: Add Urban Airship 19 kit targeting Airship SDK 19.x (iOS 15.6+)

#### Adobe

##### Fixed

- Pre-v9 release audit fixes ([#710](https://github.com/mParticle/mparticle-apple-sdk/pull/710))

#### Clevertap

##### Added

- Remove Core Location from MPKitProtocol; add MPLocation types ([#701](https://github.com/mParticle/mparticle-apple-sdk/pull/701))

#### Localytics

##### Added

- Remove Core Location from MPKitProtocol; add MPLocation types ([#701](https://github.com/mParticle/mparticle-apple-sdk/pull/701))

#### Comscore

##### Fixed

- Hardcode tvOS PRODUCT_NAME in kit xcodeproj files for xcframework builds ([#714](https://github.com/mParticle/mparticle-apple-sdk/pull/714))

#### Rokt

##### Changed

- Move MPRokt Swift interop to core SDK for single-import ([#703](https://github.com/mParticle/mparticle-apple-sdk/pull/703))

## [8.44.4](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.44.3...v8.44.4) (2026-03-30)

### Bug Fixes

- fix: Rokt Callback should be Called on Main (#683) ([21bd4c1b](https://github.com/mParticle/mparticle-apple-sdk/commit/21bd4c1b8d554ed77ded8d279dc43f2ac117421c))

## [8.44.3](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.44.2...v8.44.3) (2026-03-23)

### Bug Fixes

- fix: serialize updateLastUseDate with messageQueue on background entry (#680) ([ba76afc5](https://github.com/mParticle/mparticle-apple-sdk/commit/ba76afc5c619e3fcf06acbb976e2e9e072845a7e))

## [8.44.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.44.1...v8.44.2) (2026-03-17)

### Bug Fixes

- fix: serialize backgroundTimeRemaining with cancellation check (#667) ([beccd65a](https://github.com/mParticle/mparticle-apple-sdk/commit/beccd65a2d3ba77a548ca1d104a14d511174e528))

## [8.44.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.44.0...v8.44.1) (2026-03-11)

### Bug Fixes

- fix: Add Defensive Code when Building URL Signatures (#656) ([d84ef13e](https://github.com/mParticle/mparticle-apple-sdk/commit/d84ef13ed1547c8e28196727ea2f183941debf1b))
- fix: WKWebView Logging Crash (#662) ([edaa25c0](https://github.com/mParticle/mparticle-apple-sdk/commit/edaa25c0b3b230207c5344d06c5879f51a756b6e))
- fix: Crash in MPSession description (#661) ([dd6c80f9](https://github.com/mParticle/mparticle-apple-sdk/commit/dd6c80f9942c2ea7863b945a1a47844444e89f4a))
- fix: Remove Outdated previousSessionSuccessfullyClosed Logic (#655) ([84ad0875](https://github.com/mParticle/mparticle-apple-sdk/commit/84ad08757b5c845dfefe9b9e1bef2655b5e8c9ed))

## [8.44.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.43.1...v8.44.0) (2026-02-19)

### Bug Fixes

- fix: SceneDelegate Protocol Objc Selector Issue (#603) ([99364bfb](https://github.com/mParticle/mparticle-apple-sdk/commit/99364bfbf62401c6d53b195b63a21576baaf354b))

## [8.43.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.42.2...v8.43.1) (2026-02-16)

### Core

#### Bug Fixes

- fix: MPNetworkCommunication background task (#584) ([dfab795e](https://github.com/mParticle/mparticle-apple-sdk/commit/dfab795e2bd68b6eb51f5cb0e5bcf1f551ae1182))
- fix: PreferredLanguages may be empty (#583) ([5a538c3b](https://github.com/mParticle/mparticle-apple-sdk/commit/5a538c3b3fc67444b76b8e3e756ec3f520c1d23c))
- fix: endSessionIfTimedOut race condition (#582) ([b2eb508c](https://github.com/mParticle/mparticle-apple-sdk/commit/b2eb508c401c3b189f9f4abcb149066f5959cbea))
- fix: Potential MPURLRequestBuilder crash (#578) ([70c0076c](https://github.com/mParticle/mparticle-apple-sdk/commit/70c0076c3e4d0f32a1ff4c0ad9c5518d8a1a5fb8))
- fix: Add Try/Catch to File Write (#581) ([18045c9e](https://github.com/mParticle/mparticle-apple-sdk/commit/18045c9e32c1a01cb954e08dd9a5ee590e6eb096))
- fix: App crash when JSON serialization of upload dictionary (#579) ([a5e19600](https://github.com/mParticle/mparticle-apple-sdk/commit/a5e196005cbcda92889f4f032498646a5108b58e))
- fix: Guarantee UserDefaults Thread Safety (#580) ([7baa7b41](https://github.com/mParticle/mparticle-apple-sdk/commit/7baa7b41a3d38b7bbc5afa4364b948b5de09f6f3))
- fix: background expiration race (#577) ([9d97bd32](https://github.com/mParticle/mparticle-apple-sdk/commit/9d97bd32fee29e25cb748c1ade4af1c933fa949a))
- fix: Add Brackets Thread Safety Tests (#573) ([0d831cc5](https://github.com/mParticle/mparticle-apple-sdk/commit/0d831cc522c38834081483dce8428a1737ce8b1e))
- fix: Thread-safe access to currentUser to prevent crash during kit replay (#576) ([a3ba57e8](https://github.com/mParticle/mparticle-apple-sdk/commit/a3ba57e860c68552c2d6297f7b8deb04ac09fe95))
- fix: app crash from [MPUpload description] (#572) ([91c0c5d4](https://github.com/mParticle/mparticle-apple-sdk/commit/91c0c5d4880e064fcb07569283fddb886ce1eb33))
- fix: MPURLRequestBuilder build crash (#575) ([604afeef](https://github.com/mParticle/mparticle-apple-sdk/commit/604afeefdfe32e5c2785cc3404c64941fcfda847))
- fix: Mitigate Thread-safety of DateFormatter (#574) ([7b36691d](https://github.com/mParticle/mparticle-apple-sdk/commit/7b36691d5fb50739da8e17b76cdba127caefaa19))
- fix: Use Defensive Copy for ActiveKitsRegistry (#571) ([e5d5e273](https://github.com/mParticle/mparticle-apple-sdk/commit/e5d5e27313bd6445ff491590168ab9718f05b86e))

### Kits

- No kit-specific changes in this release.

## [8.42.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.42.1...v8.42.2) (2026-02-11)

### Features

- feat: Add placement options and update method signatures (#566) ([189ff1fe](https://github.com/mParticle/mparticle-apple-sdk/commit/189ff1fe4169f8b2d8084935fae86604c069d210))

## [8.42.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.42.0...v8.42.1) (2026-02-06)

### Bug Fixes

- fix: race condition in forwardQueue causing crash during SDK init (#553) ([a24f1555](https://github.com/mParticle/mparticle-apple-sdk/commit/a24f15559a810a84b457427bab247eab0ad0aa66))

### Features

- feat: Add and align logging (#559) ([94bdc46e](https://github.com/mParticle/mparticle-apple-sdk/commit/94bdc46ea3e53030feb9b888c69b3a9fde33a4e4))
- feat: Update logging and provide guidelines (#558) ([1cb0379a](https://github.com/mParticle/mparticle-apple-sdk/commit/1cb0379a5bd146ac84f0ae4f7c6e452f40a6fe59))

## [8.42.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.41.1...v8.42.0) (2026-02-03)

### Features

- feat: Add support for Get / Set SessionId on Rokt (#536) ([30d24940](https://github.com/mParticle/mparticle-apple-sdk/commit/30d2494088397b272efe8d90836c8fdce3bcffa5))
- feat: Update mappings during the release process (#497) ([2698a7a1](https://github.com/mParticle/mparticle-apple-sdk/commit/2698a7a1c2b7bb3fdb1a74e5d1ab5ee3c681e260))

## [8.41.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.41.0...v8.41.1) (2026-01-20)

## [8.41.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.40.0...v8.41.0) (2026-01-20)

### Bug Fixes

- fix:Correct Manual Release Action (#503) ([e2350738](https://github.com/mParticle/mparticle-apple-sdk/commit/e235073874f2c876a8563d6110471e59136e66cc))
- fix: Use awk for changelog (#488) ([16fa9057](https://github.com/mParticle/mparticle-apple-sdk/commit/16fa9057cf9b61996c079ad4d07ac771d2e0b2c5))
- fix: Handle Parenthesis in Release Notes (#487) ([a9ab2267](https://github.com/mParticle/mparticle-apple-sdk/commit/a9ab22678fd2df53d2cb0031521bf2fad10d000a))
- fix: Rokt User Attribute Mapping Fix (#478) ([9f56a052](https://github.com/mParticle/mparticle-apple-sdk/commit/9f56a0524a7ef959f3a7035831dbea750afc926c))
- fix: Crash on launch when upgrading due to NSInvalidUnarchiveOperationException (#469) ([5241667f](https://github.com/mParticle/mparticle-apple-sdk/commit/5241667f0745b192d372ea64922c49630645f326))
- fix: Flakey test testLoggingCommerceEventToUpload (#475) ([6cb34755](https://github.com/mParticle/mparticle-apple-sdk/commit/6cb34755b0b2cdd0a84f95add7235537b8a8aab4))
- fix: Simulator not found failing CI (#472) ([33df791d](https://github.com/mParticle/mparticle-apple-sdk/commit/33df791de8c06e57f793a483a9318e0d7970056f))
- feat: SDKE-529 Implement Verification Script (#454) ([d5e25e02](https://github.com/mParticle/mparticle-apple-sdk/commit/d5e25e02f7d127f9f310deca001fe2a82f69211e))

### Features

- feat: Add trunk rule to detect mParticle API keys (#481) ([d78a8ecc](https://github.com/mParticle/mparticle-apple-sdk/commit/d78a8ecc65507fdbb9e0bb7cf05823e424a33bdb))
- feat: Implement Manual Scene Delegate Support (#462) ([71fe8b75](https://github.com/mParticle/mparticle-apple-sdk/commit/71fe8b75d0f469fb938f0df37f704e4b9080d963))
- feat: Implement Manual SceneDelegate Support (#453) ([e5cbe849](https://github.com/mParticle/mparticle-apple-sdk/commit/e5cbe849d376781a0ca98ede4e50e99bfb1e4d2a))
- feat: SDKE-529 Implement Verification Script (#454) ([d5e25e02](https://github.com/mParticle/mparticle-apple-sdk/commit/d5e25e02f7d127f9f310deca001fe2a82f69211e))
- feat: SDKE-528 Implement Script To Preprocess Request Recordings (#452) ([69a8ed34](https://github.com/mParticle/mparticle-apple-sdk/commit/69a8ed34a518a76934aaa807ca96a52da8a9f74e))
- feat: Add IntegrationTests project with Tuist and WireMock setup (#451) ([a1e51fca](https://github.com/mParticle/mparticle-apple-sdk/commit/a1e51fcad9f579b08a93a93934453793a7d90156))

## [8.40.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.39.0...v8.40.0) (2025-10-10)

### Features

- implement trunk tools ([#429](https://github.com/mParticle/mparticle-apple-sdk/issues/429)) ([273bd70](https://github.com/mParticle/mparticle-apple-sdk/commit/273bd703aa46820aa36998f0c4bfd45b20d3fc1b)), closes [#414](https://github.com/mParticle/mparticle-apple-sdk/issues/414) [#417](https://github.com/mParticle/mparticle-apple-sdk/issues/417) [#415](https://github.com/mParticle/mparticle-apple-sdk/issues/415) [#420](https://github.com/mParticle/mparticle-apple-sdk/issues/420)

## [8.39.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.38.0...v8.39.0) (2025-09-18)

### Bug Fixes

- Update Hashed Email Logic With Unassigned ([#401](https://github.com/mParticle/mparticle-apple-sdk/issues/401)) ([c50b101](https://github.com/mParticle/mparticle-apple-sdk/commit/c50b101de6d7d4f66ea7708fb435607399b61c71))

### Features

- SDKE-119 Create protocols for testability ([#402](https://github.com/mParticle/mparticle-apple-sdk/issues/402)) ([12b636e](https://github.com/mParticle/mparticle-apple-sdk/commit/12b636ee1e777c2de323f2f1ed071af64b1f9a20))
- SDKE-119 Create protocols for testability. Part 2 ([#403](https://github.com/mParticle/mparticle-apple-sdk/issues/403)) ([6401e0c](https://github.com/mParticle/mparticle-apple-sdk/commit/6401e0ce5d90a645b2b5b21d03bb8952d9634477))
- SDKE-119 Create protocols for testability. Part 3 ([#404](https://github.com/mParticle/mparticle-apple-sdk/issues/404)) ([9032458](https://github.com/mParticle/mparticle-apple-sdk/commit/90324581718d148c757fc8166b23f28bd8be08a3))
- SDKE-61 Extract and test callback logic. Part 1 ([#395](https://github.com/mParticle/mparticle-apple-sdk/issues/395)) ([c3a7da9](https://github.com/mParticle/mparticle-apple-sdk/commit/c3a7da9aa5020051e18026572f893b50022d3809))
- SDKE-61 Extract and test callback logic. Part 2 ([#396](https://github.com/mParticle/mparticle-apple-sdk/issues/396)) ([2fb2490](https://github.com/mParticle/mparticle-apple-sdk/commit/2fb2490d0c2b0021d3277ab56b60f46d5b134771))
- SDKE-61 Extract and test callback logic. Part 3 ([#397](https://github.com/mParticle/mparticle-apple-sdk/issues/397)) ([b6cd236](https://github.com/mParticle/mparticle-apple-sdk/commit/b6cd236a729f96d94b20e60e661c00846131e434))
- SDKE-61 Extract and test callback logic. Part 4 ([#398](https://github.com/mParticle/mparticle-apple-sdk/issues/398)) ([3cf3c88](https://github.com/mParticle/mparticle-apple-sdk/commit/3cf3c881fed67467854117f2b742e3dac241ad4c))
- SDKE-62 Refactor MPListenerController for Testability ([#400](https://github.com/mParticle/mparticle-apple-sdk/issues/400)) ([cc843a5](https://github.com/mParticle/mparticle-apple-sdk/commit/cc843a5e87c92a9d5660ec585a0d196df8c70295))
- SDKE-63-replace-logging-macros-with-swift-helpers ([#405](https://github.com/mParticle/mparticle-apple-sdk/issues/405)) ([0ca4964](https://github.com/mParticle/mparticle-apple-sdk/commit/0ca49647884abef0268666d926d35bc4866e8831))
- SDKE-64 Improve mParticle.m test coverage in swift ([#406](https://github.com/mParticle/mparticle-apple-sdk/issues/406)) ([d4ef623](https://github.com/mParticle/mparticle-apple-sdk/commit/d4ef62322d4749f716ad0ebf38014b59e87244f3))
- SDKE-64 Improve mParticle.m test coverage in swift 2 ([#407](https://github.com/mParticle/mparticle-apple-sdk/issues/407)) ([b8d67ec](https://github.com/mParticle/mparticle-apple-sdk/commit/b8d67ec49dd2394a8991df04f76a590ff98d4f24))
- SDKE-64 Improve mParticle.m test coverage in swift 3 ([#410](https://github.com/mParticle/mparticle-apple-sdk/issues/410)) ([72a111c](https://github.com/mParticle/mparticle-apple-sdk/commit/72a111c0f6d00f6d10cf5724f2164a6a5db07111))

## [8.38.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.37.1...v8.38.0) (2025-08-20)

### Features

- Decouple MParticle.m for Swift Migration ([#393](https://github.com/mParticle/mparticle-apple-sdk/issues/393)) ([23f5434](https://github.com/mParticle/mparticle-apple-sdk/commit/23f543485132ee4c280d18060a9688629f458b59))
- Map Selected Identity to Emailsha256 ([#391](https://github.com/mParticle/mparticle-apple-sdk/issues/391)) ([a14544b](https://github.com/mParticle/mparticle-apple-sdk/commit/a14544b0a711b0fb4df9d76a0cdc914b1a63c265))

## [8.37.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.37.0...v8.37.1) (2025-08-08)

### Bug Fixes

- Prevent Swift Name Spacing for Encodable Objects ([#385](https://github.com/mParticle/mparticle-apple-sdk/issues/385)) ([b83480e](https://github.com/mParticle/mparticle-apple-sdk/commit/b83480ea3721a9970fd3713c83701776df8a3386))

## [8.37.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.36.0...v8.37.0) (2025-08-04)

### Bug Fixes

- Make documentation generation non-blocking for releases ([1dc0c66](https://github.com/mParticle/mparticle-apple-sdk/commit/1dc0c666df8e55ca04f621bd2c09c76e84fd487d))

### Features

- Handle Hashed Email for Rokt ([#383](https://github.com/mParticle/mparticle-apple-sdk/issues/383)) ([3b9e072](https://github.com/mParticle/mparticle-apple-sdk/commit/3b9e0727fcfd9843928ec6a2e6396d9ead1af8e7))
- Update Hashed Email for Rokt ([#384](https://github.com/mParticle/mparticle-apple-sdk/issues/384)) ([475e5d4](https://github.com/mParticle/mparticle-apple-sdk/commit/475e5d442471e2b287e98c6effb3d14fbc6e5ed0))

## [8.36.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.35.0...v8.36.0) (2025-07-25)

### Bug Fixes

- Prevent Apple Caused xCode crash on Launch ([#372](https://github.com/mParticle/mparticle-apple-sdk/issues/372)) ([4c5b001](https://github.com/mParticle/mparticle-apple-sdk/commit/4c5b001cc6b8aed2831e1f7938d655a98a75a94e))
- Update Bundle ID for No Location ([#381](https://github.com/mParticle/mparticle-apple-sdk/issues/381)) ([4474537](https://github.com/mParticle/mparticle-apple-sdk/commit/44745374c2e4601532115f500b73be741af4490a))

### Features

- Create Rokt.close method ([#373](https://github.com/mParticle/mparticle-apple-sdk/issues/373)) ([cdc45bb](https://github.com/mParticle/mparticle-apple-sdk/commit/cdc45bb8b7d031902b446d5e9f480e08df0309bd))

## [8.35.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.34.1...v8.35.0) (2025-06-20)

### Features

- SQDSDKS-7421 - Add MPRoktEvent class ([#369](https://github.com/mParticle/mparticle-apple-sdk/issues/369)) ([4a23378](https://github.com/mParticle/mparticle-apple-sdk/commit/4a23378339f36cb9be06d1d8b8f5e176d9c5be4a))

## [8.34.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.34.0...v8.34.1) (2025-06-17)

### Bug Fixes

- Make selectPlacement Use The Message Queue ([#366](https://github.com/mParticle/mparticle-apple-sdk/issues/366)) ([ce1a284](https://github.com/mParticle/mparticle-apple-sdk/commit/ce1a284c7522e81c095308ec99a1bcd23602340e))

## [8.34.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.33.0...v8.34.0) (2025-06-13)

### Features

- Support setWrapperSDK for Kits ([#364](https://github.com/mParticle/mparticle-apple-sdk/issues/364)) ([dcaad47](https://github.com/mParticle/mparticle-apple-sdk/commit/dcaad47152bc284ed5fc4227b74e384ae9fc8482))

## [8.33.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.32.0...v8.33.0) (2025-06-12)

### Features

- Multiple select placements calls made ([#361](https://github.com/mParticle/mparticle-apple-sdk/issues/361)) ([f8d3ff8](https://github.com/mParticle/mparticle-apple-sdk/commit/f8d3ff865d5606a4c6c198511cfa21c5a04a87b7))

## [8.32.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.31.2...v8.32.0) (2025-06-10)

### Features

- Add MPRoktConfig Support ([#357](https://github.com/mParticle/mparticle-apple-sdk/issues/357)) ([abe04ea](https://github.com/mParticle/mparticle-apple-sdk/commit/abe04ea33dee15a080743f5e464300d76df6606f))

## [8.31.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.31.1...v8.31.2) (2025-06-06)

### Bug Fixes

- Remove alreadySynchedUserIdentities ([#354](https://github.com/mParticle/mparticle-apple-sdk/issues/354)) ([3c9f235](https://github.com/mParticle/mparticle-apple-sdk/commit/3c9f235a2435f9b634aaf3b099f70bc155f40762))

## [8.31.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.31.0...v8.31.1) (2025-06-03)

### Bug Fixes

- Prevent Issue When NSUserActivity webpageURL is nil ([#356](https://github.com/mParticle/mparticle-apple-sdk/issues/356)) ([4305afa](https://github.com/mParticle/mparticle-apple-sdk/commit/4305afa622b3d9249de19fa1613052b53e0efa9d))

## [8.31.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.30.3...v8.31.0) (2025-05-21)

### Bug Fixes

- MPAppNotificationHandler webpageURL issue ([#353](https://github.com/mParticle/mparticle-apple-sdk/issues/353)) ([bebb504](https://github.com/mParticle/mparticle-apple-sdk/commit/bebb50446b73e16b3910e81457e470cd7ec2fa3a))

### Features

- Identify if Provided Email in Rokt SelectPlacements ([#351](https://github.com/mParticle/mparticle-apple-sdk/issues/351)) ([a0422bc](https://github.com/mParticle/mparticle-apple-sdk/commit/a0422bc37a64feba040cbe93737efd5c1fd7ed28))

## [8.30.3](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.30.2...v8.30.3) (2025-05-02)

### Bug Fixes

- Assign correct IDFV instead of random UUID ([#350](https://github.com/mParticle/mparticle-apple-sdk/issues/350)) ([c18b063](https://github.com/mParticle/mparticle-apple-sdk/commit/c18b0639b494ebcd73a154d97b6430be8dc6c6a8))

## [8.30.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.30.1...v8.30.2) (2025-04-29)

### Bug Fixes

- Implement MPRoktEventCallback on Core ([#348](https://github.com/mParticle/mparticle-apple-sdk/issues/348)) ([d5fd11d](https://github.com/mParticle/mparticle-apple-sdk/commit/d5fd11d4de32082e20fc7a76436c444f66126b6f))

## [8.30.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.30.0...v8.30.1) (2025-04-24)

### Bug Fixes

- Update placementAttributes to placementAttributesMapping ([#349](https://github.com/mParticle/mparticle-apple-sdk/issues/349)) ([13ec6a2](https://github.com/mParticle/mparticle-apple-sdk/commit/13ec6a2a9758f41d865c6db22d7eba82e37f1584))

## [8.30.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.29.0...v8.30.0) (2025-04-24)

### Features

- Add disabledKits option to MParticleOptions ([#347](https://github.com/mParticle/mparticle-apple-sdk/issues/347)) ([f708431](https://github.com/mParticle/mparticle-apple-sdk/commit/f7084317345fc9fdf08b8142bdfa4a5220b0ac8a))
- Add MPRoktEmbeddedView Class ([#345](https://github.com/mParticle/mparticle-apple-sdk/issues/345)) ([f4fb946](https://github.com/mParticle/mparticle-apple-sdk/commit/f4fb946dec2cc2ac190a3f62493f807df2c05cbb))
- Add user attribute mapping ([#343](https://github.com/mParticle/mparticle-apple-sdk/issues/343)) ([50ce934](https://github.com/mParticle/mparticle-apple-sdk/commit/50ce934e88f9b30dc0889ef7475a4cb34210acc0))
- Automatically include sandbox in MPRokt Attributes ([#344](https://github.com/mParticle/mparticle-apple-sdk/issues/344)) ([bdf4280](https://github.com/mParticle/mparticle-apple-sdk/commit/bdf4280cf326f40ce89f9f9ec12840525317add7))

## [8.29.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.28.1...v8.29.0) (2025-04-02)

### Features

- Add Rokt First Party Kit Support ([#339](https://github.com/mParticle/mparticle-apple-sdk/issues/339)) ([9bb2e2d](https://github.com/mParticle/mparticle-apple-sdk/commit/9bb2e2de0d9280c25a076298c7c22c571a055e8f))

## [8.28.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.28.0...v8.28.1) (2025-03-25)

### Bug Fixes

- Ensure UserDefaults has valid instance of Identity ([#340](https://github.com/mParticle/mparticle-apple-sdk/issues/340)) ([57be42c](https://github.com/mParticle/mparticle-apple-sdk/commit/57be42cb66fc35b5efa11121299d059658d651e8))

## [8.28.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.5...v8.28.0) (2025-03-19)

### Bug Fixes

- Issue when setting Identity Attributes to nil ([#336](https://github.com/mParticle/mparticle-apple-sdk/issues/336)) ([9a48cdd](https://github.com/mParticle/mparticle-apple-sdk/commit/9a48cdd8af281236dd527691778b030fbabffaa4))

### Features

- implement audience logic ([#330](https://github.com/mParticle/mparticle-apple-sdk/issues/330)) ([3b9ad82](https://github.com/mParticle/mparticle-apple-sdk/commit/3b9ad82702193a8db45b5fb2e2d19c5efb24cfdb))

## [8.27.5](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.4...v8.27.5) (2025-03-06)

### Bug Fixes

- Address firstInstall Edge Case ([#312](https://github.com/mParticle/mparticle-apple-sdk/issues/312)) ([04f6155](https://github.com/mParticle/mparticle-apple-sdk/commit/04f615571344bf10a85e98cd007daaaf53bd881b))
- forward original event names to UI for kits with mapped events ([#301](https://github.com/mParticle/mparticle-apple-sdk/issues/301)) ([db286bc](https://github.com/mParticle/mparticle-apple-sdk/commit/db286bc1a1c0fe07aa957ff6fe53b044cb11798f))

## [8.27.4](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.3...v8.27.4) (2024-11-04)

### Bug Fixes

- Initialize Kits in Background Thread ([#308](https://github.com/mParticle/mparticle-apple-sdk/issues/308)) ([38d3ea7](https://github.com/mParticle/mparticle-apple-sdk/commit/38d3ea7408c7e6535a4f459ecade8881ef5c85e3))

## [8.27.3](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.2...v8.27.3) (2024-10-22)

### Bug Fixes

- Fix set opt out for kits ([#300](https://github.com/mParticle/mparticle-apple-sdk/issues/300)) ([74f71d8](https://github.com/mParticle/mparticle-apple-sdk/commit/74f71d8202debdc7de13394b0f24683b39618b77))
- Return type of MPGDPRConsent copy method ([7966fd0](https://github.com/mParticle/mparticle-apple-sdk/commit/7966fd02f18b3338e1f07bb619bf72501a27b2db))

## [8.27.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.1...v8.27.2) (2024-10-10)

### Bug Fixes

- Potential crash in MPStateMachine when entering foreground ([#299](https://github.com/mParticle/mparticle-apple-sdk/issues/299)) ([50ba03b](https://github.com/mParticle/mparticle-apple-sdk/commit/50ba03bb97e7f5c1a8a4213f359a00b73bf90f2a))

## [8.27.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.27.0...v8.27.1) (2024-09-17)

### Bug Fixes

- Prevent Repeated Sessions on active Background ([#290](https://github.com/mParticle/mparticle-apple-sdk/issues/290)) ([9ead27d](https://github.com/mParticle/mparticle-apple-sdk/commit/9ead27d25cf2f31cbb97f7b26216524b48afdcae))

## [8.27.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.26.0...v8.27.0) (2024-09-04)

### Bug Fixes

- Properly attribute events when workspace switches on new launch ([#288](https://github.com/mParticle/mparticle-apple-sdk/issues/288)) ([407749a](https://github.com/mParticle/mparticle-apple-sdk/commit/407749abcb047c97b804592fcc3c5c553792d2f8))

### Features

- Workspace switching improvements ([#287](https://github.com/mParticle/mparticle-apple-sdk/issues/287)) ([0c8da18](https://github.com/mParticle/mparticle-apple-sdk/commit/0c8da18dd1faa701186abd6f45820fc6c54fa71f))

## [8.26.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.25.1...v8.26.0) (2024-08-16)

### Features

- Cert Pinning Update ([#286](https://github.com/mParticle/mparticle-apple-sdk/issues/286)) ([15cf961](https://github.com/mParticle/mparticle-apple-sdk/commit/15cf961cc9b9d4f31b68df3a0d58e8b5c478e5c0))

## [8.25.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.25.0...v8.25.1) (2024-07-29)

### Bug Fixes

- Rename internal Swift.h header to avoid Expo conflicts ([#283](https://github.com/mParticle/mparticle-apple-sdk/issues/283)) ([36c6be4](https://github.com/mParticle/mparticle-apple-sdk/commit/36c6be4c015d0e4775267dd866d123589f221447))

## [8.25.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.24.3...v8.25.0) (2024-06-25)

### Features

- Add Option to Disable Certificate Pinning ([#282](https://github.com/mParticle/mparticle-apple-sdk/issues/282)) ([3a42719](https://github.com/mParticle/mparticle-apple-sdk/commit/3a42719784330cdc56f3e831c24f90ca8a4c2901))

## [8.24.3](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.24.2...v8.24.3) (2024-06-10)

### Bug Fixes

- Remove deprecated iAd framework ([#279](https://github.com/mParticle/mparticle-apple-sdk/issues/279)) ([31b283c](https://github.com/mParticle/mparticle-apple-sdk/commit/31b283c4e78a57d72dae195ad16491a510d3a13b))

## [8.24.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.24.1...v8.24.2) (2024-06-10)

### Bug Fixes

- Record PushRegistration Correctly in UI ([#280](https://github.com/mParticle/mparticle-apple-sdk/issues/280)) ([2d124ec](https://github.com/mParticle/mparticle-apple-sdk/commit/2d124ec089aa8625b8acb1c3360349903c4a6af4))

## [8.24.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.24.0...v8.24.1) (2024-05-15)

### Bug Fixes

- Remove unnecessary badge number functionality ([#277](https://github.com/mParticle/mparticle-apple-sdk/issues/277)) ([266612f](https://github.com/mParticle/mparticle-apple-sdk/commit/266612fc86991a44c90dc97a09ca699dcd30a34f))

## [8.24.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.23.1...v8.24.0) (2024-05-01)

### Bug Fixes

- Allow Alias When Start and End Time Not Set ([#275](https://github.com/mParticle/mparticle-apple-sdk/issues/275)) ([241ecd4](https://github.com/mParticle/mparticle-apple-sdk/commit/241ecd4fef6c732f885100844c9ff8a24ffbe842))

### Features

- Add Tracking Support for Custom Domains ([#274](https://github.com/mParticle/mparticle-apple-sdk/issues/274)) ([1584dae](https://github.com/mParticle/mparticle-apple-sdk/commit/1584daed11afabc94f9d6c1e08c1d718e088caee))

## [8.23.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.23.0...v8.23.1) (2024-04-30)

### Bug Fixes

- Forwarding ATT status to kits ([#276](https://github.com/mParticle/mparticle-apple-sdk/issues/276)) ([9fd95f7](https://github.com/mParticle/mparticle-apple-sdk/commit/9fd95f72a7a88bc1e1ae30d33d261098cd5bc1ee))

## [8.23.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.22.0...v8.23.0) (2024-04-24)

### Features

- Add max persistence age override option ([#273](https://github.com/mParticle/mparticle-apple-sdk/issues/273)) ([241e773](https://github.com/mParticle/mparticle-apple-sdk/commit/241e7734f6b26f617afb1a4aa51af37355f05de9))

## [8.22.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.21.1...v8.22.0) (2024-04-19)

### Features

- Update mParticle-Apple-SDK.podspec for privacy manifest ([#271](https://github.com/mParticle/mparticle-apple-sdk/issues/271)) ([f4a4750](https://github.com/mParticle/mparticle-apple-sdk/commit/f4a4750a1a06766c3f35ef5d8a16c0b0ca4a1e40))

## [8.21.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.21.0...v8.21.1) (2024-04-17)

### Bug Fixes

- Type hinting MPIdentityApiRequest.identities ([#270](https://github.com/mParticle/mparticle-apple-sdk/issues/270)) ([f56879f](https://github.com/mParticle/mparticle-apple-sdk/commit/f56879f77be87d46f9d44514983c6663451862d0))

## [8.21.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.20.0...v8.21.0) (2024-03-19)

### Bug Fixes

- Correct threading around user notification log ([#261](https://github.com/mParticle/mparticle-apple-sdk/issues/261)) ([456160b](https://github.com/mParticle/mparticle-apple-sdk/commit/456160b845c656cc3359425375edb88b7070eac0))
- Refactor MPUploadBuilder to attempt to eliminate rare crash in withLocation: method ([#262](https://github.com/mParticle/mparticle-apple-sdk/issues/262)) ([60cd0c8](https://github.com/mParticle/mparticle-apple-sdk/commit/60cd0c801e4b9da6a5a1c86efd230797391801ab))

### Features

- Improve mParticle reset methods ([#263](https://github.com/mParticle/mparticle-apple-sdk/issues/263)) ([cde71a2](https://github.com/mParticle/mparticle-apple-sdk/commit/cde71a273318a64a7a76279dc5e67c6405fcf0e5))

## [8.20.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.19.0...v8.20.0) (2024-03-05)

### Features

- Switch workspaces without restarting app ([#258](https://github.com/mParticle/mparticle-apple-sdk/issues/258)) ([8f0a027](https://github.com/mParticle/mparticle-apple-sdk/commit/8f0a0276a3008b3a848630d125cc41a60addaef9))

## [8.19.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.18.0...v8.19.0) (2024-02-23)

### Features

- Add Privacy Manifest and Tracking Domain Logic ([#249](https://github.com/mParticle/mparticle-apple-sdk/issues/249)) ([d88acde](https://github.com/mParticle/mparticle-apple-sdk/commit/d88acdee70daa690374f2359fbc3efed7e46744d)), closes [#248](https://github.com/mParticle/mparticle-apple-sdk/issues/248)
- Add privacy manifest to build artifacts ([#255](https://github.com/mParticle/mparticle-apple-sdk/issues/255)) ([aaeb8e4](https://github.com/mParticle/mparticle-apple-sdk/commit/aaeb8e44ab0aea152ad8704093543289801e7490))

## [8.18.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.17.0...v8.18.0) (2024-01-16)

### Bug Fixes

- Rare arithmetic overflow crash in MPIHasher ([#246](https://github.com/mParticle/mparticle-apple-sdk/issues/246)) ([65fad25](https://github.com/mParticle/mparticle-apple-sdk/commit/65fad255cb454e7f90c2c44c49890c709239fced))

### Features

- Identity API response caching ([#244](https://github.com/mParticle/mparticle-apple-sdk/issues/244)) ([9eaa0ea](https://github.com/mParticle/mparticle-apple-sdk/commit/9eaa0ea535b61bfb8d50ff447c0cc4fa505239da))

## [8.17.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.16.0...v8.17.0) (2023-11-30)

### Bug Fixes

- CFNetwork upload warning setting body twice ([#240](https://github.com/mParticle/mparticle-apple-sdk/issues/240)) ([0a177f9](https://github.com/mParticle/mparticle-apple-sdk/commit/0a177f960e1b3874e1a7e6709364f2504335ba5f))

### Features

- 5343 Refactor Kit Filter Hash Functions ([#228](https://github.com/mParticle/mparticle-apple-sdk/issues/228)) ([5c26a9e](https://github.com/mParticle/mparticle-apple-sdk/commit/5c26a9efb4e86b8cc31b9908dc1967a75a07e3db))
- Begin Implementation MPSideloadedKit Filtering Methods ([#231](https://github.com/mParticle/mparticle-apple-sdk/issues/231)) ([ad543fb](https://github.com/mParticle/mparticle-apple-sdk/commit/ad543fb4875700a8ad6a1b23ad318b17aa6c4533))
- Finish Implementation of MPSideLoadedKits ([#239](https://github.com/mParticle/mparticle-apple-sdk/issues/239)) ([96e62f5](https://github.com/mParticle/mparticle-apple-sdk/commit/96e62f5763b524dcf6ddfde6037278053fd4707d))
- Improve background batch uploading and session management ([#238](https://github.com/mParticle/mparticle-apple-sdk/issues/238)) ([dc6a9cb](https://github.com/mParticle/mparticle-apple-sdk/commit/dc6a9cb670144ebffb9cac4c28384fb75ab4e68e))

## [8.16.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.15.1...v8.16.0) (2023-10-11)

### Features

- Direct routing to correct pod ([#223](https://github.com/mParticle/mparticle-apple-sdk/issues/223)) ([#229](https://github.com/mParticle/mparticle-apple-sdk/issues/229)) ([#230](https://github.com/mParticle/mparticle-apple-sdk/issues/230)) ([14168f9](https://github.com/mParticle/mparticle-apple-sdk/commit/14168f9167f15f8b850b93ea1004273cf927bd0e))

## [8.15.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.15.0...v8.15.1) (2023-10-04)

### Bug Fixes

- Push Registration events to show forwarded for kits ([#208](https://github.com/mParticle/mparticle-apple-sdk/issues/208)) ([705e568](https://github.com/mParticle/mparticle-apple-sdk/commit/705e568f68484ab0f41430832f9ed66c42a72395))

## [8.15.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.14.2...v8.15.0) (2023-09-07)

### Features

- Remove Disk Space API Usage ([#221](https://github.com/mParticle/mparticle-apple-sdk/issues/221)) ([8bdf935](https://github.com/mParticle/mparticle-apple-sdk/commit/8bdf9351ff53847f54192e7d5182ea77b5ceb0c8))

## [8.14.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.14.1...v8.14.2) (2023-07-31)

### Bug Fixes

- Update imports for react native compatibility ([#212](https://github.com/mParticle/mparticle-apple-sdk/issues/212)) ([c22e2f1](https://github.com/mParticle/mparticle-apple-sdk/commit/c22e2f12d87ae826697bffdbbbfa176e69219afa))

## [8.14.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.14.0...v8.14.1) (2023-07-06)

### Bug Fixes

- crash in userIdentitiesForUserId with multiple invalid identity types ([#205](https://github.com/mParticle/mparticle-apple-sdk/issues/205)) ([9d88bcc](https://github.com/mParticle/mparticle-apple-sdk/commit/9d88bcc89cd0cb2cd8b1c58e0544c3204fe31457))

## [8.14.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.13.0...v8.14.0) (2023-06-27)

### Bug Fixes

- Prevent Unplanned User Identities ([#190](https://github.com/mParticle/mparticle-apple-sdk/issues/190)) ([f870b20](https://github.com/mParticle/mparticle-apple-sdk/commit/f870b2075ba587827a3fc0e4b0e0602f869ea83d))

### Features

- Add Sideloaded Kit Filtering Support to API ([#202](https://github.com/mParticle/mparticle-apple-sdk/issues/202)) ([6f0339c](https://github.com/mParticle/mparticle-apple-sdk/commit/6f0339cceb1afd25732e9538d0039a6935dd7e7b))
- Add Sideloaded Kit flag to Batches ([#200](https://github.com/mParticle/mparticle-apple-sdk/issues/200)) ([6756d8a](https://github.com/mParticle/mparticle-apple-sdk/commit/6756d8a8dd3be806b556a026a725bbfc9c13f87e))
- Upload build artifacts to S3 for SPM ([#199](https://github.com/mParticle/mparticle-apple-sdk/issues/199)) ([923838a](https://github.com/mParticle/mparticle-apple-sdk/commit/923838a4abbaced4da2ae1e868f2babb26366c6d))

## [8.13.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.12.0...v8.13.0) (2023-04-24)

### Features

- Port first Obj-C file to Swift ([#186](https://github.com/mParticle/mparticle-apple-sdk/issues/186)) ([18b1e1c](https://github.com/mParticle/mparticle-apple-sdk/commit/18b1e1cb027c2624387aa7056196d2fe28e8d034))
- Use Apple Search Ads for Attribution ([#187](https://github.com/mParticle/mparticle-apple-sdk/issues/187)) ([e2bb3bc](https://github.com/mParticle/mparticle-apple-sdk/commit/e2bb3bcf14b1fc30a6323848b4576246cecb8261))
- Use SPM binary targets and update release scripts ([#188](https://github.com/mParticle/mparticle-apple-sdk/issues/188)) ([e482df0](https://github.com/mParticle/mparticle-apple-sdk/commit/e482df0c9496d47e73276655afd72a4f483b2d66))

## [8.12.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.11.2...v8.12.0) (2023-03-14)

### Bug Fixes

- Limit Currency Values to 2 Decimal Points ([#183](https://github.com/mParticle/mparticle-apple-sdk/issues/183)) ([de70c03](https://github.com/mParticle/mparticle-apple-sdk/commit/de70c03fb6127795f0190ee3c4307bbe2f63dedc))

### Features

- Custom local kit loading aka kit sideloading ([#185](https://github.com/mParticle/mparticle-apple-sdk/issues/185)) ([a279cb0](https://github.com/mParticle/mparticle-apple-sdk/commit/a279cb0389242b1823a953bd2b4911c51e76c1b4))

## [8.11.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.11.1...v8.11.2) (2023-02-10)

### Bug Fixes

- Add missing MPIdentityErrorResponseCode values ([#181](https://github.com/mParticle/mparticle-apple-sdk/issues/181)) ([7afd66a](https://github.com/mParticle/mparticle-apple-sdk/commit/7afd66a13033407a83dac0c206ab4ec622e9fdf5))
- Add missing no location target for SPM ([#182](https://github.com/mParticle/mparticle-apple-sdk/issues/182)) ([d265e8a](https://github.com/mParticle/mparticle-apple-sdk/commit/d265e8addb1798480202779df2af093d250fa3cd))

## [8.11.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.11.0...v8.11.1) (2023-02-07)

### Bug Fixes

- Disable All Location Code with Flag ([#180](https://github.com/mParticle/mparticle-apple-sdk/issues/180)) ([3c28771](https://github.com/mParticle/mparticle-apple-sdk/commit/3c28771451c38777f8ac8d6e90c4c1511f013e56))

## [8.11.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.10.0...v8.11.0) (2023-01-23)

### Bug Fixes

- Identify API call using CNAME domain ([#179](https://github.com/mParticle/mparticle-apple-sdk/issues/179)) ([0aae9af](https://github.com/mParticle/mparticle-apple-sdk/commit/0aae9af3ca49b21d9f50197114a26820105e4ec9))

### Features

- Block writes on invalid API key based on Identity/Config responses ([#176](https://github.com/mParticle/mparticle-apple-sdk/issues/176)) ([d116872](https://github.com/mParticle/mparticle-apple-sdk/commit/d1168722da6363d5a6c41fe0fa26d27b816b98e9))

## [8.10.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.9.2...v8.10.0) (2023-01-10)

### Features

- Add wrapper sdk info setter ([#174](https://github.com/mParticle/mparticle-apple-sdk/issues/174)) ([c2ca247](https://github.com/mParticle/mparticle-apple-sdk/commit/c2ca2476ea96c9636b6684e6a3a57df44d37a0a1))
- Allow uploadInterval to be set manually ([#175](https://github.com/mParticle/mparticle-apple-sdk/issues/175)) ([8d2c5cf](https://github.com/mParticle/mparticle-apple-sdk/commit/8d2c5cfdf701dfcec4494535714e9d3b8faaedf3))

## [8.9.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.9.1...v8.9.2) (2022-12-06)

### Bug Fixes

- Roll back min deployment target to iOS/tvOS 9 ([#172](https://github.com/mParticle/mparticle-apple-sdk/issues/172)) ([dd32132](https://github.com/mParticle/mparticle-apple-sdk/commit/dd321329c7b460a3d92873ea8292dcba60fbb84b))

## [8.9.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.8.1...v8.9.0) (2022-11-30)

### Bug Fixes

- Add class checks to initialize methods ([#165](https://github.com/mParticle/mparticle-apple-sdk/issues/165)) ([065df46](https://github.com/mParticle/mparticle-apple-sdk/commit/065df46394ccc21f1fbd2ed23d0d0c33b910f307))
- Add Hash Methods where isEqual called ([#167](https://github.com/mParticle/mparticle-apple-sdk/issues/167)) ([7302e0d](https://github.com/mParticle/mparticle-apple-sdk/commit/7302e0dd79012e120c90e0ce78a84ffac7b781d5))
- Allow null event attributes ([#163](https://github.com/mParticle/mparticle-apple-sdk/issues/163)) ([5fd25c6](https://github.com/mParticle/mparticle-apple-sdk/commit/5fd25c6ecd1e291452728748399d722d9d1e61f0))
- Move dyld register callback to initialize ([#170](https://github.com/mParticle/mparticle-apple-sdk/issues/170)) ([49d3660](https://github.com/mParticle/mparticle-apple-sdk/commit/49d36609e0873b3957846a9153eab936da684098))
- Remove unnecessary calls to removeObserver ([#168](https://github.com/mParticle/mparticle-apple-sdk/issues/168)) ([a288ba4](https://github.com/mParticle/mparticle-apple-sdk/commit/a288ba469da18690381d0a098c1a2734031b7cc6))
- Remove Unnecessary Synchronize in Dealloc ([#169](https://github.com/mParticle/mparticle-apple-sdk/issues/169)) ([624891b](https://github.com/mParticle/mparticle-apple-sdk/commit/624891bc5771a1a92f24ef88b669eb06a2acf1c2))

### Features

- match android type support for custom attributes ([#157](https://github.com/mParticle/mparticle-apple-sdk/issues/157)) ([c9a34cd](https://github.com/mParticle/mparticle-apple-sdk/commit/c9a34cd2aab955cf81994a59ebcaa6958f9370d7))
- Remove depreciate MPSegment code ([#171](https://github.com/mParticle/mparticle-apple-sdk/issues/171)) ([1c04262](https://github.com/mParticle/mparticle-apple-sdk/commit/1c04262a6144bd292d364873ca1701b0a3793136))
- Update Sample App for iOS 16 ([#158](https://github.com/mParticle/mparticle-apple-sdk/issues/158)) ([fed8131](https://github.com/mParticle/mparticle-apple-sdk/commit/fed81319e196a43f83fc284e022f94713d32cd82))

## [8.8.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.8.0...v8.8.1) (2022-07-15)

### Bug Fixes

- Add filtering check to legacy code path ([#155](https://github.com/mParticle/mparticle-apple-sdk/issues/155)) ([0212944](https://github.com/mParticle/mparticle-apple-sdk/commit/0212944ef6f3ed1849b269fcd355abdac5a4930b))
- remove undefined hasher behavior ([#152](https://github.com/mParticle/mparticle-apple-sdk/issues/152)) ([a82b928](https://github.com/mParticle/mparticle-apple-sdk/commit/a82b9285c2844ac32638c6692fc651184b6fea81))

## [8.8.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.7.0...v8.8.0) (2022-05-17)

### Bug Fixes

- Fix Dereferenced Garbage Pointer ([#148](https://github.com/mParticle/mparticle-apple-sdk/issues/148)) ([d2c58e1](https://github.com/mParticle/mparticle-apple-sdk/commit/d2c58e10559bc38999dca82a2910f478d2250142))
- property memory annotations ([#146](https://github.com/mParticle/mparticle-apple-sdk/issues/146)) ([c95ddf6](https://github.com/mParticle/mparticle-apple-sdk/commit/c95ddf6da15a6e8ba381a717ec0a5b18c24e749c))
- update active kits header ([#147](https://github.com/mParticle/mparticle-apple-sdk/issues/147)) ([d196723](https://github.com/mParticle/mparticle-apple-sdk/commit/d1967233a2cf9542f5a3c8e7c9fabd854acf4189))

### Features

- add conformsToProtocol forwarding to MPAppDelegateProxy ([#144](https://github.com/mParticle/mparticle-apple-sdk/issues/144)) ([40e517a](https://github.com/mParticle/mparticle-apple-sdk/commit/40e517aa0bff4ecd2368c095a1c7d35b5745ffd1))
- add support for client side rules ([#151](https://github.com/mParticle/mparticle-apple-sdk/issues/151)) ([6a93096](https://github.com/mParticle/mparticle-apple-sdk/commit/6a93096d285546be9eda62c24bea72d2853033b0))

## [8.7.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.6.0...v8.7.0) (2022-01-31)

### Bug Fixes

- custom mapping to transaction attributes not to be null-ed for ecom events ([#141](https://github.com/mParticle/mparticle-apple-sdk/issues/141)) ([19ca3b0](https://github.com/mParticle/mparticle-apple-sdk/commit/19ca3b09e907f343bfe14869df2e2f0a9fb4ef92))

### Features

- Add configMaxAgeSeconds to MParticleOptions ([cbf9464](https://github.com/mParticle/mparticle-apple-sdk/commit/cbf94640739f76513c910b96fe3fbf00428e5c3c))
- add custom logger ([62e830d](https://github.com/mParticle/mparticle-apple-sdk/commit/62e830d6306750cad44c97c3c8d448517c5e0482))
- add MPKitInstance enum value for GA4 kit ([a81c871](https://github.com/mParticle/mparticle-apple-sdk/commit/a81c87157817f382d5c2e5df23cb3e633191653e))

## [8.6.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.5.4...v8.6.0) (2022-01-13)

### Bug Fixes

- remove infinite values from message data ([#138](https://github.com/mParticle/mparticle-apple-sdk/issues/138)) ([3ea7370](https://github.com/mParticle/mparticle-apple-sdk/commit/3ea7370c1bc42c09e59fb027f7c0e36dd8878d88))
- update reusable workflow urls ([0d1dc43](https://github.com/mParticle/mparticle-apple-sdk/commit/0d1dc431e4668e5a103fe70054f3c29f89d96f85))

### Features

- add upload bypass support to logscreenevent ([#137](https://github.com/mParticle/mparticle-apple-sdk/issues/137)) ([1bfd098](https://github.com/mParticle/mparticle-apple-sdk/commit/1bfd09862360f626f4041c3d12bd11ed9667d541))

## [8.5.4](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.5.3...v8.5.4) (2021-10-04)

### Bug Fixes

- Expose session start time ([#134](https://github.com/mParticle/mparticle-apple-sdk/issues/134)) ([8a3437f](https://github.com/mParticle/mparticle-apple-sdk/commit/8a3437ff0f34b8cf99faf45768c3157a54804379))
- Prevent Infinite Values in Message Data ([#39](https://github.com/mParticle/mparticle-apple-sdk/issues/39)) ([d19d785](https://github.com/mParticle/mparticle-apple-sdk/commit/d19d785916b6169b90454b897c5037f5423cfa9e))

## [8.5.3](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.5.2...v8.5.3) (2021-09-20)

### Bug Fixes

- Calling -[MParticle reset] doesn't clean up our app delegate proxy ([d7932da](https://github.com/mParticle/mparticle-apple-sdk/commit/d7932da84ae428485628e55d001b5336a3780ef7))
- Mapped screen events forwarding to kits ([86e7c75](https://github.com/mParticle/mparticle-apple-sdk/commit/86e7c75e38db7bc4375ca899dac7c058ebb4825d))

## [8.5.2](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.5.1...v8.5.2) (2021-09-10)

### Bug Fixes

- Revert commit e91a9a3 Update Conversion for Number Value in NSDictionary helper class ([a2280fe](https://github.com/mParticle/mparticle-apple-sdk/commit/a2280fefe187a16f1834310b1001023f078a2d16))

## [8.5.1](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.5.0...v8.5.1) (2021-09-09)

### Bug Fixes

- Gracefully Handle Invalid Message Data ([b618e5b](https://github.com/mParticle/mparticle-apple-sdk/commit/b618e5ba9e29805c9d1e3b0378604a0a4bb0471a))
- Preserve attributes when mapping commerce events ([0ff8414](https://github.com/mParticle/mparticle-apple-sdk/commit/0ff84147dc31e8c4ba64123acd5f0d99d21503c8))
- Remove duplicate key in dictionary literal ([b1ecb17](https://github.com/mParticle/mparticle-apple-sdk/commit/b1ecb172f2204959f3dfd1153bc360d6c01a4dae))

## [8.5.0](https://github.com/mParticle/mparticle-apple-sdk/compare/v8.4.0...v8.5.0) (2021-07-29)

### Bug Fixes

- Ensure accurate app/device info after restart (match Android SDK behavior) ([e1fdc94](https://github.com/mParticle/mparticle-apple-sdk/commit/e1fdc94784667fd30e7fee0f54234934d0bd8cd4))
- Transaction attributes revenue logic differs from Android ([c274e42](https://github.com/mParticle/mparticle-apple-sdk/commit/c274e42171b09ddf55d800020c7434054202ac82))

### Features

- Event upload bypass option ([e58ae23](https://github.com/mParticle/mparticle-apple-sdk/commit/e58ae230acdcfb7a6fee16424e7fd9b85ab157f7))

# mParticle Apple SDK CHANGELOG

## 8.4.0

This release adds a new API allowing kits to consumed batched data. This allows you to create custom kits that process uploaded mParticle data and e.g. send it to your own server.

## 8.3.3

- Fix app fore thread logic if not awaiting kits

This release resolves an issue where if automatic session tracking was enabled, the SDK could potentially block the main thread when handling app foreground notifications, if those resulted in a new session being started and the SDK was not waiting for kits to set integration attributes.

## 8.3.2

- Fix Filtering for MPBaseEvent. Resolves an issue where MediaEvents where not properly forwarded to kits

## 8.3.1

- Add Crash Logging for PLCrashReporter
- Accept Custom Flags from WebView JS Bridge
- Add previous foreground time to app_fore messages

## 8.3.0

- Ensure the latest ATT status is included with every upload. Uploads are typically immutable once stored. For ATT status and IDFA, the SDK will update pending, stored uploads with the latest ATT status and remove IDFA based on ATT status prior to upload

- Block asserts for SPM in release mode. This prevents crashes in production apps if e.g. an NSNull value is set as an event attribute

## 8.2.0

This release adds support for collecting a device’s App Tracking Transparency authorization status for improved iOS 14 compatibility.

You can call `setATTStatus:withTimestampMillis:` on the MParticle sharedInstance to specify the result of prompting the user. If you pass nil for the timestamp, the SDK will use the current date and time.

- Support for Xcode 12.5 beta
- Update the sample app to set ATT status, as well as login and logout support

## 8.1.4

- Fix unused return values
- Use ARCHS
- Change imports to modular for sqlite

## 8.1.3

- Fix MPConnector for MPURL
- Improve UA for Number Values

This resolves an issue where signature headers could be computed improperly with certain network configuration settings.

## 8.1.2

This release includes a number of bugfixes:

- Fix incrementUserAttribute UAC Message
- Refactor UserAttributes
- Fix potential DB access on main, add finalize
- Add MPURL to support custom endpoints and overriding subdirectories

## 8.1.1

- Fix Other6 Identity Login Issue
  This resolves an issue where identity login requests that included certain MPIdentities were always returning a 400 response.

## 8.1.0

### Data Blocking

This release adds support for Data Blocking to Kits!

To enable blocking, ensure you are specifying your data plan ID (and optionally version) in MParticleOptions.

This will enable the SDK to download your data plan and use it to block unplanned data from going to kits based on your blocking settings in the platform.

You can also specify blocking settings locally during SDK init using a new property `MPDataPlanOptions` on your `MParticleOptions` object.

If you specify local settings, these will override configuration sent by the server.

Note: the current implementation of blocking does not include validation logic to handle e.g. `regex`, or `min`/`max` keywords.

#### Session API updates

This release includes changes to improve the timing with which MParticle.sharedInstance.currentSession becomes available after starting the SDK, as well as introducing new APIs for managing sessions.

When starting the SDK, you now have the option `shouldBeginSession` which allows you to easily start a session on SDK init even if you are using manual session tracking otherwise.

This release also introduces the same logic when you log an event. By default, sessions will be created when logging events, but you can set shouldBeginSession to false on the event to prevent this. In most cases, you will want to ensure shouldBeginSession is false if the SDK is launched into the background from e.g. a `content-available` push notification.

#### Other items

Several additional bugfixes are included in this release:

- Add Action Identifier to Notifications
- Add String Support For Product Price
- Update JSON Format of User Attributes
- Remove Deprecated Cart State from Commerce Event Data
- Fix Content Available Notification Bug
- Update MPCustomModulePreference

Note: If you have filters that currently depend on the fact that the SDK was previously encoding boolean values as `Y` and `N`, you will need to update those to look for `true` and `false` before updating to this version of the SDK, otherwise your filters will not take effect.

## 8.0.1

This release updates the SDK for iOS 14.

Important behavioral and API changes:

- The SDK no longer queries for IDFA. You must provide the IDFA to the SDK if desired
- Introduction of the `MPIdentity` enum, allowing for both device and user identities to be supplied to the identity API
- Kits have been updated to use the latest iOS 14 betas of their respective SDKs:

  | Partner SDK | Apple SDK v7 | Apple SDK v8 |
  | ----------- | ------------ | ------------ |
  | Airship     | ~> 12.0      | ~> 14.0.0    |
  | AppsFlyer   | ~> 5.0       | ~> 6.0       |
  | Apptentive  | ~> 5.2       | ~> 5.3       |
  | Apptimize   | ~> 3.0       | ~> 3.2       |
  | Branch      | ~> 0.31.2    | ~> 0.35      |
  | Braze       | ~> 3.20      | ~> 3.27      |
  | Crittercism | '5.6.7'      | ~> 5.0       |
  | Leanplum    | ~> 2.6       | ~> 3.0       |
  | Localytics  | ~> 5.2       | ~> 6.0       |
  | Primer      | '3.2.3'      | ~> 3.6       |

- The above are using wildcard dependencies, see here for how to interpret these: https://guides.cocoapods.org/using/the-podfile.html#specifying-pod-versions
- If you don't see a kit listed here, it was probably already using a wildcard dependency. It has been released as is, as version 8.0.1, and will automatically pull in the latest version of the partner's SDK.

To learn more, please reference the [migration guide](MIGRATING.md).

## 8.0.0-beta1

This beta release updates the SDK for iOS 14.

Important behavioral and API changes:

- The SDK no longer queries for IDFA. You must provide the IDFA to the SDK if desired
- Introduction of the MPIdentity enum, allowing for both device and user identities to be supplied to the identity API
- Braze, Branch and AppsFlyer kits have been updated to use the latest iOS 14 betas of their respective SDKs

To learn more, please reference the [migration guide](MIGRATING.md).

## 7.16.2

### Core

- Fix Device Token Format

This resolves an issue on iOS 13 where an invalid device token could be sent.

### Kits

- Adobe - Update to Media SDK 1.3.0

## 7.16.1

### Core

- None

### Kits

- AppsFlyer - Update to AppsFlyer SDK 5.4
- Branch - Make CommerceEvent customAttributes Strings Values Only
- Clevertap - Update to CleverTap SDK 3.8.0

## 7.16.0

### Core

- Add other5-10 and phone number identity types

### Kits

- Appboy - Add type detection
- Optimizely - Remove Carthage build phase
- Branch - Include Custom Attributes for Commerce Events

## 7.15.11

### Core

This release adds support for the new [Blueshift](https://blueshift.com/) kit!

### Kits

- AppsFlyer - Update Carthage binary manifest URL

## 7.15.10

### Core

This release fixes a bug in the processing of consent filtering rules in cases when no consent state has been set.

### Kits

- Iterable - Integrate Iterable SDK 6.2
- Appboy - Expose ABKURLDelegate
- Radar - Update to Radar SDK 3.0

## 7.15.9

### Core

- Guard against NSNull properties in identity requests
- Add MPUploadBuilder precautions

### Kits

- Adjust - Update Adjust SDK to 4.20.0
- Appboy - Support ABKURLDelegate
- Apptimize - Update Apptimize SDK to 3.0
- Branch - Update docs link, Branch SDK to 0.33.0

## 7.15.8

### Core

- Fix CocoaPods warning

### Kits

- None

## 7.15.7

### Core

- Add support for Swift Package Manager
- Cleanup deprecated UIApplication calls

### Kits

- Optimizely - Fix constant naming

## 7.15.6

### Core

- Guard against NSNull values in events from webview

### Kits

- Optimizely - Add support for other ids

## 7.15.5

### Core

- None

### Kits

- Appboy - Update transaction attributes
- Apptentive - Guard against non-product-action commerce events
- Optimizely - Update to Optimizely Swift SDK

## 7.15.4

### Core

- Fix bug where session start timestamps included time spent waiting for message queue.

### Kits

- Appboy - Fix dob parsing Bug

## 7.15.3

### Core

- Fix bug where data plan id and version would be sent as zero if not specified

### Kits

- None

## 7.15.2

### Core

- Use default URL path to generate x-mp-signature

### Kits

- Kochava - Add support for enhanced deeplinking

## 7.15.1

### Core

**This release fixes a critical issue in 7.15.0 where invalid modify requests could be created by the SDK.**

### Kits

- AppsFlyer - Fix custom attribute being set incorrectly in commerce event

## 7.15.0

### Core

This release introduces support for compliance with the California Consumer Privacy Act (CCPA).

### Kits

- Appboy - Respect dob user attribute

## 7.14.0

This release fixes an issue where kit dependencies on the core SDK were not properly updated by the release automation.

No code changes are included.

## 7.13.0

### Core

This release introduces support for Data Planning!

When initializing the SDK, you can now specify your data plan ID and version in MParticleOptions.

For more details, please see the documentation: https://docs.mparticle.com/guides/data-master/#data-plans

### Kits

- Braze - Respect user identification type in kit config
- AppsFlyer - Update to AppsFlyer to version 5.0.0
- Branch - Update Branch to version 0.31.2

## 7.12.7

### Core

This release addresses an issue where the SDK might crash when logging commerce events, if certain recently-updated kits that support commerce are included.

In addition, a change has been included that should improve SDK responsiveness and prevent the SDK
from inadvertently showing up in unrelated stack traces due to unnecessarily waiting to run on
the main queue when processing network responses.

### Kits

- Adobe - Update to prevent multiple defined symbol linker error

## 7.12.6

### Core

This release includes a number of targeted bug fixes to the SDK.

- Set device token on message queue
- Add handling for webview commerce attributes
- Exclude config endpoint from upload retry logic
- Deprecate `logCommerceEvent:` method--please call `logEvent:` instead.

### Kits

- Adobe - Update for Media SDK beta 3

## 7.12.5

### Core

#### User Agent Collection

This release resolves an issue where user agent collection may not work correctly for certain app configurations.

This is due to a behavior change by Apple that appears to be isolated to Swift projects, where the application state within didFinishLaunching is set to background instead of inactive.

Also included is a change to allow user agent collection in iOS extensions.

### Kits

- None

## 7.12.4

### Core

#### User Agent Collection

- This release restores support for automatic collection of browser user agent by the SDK.

- This release also deprecates the Cart API. The Cart API was originally designed to maintain and hold on to product objects to be appended automatically to Commerce events. Over time we have found it to be better practice for the hosting app to maintain shopping cart state rather than the mParticle SDK. In place of the Cart API, please include all of the applicable product objects with each Commerce event.

### Kits

- Updates for iOS 13

## 7.12.3

- This release fixes a typo that caused `MPEvent` attributes to return nil if the deprecated `info` property was used. Due to our kits not yet having been updated to use the new property name, this was resulting in empty event attributes dictionaries being forwarded to kits.

## 7.12.2

- This release fixes Commerce events collected over the WKWebView bridge. Previously, the mapping of Web SDK-defined product-actions to Apple SDK product-actions was incorrect.

## 7.12.1

### Core

- This release rolls back a change to the `MPEventType` enum that caused problems with Swift compatibility and adds Swift unit tests to ensure this API remains stable going forward.

- Guard against potential crash if null product array is received from JS webview integration

### Kits

- None

## 7.12.0

## mParticle Media SDK

This release introduces support for the [mParticle Apple Media SDK](https://github.com/mParticle/mparticle-apple-media-sdk)!

Media tracking capabilities have been added by creating a separate module that you can add to your project in addition to the core SDK.

For more details, see the Media SDK repository: https://github.com/mParticle/mparticle-apple-media-sdk

### Other items

- You may notice that our main `MParticle#logEvent:` API has been changed to take a different type of parameter. This should not affect your code, except you can now pass commerce events to that method in addition to `MPEvent` objects.

- This release also includes a change to improve session management in cases where the background timer was not allowed to run by the OS.

## 7.11.0

## iOS 13 Official Support

### Push Registration

If you are collecting push registration tokens and using them for server-side integrations, this is a _critical update_. If you are only registering for push via kits (such as Braze), you can use iOS Braze kit 7.10.7 or later with iOS 13.

### UIWebView and User Agent Collection

Support for UIWebView has been removed. User agent collection has been disabled in this release. You may manually supply the user agent to the MParticleOptions object on SDK initialization if required.

## 7.10.5

## Core

- Ensure user attributes are filtered on FilteredMParticleUser
- Simplify APIs and options used to start the SDK

## Kits

- Braze - Update API usage for endpoint and location
- Firebase - Standardize custom attribute keys and values
- Adobe - Fix linker error if modules are disabled

## 7.10.4

## Critical Bug Fixes

This release fixes a critical bug in SDK versions 7.8.6 and later where uploads could be prematurely deleted if the network request failed due to the device being offline.

This release also fixes a crash while migrating the SDK's internal database. The crash occurs for apps that had opted into manual-session tracking in a previous version of the SDK, and then upgraded to the latest version of the SDK.

## Core

- Bugfix for upload response processing
- Fix session id migration for messages and uploads

## Kits

- Appboy - Update endpoint override logic

## 7.10.2

## Core

Note: To ensure proper validation, this release updates the userIdentities property of MPIdentityApiRequest to be an immutable dictionary.

If you happened to be modifying this dictionary directly, you will need to update your code to call setUserIdentity:identityType: instead.

- Don't allow direct mutation of request identities
- Guard against nil events

## Kits

- Button - Update kit to use Button Merchant Library

## 7.10.1

## Core

- Update for Xcode 11
- Respect max age expiration for configuration requests

## Kits

- Update Urban Airship import statements

## 7.10.0

This release introduces support for user alias requests.

Aliasing allows you to copy data from one user to another, typically for the purpose of building audiences that include actions a user may have taken before they logged in.

This release also adds properties to a user that indicate when this user was first or last seen by the SDK. Getting the list of all users known to the SDK now sorts by the last time each user was seen.

## Core

- Add support for sending user alias requests
- Move sessionTimeout to MParticleOptions
- Guard against unexpected radio technology values
- Implement Inspector protocol
- Reachability improvements

## Kits

- Apptentive - Add ability to delay Apptentive SDK initialization
- Radar - Minor tracking updates

Minor changes have been made across the kits to bring source indentation and license/readme/podspec files into consistency.

## 7.9.2

## Core

- Fix legacy openURL method forwarding to kits
- Fix static code analytics warnings

## Kits

- None

## 7.9.1

## Core

- None

## Kits

### Pilgrim kit

We've released an integration with Foursquare Pilgrim! Docs will be published soon--in the meantime you can check out the [source code here](https://github.com/mparticle-integrations/mparticle-apple-integration-pilgrim).

### OneTrust kit

We have also released an integration with OneTrust! Check out the [docs here](https://docs.mparticle.com/integrations/onetrust/event/) and the [source code here](https://github.com/mparticle-integrations/mparticle-apple-integration-onetrust).

- Leanplum - Add device id setting
- Optimizely - Update Optimizely SDK to 3.0

## 7.9.0

## Core

### Session tracking update

This release updates the mechanism whereby the SDK tracks user sessions.

Previously the SDK would start a session whenever an event was received, even if the event was triggered when processing a background push or location update.

The SDK now measures sessions based on user engagement i.e. when the app is in the foreground and visible to the user.

In the past the SDK would make special accommodations for apps that have long running background sessions due to use of location or background audio, in that sessions would continue even when the app remained in the background for an extended period of time. As of this release, this behavior has changed so that the session ends when the app is backgrounded even if, for example, background audio is still playing.

We have also introduced new APIs to manually begin and end sessions, so that you may customize this behavior if necessary.

Finally, this release also addresses an issue where session end messages may not have been created after the app was forcibly killed.

- Update kit configuration validation
- Update Modify API Response
- Cleanup unused macros and update setting for extensions

## Kits

- Appboy - Update configuration error checking
- Clevertap - Update CleverTap SDK to 3.4.1
- Iterable - Fix crash if no webpage URL from continueUserActivity
- UrbanAirship - Update UrbanAirship SDK to 10.1

## 7.8.6

## Core

- Add new webview bridge support
- Fix kit queue log messages when no kits included
- Fix potential crash when uploading a large backlog of messages

## Kits

- Optimizely - Update data file interval key

## 7.8.5

## Core

- None

## Kits

### Google Analytics for Firebase Kit

We've released an integration with Google Analytics for Firebase! Check out the [docs here](https://docs.mparticle.com/integrations/firebase/event/) and the [source code here](https://github.com/mparticle-integrations/mparticle-apple-integration-google-analytics-firebase).

## 7.8.4

## Core

This release helps make our AppDelegate proxy mechanism more transparent by allowing KVO/KVC messages to pass through to the original AppDelegate as expected. It also cleans up a few analyzer warnings that were introduced and removes some validation code that could interfere with partner kit development or certain customer use cases.

- Fix analyzer warnings
- Fix AppDelegate KVO when proxying is enabled
- Remove MPKitInstanceValidator

## Kits

- ComScore - Add tvOS support

## 7.8.3

## Core

- Add new and updated existing integration attribute APIs
  - Allow integration attributes to be set for any ID (not just known kit IDs)
  - Add a public query API for specific integration attributes by ID
  - Rename the private usages and APIs from kitCode to integrationId

- Fix a potential hang that could occur if Apple Search Ads timed out

## Kits

- None

## 7.8.2

## Core

- Fix kit identity forwarding

If the mpid did not change, we were not forwarding identity events to kits. This change ensures that we are always forwarding identity events to our kits by removing the early return and restructuring the code for clarity in the future.

## Kits

- Optimizely - Update for tvOS

## 7.8.1

## Core

- Updates retry logic for collecting Apple Search Ads and introduces an option to disable collection.

## Kits

### Responsys Kit

We've released an integration with Oracle Responsys! Check out the [docs here](https://docs.mparticle.com/integrations/oracle-responsys/event/) and the [source code here](https://github.com/mparticle-integrations/mparticle-apple-integration-responsys).

## Static Framework updates

We've marked several kits as static frameworks to make them usable with CocoaPods `use_frameworks!`:

- Appsee
- Apteligent/Crittercism
- Instabot
- Kahuna
- Kochava
- Radar
- Taplytics

## 7.8.0

## Core

- Introduced an API to query for the "Device Application Stamp": `MParticle.sharedInstance.identity.deviceApplicationStamp`
- Added Custom Flag support to `MPCommerceEvent`

## Kits

### Optimizely Kit

We've released an integration with Optimizely! Check out the [docs here](https://docs.mparticle.com/integrations/optimizely/event/) and the [source code here](https://github.com/mparticle-integrations/mparticle-apple-integration-optimizely).

## 7.7.5

## Critical Bug Fix

This release contains a bug fix for a regression present in SDK versions 7.7.3 and 7.7.4. The issue only affects customers using client-side "kit" integrations. For these customers, events are sent as duplicates to each integration. If your app is on an impacted SDK, you can use mParticle's server-side filtering features to prevent events from being sent until you can upgrade to SDK 7.7.5 or later.

## Core SDK Updates

### Carthage binary artifacts

In addition to directly attaching binary artifacts to GitHub releases,
we will be providing Carthage json manifest files in the root of each repo
that supports Carthage.

This helps support the use of some command line flags (like --no-use-binaries)
that may not otherwise work properly with certain kits (e.g. Braze/mParticle-Appboy)

Please note that due to the required sequence of steps for the release process,
the json files will be generated and published prior to the artifacts being
uploaded, so the links in the json files may be invalid for a short period of time
after initially being committed.

### Updated SDK limits

The SDK no longer limits the size of non-array event attribute values to 255 characters,
lengths of up to 4096 characters are now supported.

Some obsolete limits have been removed.

### New SDK limits

Add limits for message, batch size

This release results in messages larger than 100K being dropped.

If your log level is set to Error or higher, a message will be logged
when this occurs.

This release also limits the total message bytes and total number
of messages that can be packed into each batch.

However, these batch-level limits will not result in dropped data
since the SDK will enforce the limits by producing smaller batches.

### Disable kits for Anonymous Users

You can now control which kits are enabled and disabled based on a user's "logged in" state. A common use case would be to initialize a given kit for non-anonymous (logged in) users. Navigate to a kit's connection settings in your mParticle dashboard to give this a try.

- Mark user segments API deprecated
- Fix kit location forwarding

## Kit Updates

- Appboy - Bugfix for in app message delegate
- AppsFlyer - Mark as static_framework to support `use_frameworks!`
- Update Taplytics to 2.33.0

## 7.7.2

## Core SDK Updates

- Fix a bug where webview events with an encoded slash in the event info were being dropped
- Fix retain cycles in MPConnector

## Kit Updates

### Kochava

- Ensure log level from config is always respected, not overridden by environment
- Don't set Kochava delegate unless retrieveAttribution setting is turned on
- Remove use of undocumented isNewUser flag

## 7.7.1

## Core SDK Updates

- Fix Reachability bug where we were incorrectly reporting users as being on wifi when they were actually using mobile data

## Kit Updates

- Kochava - Add support for mParticle Attribution API

## 7.7.0

## Core SDK Updates

- We've cleaned up and addressed several bugs around automatic push-notification event tracking.
- Several new APIs have also been introduced to control the tracking of push notifications. You can now manually log that a push has been received or opened. You can also disable the automatic collection of those two events via the MParticleOptions "trackNotifications" property.
- We've also addressed an issue whereby NSNull is passed to the legacy, pre-IDSync kit APIs as several kits, such as Branch, were unable to handle NSNull.

## Kit Updates

### Taplytics Kit

The Taplytics kit has been released with much help from the Taplytics team!

## 7.6.0

## Core SDK Updates

- Updates for better iOS 12 and Xcode 10 support. We upgraded to NSSecureCoding and silenced other deprecation warnings to maintain support for older iOS versions.
- Code cleanup and additional unit tests for session notifications

## Kit Updates

- Update Radar kit
- Add Appsee kit

## 7.5.7

## Core SDK Updates

- Simplify backend attribute tests
- Update readme for Localytics Carthage support
- Prevent non-modular include error
- Fix potential crash if called with nil identity

## Kit Updates

- None

## 7.5.6

## Core SDK Updates

- Update JS snippet to initialize webview
- Enable undefined behavior sanitizer for unit tests
- Silence sanitizer for hashing
- Fix validation for set user tag
- Allow disabling location tracking using ifdef

## Kit Updates

- Branch: Fix mapping of events to Branch events

## 7.5.5

## Core SDK Updates

- Allow querying the SDK for session ID

## Kit Updates

- Branch: Handle deep links at app startup

## 7.5.4

## Core SDK Updates

- Update the order of forwarding identities to kits

## Kit Updates

- Braze (mParticle-Appboy): Implement modify and login MPKitProtocol methods. This ensures that users are assigned the correct email address when sharing the same device.

**Warning**: You must be using version 7.3.0 or later of the core SDK in order to use this version of the Braze kit.

## 7.5.3

## Core SDK Updates

- None

## Kit Updates

- AppsFlyer: Map MPCommerceEvent product SKUs to af_content_id
- Localytics: Add Carthage support

## 7.5.2

- This release updates the `mParticleSessionDidBeginNotification` and `mParticleSessionDidEndNotification` notifications to contain the session GUID rather than the SQLite autoincrement ID. This GUID will match the GUID that is communicated via mParticle's server-to-server integrations.
- This release also updates the UIApplication `openURL` signature exposed by the SDK to be more compatible with Swift.

## 7.5.1

- This release completely removes the SDK's primary UIApplication termination listener. Prior to this change, the SDK could prevent process termination while it was performing several cleanup activities.

## 7.5.0

### iOS 12 beta and iOS 12 support

This release updates the SDK to handle several changes present in the latest beta builds of Xcode 10 and iOS 12.

## 7.4.2

- This releases addresses several synchronization issues with internal SDK properties that could lead to crashes.

## 7.4.1

- This releases updates the SDK's UIAppication termination handler to perform operations sychronously. This handler is used to capture the latest device state prior to app force-closes such that subsequent uploads are accurate. Doing this sychronously on the main thread is required to avoid undefined behavior due to iOS process destruction.

## 7.4.0

- This release is a follow up to version 7.3.11 and moves all kit APIs invocations to the main thread rather than the mParticle SDK's message queue.

## 7.3.13

- This release updates the timing of when user identities are set on the MParticleUser object. This makes it so that once an identity callback is returned, the provided MParticleUser object has the most up-to-date identities present and queryable.

## 7.3.12

- This release addresses a migration-crash for customers upgrading from version 6 of the SDK and who are using the SDK's crash-detection APIs.
- This release also adds an appledoc plist to source such that the Appledocs can be generated more easily. We also host the Appledocs on the mParticle documentation site: https://docs.mparticle.com/developers/sdk/ios/appledocs/index.html

## 7.3.11

- This release ensures that kits are always started on the main thread rather than the SDK's internal serial queue. Kits will still not be started sychronously when calling `MParticle.start`, but they will be initialized on the main thread on a later run-loop.

## 7.3.10

- This release updates the SDK's app extension support. The `MPARTICLE_APP_EXTENSIONS` flag is no longer necessary and the SDK will determine if it's running in an app extension based off the `appex` suffix in the app bundle.

## 7.3.9

- This release addresses warnings due to the Xcode main thread checker and adds additional synchronization for internal properties that are accessed acrossed threads.

## 7.3.8

## Core SDK Updates

- This release fixes an issue where uploads could be delayed until app background

## Kit Updates

- Kochava: Fix user identity usage to conform to the latest `FilteredMParticleUser` APIs

## 7.3.7

### Core SDK Updates

#### GDPR Consent Management

The SDK can now dynamically enable and disable kits based on the current user's ConsentState, for GDPR and any other regulation. This lets you enable or disable individual kits only if a given Consent purpose or purposes have been granted or rejected by the user.

##### Additional Updates

- New NetworkOptions API letting you customize SSL pinning and SDK endpoints.
- Ability to query for all users that the SDK has tracked locally on the device.
- Bugfix to address simulator reachability issues

### Kit Updates

- Leanplum: Fix user identity query to conform to the latest `FilteredMParticleUser` APIs

## 7.3.6

- This release updates the SDK's SQLite connection to allow for full multi-threaded access. The SDK does not generally access SQLite outside of a single serial queue, but in certain situations it will and could have potentially caused a crash due to simultanous access.

## 7.3.5

- This release fixes potential SQLite crashes caused by multi-threaded SQLite access caused by the SDK's significant time-change listener.
- This release addresses a potential crash or error log caused by kits that implement the attribution API and return a nil attribution result.

## 7.3.4

- This is a **critical** bug fix release. Prior to this, the SDK would upload duplicate kit forwarding statistics. These statistic do not impact forwarding - but they populate the mParticle Event Forwarding dashboard. This change is crucial for proper reporting as well as reducing the amount of SDK SQL storage and upload payload size.

## 7.3.3

- This release makes a change to the KitProtocol to remove the `onUserIdentified` API.

## 7.3.2

This release replaces the previous release 7.3.1, addressing a crash that can occur on startup when certain configuration settings are present.

The following changes from 7.3.1 are also included:

Addresses an issue where configuration could be purged by the OS on low disk space devices and cleans up some compiler warnings.

Updates the Branch kit with support for Branch's v2 event tracking APIs, collecting search ads attribution and various other improvements.

## 7.3.1

- This release moves kit configuration cache into NSUserDefaults to ensure it is not deleted on devices with low storage space.

## 7.3.0

- This release introduces a series of enhancements to the SDK to ensure that all database and filesystem operations are performed off of the main thread. The SDK's internal message queue is now relied on for all operations.

## 7.2.1

This release optimizes SDK startup time by deferring or avoiding expensive operations that otherwise were taking place during SDK start.

In addition, it introduces an option to start kits asynchronously.

Here are a few important notes about this release:

- If you are using the Adjust kit, you must update to version 7.2.1 of the kit in coordination with this update to the core SDK. Otherwise your Adjust environment will not be set properly.
- The SDK no longer automatically disables logging in production. The default log level is now set to "none". If you increase the log level for your development builds, please ensure that change does not get compiled into the release version of your app.
- App delegate proxying was incorrectly disabled by default. This has been fixed.
- The SDK now collects user agent by default

## 7.2.0

This is a _high priority_ update for all users of SDK v7. This update:

- Ensures database migrations from v6 to v7 occur on a background thread.
- Reduces the amount of data that is migrated.
- Simplifies batch upload creation and session deletion logic to ensure the SDK's database is fully cleared when appropriate.

## 7.1.5

### Core SDK Updates

- Avoid blocking the main thread while migrating the database
- Clean up analyzer warnings

### Kit Updates

- None

## 7.1.4

### Core SDK Updates

- None

### Kit Updates

- Leanplum

#### Leanplum Email Campaigns

The Leanplum kit has been updated to set "email" as a user attribute on the Leanplum SDK to enable Leanplum email campaigns. If you would not like to send email to Leanplum, you may filter email to Leanplum via the mParticle Filters UI.

## 7.1.3

### Core SDK Updates

**This SDK release is a required update for all customers who are migrating from v6.**

It fixes an issue where migrated user identities were not being included when building the initial identity request.

### Kit Updates

- None

## 7.1.2

### Core SDK Updates

- Cache user agent until OS version changes
- Fix Nil User Identity Issue

This release optimizes the capture of user agent to only happen when the OS version changes.

### Kit Updates

- None

## 7.1.1

### Core SDK Updates

- Avoid requesting config before start

This release fixes a bug where the SDK could trigger a call to config before start was called.

### Kit Updates

- None

## 7.1.0

# IDSync

Version 7.1.0 is the first non-beta release of the new mParticle IDSync framework. It contains many new features as well as breaking changes:

- New Identity APIs allowing custom IDSync "strategies" per customer.
- Included in the new APIs is a `MParticleUser` object, as well as the new APIs for `login`, `logout`, `modify`, and more! [You can read more about the new Identity APIs here](https://docs.mparticle.com/developers/sdk/ios/identity).
- `MParticleOptions` object for explicit SDK configuration.
- New "Attribution" API, which replaces the former "deferred deeplink" API.

## Migrating from SDK v6

Prior to upgrading to version 7, your mParticle org **must** be provisioned with an Identity Strategy. Please contact the mParticle Customer Success team at support@mparticle.com.

The new SDK contains multiple breaking API changes. To learn how to migrate your existing code, please [reference the iOS migration guide](https://docs.mparticle.com/developers/sdk/ios/getting-started#upgrade-to-version-7-of-the-sdk).

## 7.0.9

### Core SDK Updates

This release updates MPIdentityApiRequest by removing the copyUserAttributes setting, and adding an optional onUserAlias block. By setting this block on your request, you can copy user attributes per your business logic from one user to the next. You can also copy object from the user's cart.

### Kit Updates

- Update AppsFlyer with new attribution API
- Update BranchMetrics with new attribution API
- Update Button with new attribution API
- Update Iterable with new attribution API
- Update Singular with new attribution API
- Update Tune with new attribution API
- Update BranchMetrics SDK to 0.20.2
- Update UrbanAirship kit with named user support

## 7.0.8

- [NEW] Introduce new deeplinking API

## 7.0.7

- [FIX] Allow concurrent internal modify requests

## 7.0.6

- [FIX] Ensure Identifying flag is flipped on API timeout

## 7.0.5

- [FIX] Fixes and enhancements to Identity API error callbacks

## 7.0.4

- [FIX] Remove MPUtils.h/m

## 7.0.3

- [FIX] Ensure the correct mpid is used in batches
- [FIX] Fix device application stamp

## 7.0.2

- [FIX] Propagate Identity API errors to original caller

## 7.0.0

- [NEW] New identity APIs

## 6.15.12

### Core SDK Updates

- Disable code coverage settings
- Limit how often config requests can be sent

### Kit Updates

- Update Appboy kit with simplified endpoint logic
- Update ComScore SDK to 5.0

## 6.15.11

### Core SDK Updates

- Delay deeplinking call to kits if necessary

### Kit Updates

- Update AppsFlyer kit to support onAppOpenAttribution
- Update AppsFlyer SDK to 4.8.0
- Update Branch SDK to 0.18.8

## 6.15.10

### Core SDK Updates

- None

### Kit Updates

- Fix Localytics SDK version

## 6.15.9

### Core SDK Updates

- None

### Kit Updates

- Update Localytics SDK version

## 6.15.8

### Core SDK Updates

- Set transaction attributes on kit purchase events

### Kit Updates

- Add Adobe kit

## 6.15.7

### Core SDK Updates

- None

### Kit Updates

- Update AppsFlyer kit to support checking for deep links
- Update UrbanAirship kit to add transaction id to purchase events

## 6.15.6

### Core SDK Updates

- Prevent deprecation warnings for iOS 11 deployment target

### Kit Updates

- Update Singular and Apptentive kits to support Carthage

## 6.15.3

### Core SDK Updates

- Remove Git submodules from the repo to address https://github.com/mParticle/mparticle-apple-sdk/issues/49

### Kit Updates

- Update Singular kit with fixes from the Singular team: https://github.com/mparticle-integrations/mparticle-apple-integration-singular/pull/4

## 6.15.0

### Core SDK Updates

- All kits repos are now git submodules within the core repository

### Kit Updates

- mParticle now support Singular (formerly Apsalar) via both a Kit and server-side integration!
- This release introduces a class method to `MPKitAppsFlyer` such that implementing apps can set the AppsFlyer tracker delegate.
- Update Kochava SDK to 3.2.0
- Update Appboy SDK to 3.0.0
- Update Branch SDK to 0.17.6

## 6.14.5

- [FIX] Fixes for Xcode 9 / iOS 11 and main thread checker
- [NEW] Remove category on NSUserDefaults

## 6.14.4

- [FIX] Ensure all server-side configuration settings are reloaded on every app-launch

## 6.14.3

- [FIX] Revert main thread error fix

## 6.14.2

- [FIX] Fix main thread error
- [FIX] Fix clang pragma
- [FIX] Remove check for notification hash

## 6.14.1

- [FIX] Retry and increase timeout for search ads

## 6.14.0

- [NEW] Add support for Skyhook
- [NEW] Add support for Iterable

## 6.13.3

- [FIX] Capture user agent in start, never in background

## 6.13.2

- [FIX] Fix clang static analyzer warnings

## 6.13.1

- [FIX] Support for [Radar](https://www.onradar.com) as a kit
- [FIX] Support for forcing SDK Environment on start-up

## 6.13.0

- [NEW] Handle eCommerce events from embedded js sdk
- [NEW] Optimize user identity and user attribute change messages
- [NEW] Sync user attributes and identities only once per kit

## 6.12.6

- [FIX] Force refresh the config cache when a kit configuration is absent

## 6.12.5

- [NEW] Use mutable copy of string when setting a user attribute key

## 6.12.4

- [NEW] Include latitude and longitude in session start events
- [NEW] Allow for environment override even for prod apps
- [FIX] Reporting of commerce events when originated from a custom mapping

## 6.12.3

- [FIX] Execute projection when the commerce event has no mapped attributes

## 6.12.2

- [NEW] Remove eTag when app version or build changes
- [FIX] Enumeration to generate upload batches is done non-concurrently

## 6.12.1

- [FIX] A try/catch block added to serialization of MPMessage. Moreover, further conditions were added to assure the values being handled by the MPUploadBuilder are valid

## 6.12.0

- [NEW] Support for [Radar](https://www.onradar.com) as a kit
- [NEW] Retrieve kit instance asynchronously with a block. Use `- (void)kitInstance:(NSNumber *)kitCode completionHandler:(void (^)(id _Nullable kitInstance))completionHandler;` to retrieve a kit instance. The block will be called immediately if the kit is already initialized, or will be called asynchronously as soon as the kit becomes initialized
- [NEW] Lighter SDK. New Year, new resolution, the core SDK has gone on a diet. Stay tuned, more to come
- [FIX] Fix location getter and nullability notation

## 6.11.2

- [NEW] Set location without the need to call `beginLocationTracking`
- [FIX] Upload data immediately on first application launch

## 6.11.1

- [NEW] Queue launch parameters. The app notification handler now takes advantage of the forwarding queue mechanism. If kits have not been initialized yet (config not received from server), the data will be held in a queue and once the configuration has been received and kits initialized, the queued items are replayed to kits

## 6.11.0

- [NEW] Support for [Reveal Mobile](http://www.revealmobile.com/) as a kit
- [NEW] Wrap the capture of the user-agent in a try/catch
- [FIX] Adjust CommerceEvent property serialization: currency, screen name, and non-interactive are now located at the root of serialized CommerceEvent messages
- [FIX] Simplify session management when app becomes active

## 6.10.5

- [FIX] Increment user attribute when not set previously
- [FIX] Runtime iOS 10 verification of push notifications

## 6.10.4

- [FIX] Fix potential race condition beginning sessions
- [FIX] End background task when batches are finished

## 6.10.3

- [FIX] Fix crash when an app is being force quit.

## 6.10.2

- [FIX] Remove the use of generics from the `checkForDeferredDeepLinkWithCompletionHandler:` method. The received parameter signature is now `NSDictionary`, previously it was `NSDictionary<NSString *, NSString *>`

## 6.10.0

- [NEW] Collect attribute details from search ads
- [FIX] Compare custom mapping keys in a case insensitive manner
- [FIX] Convert event attributes to <string, string> prior to matching custom mappings
- [FIX] Generate the upload batch when the app is terminated by the user or OS. This way app version and build will always be correctly attributed to app events

## 6.9.0

- [NEW] Support for [Apptimize](https://apptimize.com) as a kit
- [NEW] Collect whether Daylight Savings Time is enabled
- [NEW] Add notification for when the SDK has finished initializing. Add a flag property indicating whether the SDK has been initialized (KVO compatible)

## 6.8.0

- [NEW] Support for [Leanplum](https://www.leanplum.com) as a kit
- [NEW] When a user identity changes a new type of message is added to the batch to be uploaded to the server. This allows for greater control to inform partners about which user identities were set/present at the moment an app event is logged

> You will need for this SDK update:
>
> - Xcode 8 or later
> - CocoaPods 1.1.0.rc.2 or later

## 6.7.2

- [FIX] When a user attribute changes (new, update, or delete) a new type of message is added to the batch to be uploaded to the server. This allows for greater control to inform partners about which user attributes were set/present at the moment an app event is logged

## 6.7.1

- [FIX] Timing of logged events: Events (both app events and commerce events) now have a timestamp property, which gets populated automatically by the SDK, when an event is logged prior to the SDK being fully initialized. If set, this property will override the timestamp of messages when they are about to be persisted

## 6.7.0

- [NEW] Custom mappings now support more advanced matching schemes
- [NEW] Support for [Urban Airship](https://www.urbanairship.com) as a kit

## 6.6.1

- [FIX] A newly introduced class was missing from the tvOS Xcode target

## 6.6.0

- [NEW] Kits can now pass integration attributes back to the core SDK

## 6.5.0

- [NEW] Support for [Primer](https://goprimer.com) as a kit

## 6.4.0

- [NEW] Support for [Apptentive](http://www.apptentive.com) as a kit
- [NEW] MParticleConfig.plist option to opt in/out of automatic silent notification registration. See [mParticle Docs](http://docs.mparticle.com/#apple) for details

## 6.3.0

- [NEW] Add the customerId user identity as an event attribute when forwarding to AppsFlyer
- [NEW] Add new methods to the kit protocol to forward user notification related info to kits
- [NEW] Config optional flag to send the session history batch (reducing the amount of data sent over to mParticle)
- [NEW] Opt-in to always try to collect the IDFA
- [NEW] Add continueUserActivity to the public SDK API (Pull Request submitted by twobitlabs)
- [FIX] Guarantee that launch options in AST messages to contain only string parameters

## 6.2.0

- [NEW] Support for [Button](https://www.usebutton.com) as a kit
- [FIX] Server configuration override of crash report initialization is restored

## 6.1.0

- [NEW] User attributes can now take arrays as values. The array of values is associated with a user attribute key. The list of all user attributes can be retrieved using the new `userAttributes` property

## 6.0.7

- [FIX] Filter transaction attributes in commerce events
- [FIX] Expand the scope of MPAppDelegateProxy to handle protocol conformance and class hierarchy matching
- [FIX] Fix static analysis flags
- [FIX] Add clang pragmas to remove warnings

## 6.0.6

- [FIX] Using a string constant (iOS 9 or above) or a string literal (iOS 8 or below) to log a deep-linking event

## 6.0.5

- [FIX] Add additional checks for iOS 9 symbols

## 6.0.4

- [FIX] More consistent handling of kit initialization and sampling

## 6.0.3

- [FIX] Expose some files for use by kits
- [FIX] Add nil check and prevent modifying while enumerating

## 6.0.2

- [FIX] Set the kits initialized flag only if persisted kits have been initialized

## 6.0.1

- [FIX] Correct a condition determining whether variables were valid

## 6.0.0

- [NEW] We are introducing the ability to implement extensions for the mParticle SDK. Kits have been the first component to take advantage of this new and more powerful architecture
- [NEW] A queue was added to hold events to be forwarded to kits until the first configuration is received from the server and kits are initialized
- [NEW] Added support for Carthage
- [NEW] Maximum user attribute value length has been extended to 4096 characters
- [FIX] Restored unit tests for each of the platforms

## 5.5.2

- [NEW] Stripping `$` from event attributes when forwarding to Appboy
- [FIX] Updated the `podspec` to include paths and flags required to build kits

## 5.5.1

- [NEW] Added Branch Metrics support for received push notifications
- [NEW] Renamed the `MPLogLevel` enum to `MPILogLevel`. The renamed values are: `MPILogLevelNone`, `MPILogLevelError`, `MPILogLevelWarning`, `MPILogLevelDebug`, and `MPILogLevelVerbose`

## 5.5.0

- [NEW] Unification of the SDKs. Now the iOS and tvOS SDKs are combined into one single SDK. Support for more platforms will be coming in the future
- [NEW] Updated Kahuna kit
- [NEW] Conforming to the RFC 6585 HTTP status code 429, `Retry-After` response header

## 5.4.2

- [NEW] Validating the data type in event custom flags. Making sure that the array of flags is an array and that it only contains string items in it
- [FIX] Do not forward push information to Kahuna if the app was launched as a result of a user tapping on a push notification, since their SDK is already capturing the contents of the notification. There is no impact on data forwarding/counting/reporting, this just prevents a Kahuna delegate method from being called twice

## 5.4.1

- [NEW] Expanded the Branch Metrics kit to handle `openURL` and `continueUserActivity`
- [NEW] Custom mapping between mParticle and Appboy user attributes
- [FIX] Fixed duplicate forwarding of a push notification when launching an app by tapping on a remote notification
- [FIX] Fixed the representation of custom attributes in commerce event product impressions
- [FIX] Fixed the predicate filtering active kits
- [FIX] Fixed the formatting of event attributes in `logError`
- [FIX] Correct the expected data type for configuring custom dimensions in Localytics

## 5.4.0

- Support for [Tune](https://www.tune.com/) as a kit
- Verifying whether obtained 3rd party custom module values are a supported data type

## 5.3.2

- Updated the nullability notation for handleActionWithIdentifier
- Deferring the execution of the code in the ApplicationDidFinishLaunching to the next run-loop as a workaround to a bug in the Sqlite implementation

## 5.3.1

- Determining whether to forward an app delegate call to the old deep-linking method
- Forwarding event attributes as user attributes to Appboy

## 5.3.0

- Support for [AppsFlyer](https://www.appsflyer.com) as a kit
- Implementation of filter by event attribute value
- Preventing session history batch being sent when data is ramped

## 5.2.3

- Indirect instantiation of Kochava to allow it to work in the mParticle SDK with dynamically linked frameworks, `use_frameworks!`, bitcode, and static libraries

## 5.2.2

- Updated the podspec and README to allow for the utilization of `use_frameworks!` and the mParticle SDK
- Fixed an overloaded start method that was overriding the running environment parameter

## 5.2.1

- Fixing the location of the Wootric subspec

## 5.2.0

- Support for [Wootric](https://www.wootric.com) as a kit
- Broadcast of the session start notification may incur a delay if the SDK is being started
- Renamed MPConstants to MPIConstants

## 5.1.6

- Verifying the boundaries of eCommerce currency values to avoid numbers represented using scientific notation
- Early detection of kit configuration change when migrating from SDK 4.x to 5.x
- Reporting the app key in the request header

## 5.1.5

- Replaced NSTimer with dispatch_source_t with positive results minimizing the use of energy
- Refactored class files adding the MP prefix

## 5.1.4

- Adopted Lightweight Generics
- Fixed a bug reporting active kits
- Enforcing the data type of eCommerce numeric values

## 5.1.3

- Adopted the Objective-C Nullability syntax
- Serializing kit configurations rather than kit instances
- Defined default subspecs
- New and updated unit tests

## 5.1.2

- Using asynchronous validation for authenticity of certificates

## 5.1.1

- Each commerce event action is dealt with in an action-by-action basis for Kahuna
- Fixed a bug expanding and forwarding events to kits with no support to eCommerce events

## 5.1.0

- Support for [Crittercism](http://www.crittercism.com) as a kit
- Crash reporter has been implemented as an optional subspec
- Validating the authenticity of network requests by alternative means to avoid errors raised by 3rd party SDKs mutating and proxying mParticle's original object performing the request
- Removed legacy semaphores from network connections
- Fixed a bug referencing commerce event names

## 5.0.2

- Fixed a bug about events with no attributes not being forwarded to kits

## 5.0.1

- Migrated Unit Tests from SDK version 4.x to 5.x
- Added support to the new iOS 9 application:openURL:options: app delegate method
- Fixed a bug migrating data when the database structure changes

[unreleased]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.11.0...HEAD
[9.11.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.10.1...v9.11.0
[9.10.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.9.1...v9.10.1
[9.10.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.9.1...v9.10.0
[9.9.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.9.0...v9.9.1
[9.9.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.8.2...v9.9.0
[9.8.2]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.8.1...v9.8.2
[9.8.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.8.0...v9.8.1
[9.8.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.6...v9.8.0
[9.7.6]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.5...v9.7.6
[9.7.5]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.4...v9.7.5
[9.7.4]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.3...v9.7.4
[9.7.3]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.2...v9.7.3
[9.7.2]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.1...v9.7.2
[9.7.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.7.0...v9.7.1
[9.7.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.6.1...v9.7.0
[9.6.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.6.0...v9.6.1
[9.6.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.5.1...v9.6.0
[9.5.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.5.0...v9.5.1
[9.5.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.4.3...v9.5.0
[9.4.3]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.4.2...v9.4.3
[9.4.2]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.4.1...v9.4.2
[9.4.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.4.0...v9.4.1
[9.4.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.5...v9.4.0
[9.3.5]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.4...v9.3.5
[9.3.4]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.3...v9.3.4
[9.3.3]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.2...v9.3.3
[9.3.2]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.1...v9.3.2
[9.3.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.3.0...v9.3.1
[9.3.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.2.2...v9.3.0
[9.2.2]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.2.1...v9.2.2
[9.2.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.2.0...v9.2.1
[9.2.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.1.0...v9.2.0
[9.1.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.0.1...v9.1.0
[9.0.1]: https://github.com/mParticle/mparticle-apple-sdk/compare/v9.0.0...v9.0.1
[9.0.0]: https://github.com/mParticle/mparticle-apple-sdk/compare/v8.44.4...v9.0.0
