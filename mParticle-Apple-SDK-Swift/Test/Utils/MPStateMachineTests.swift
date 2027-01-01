import ObjectiveC.runtime
import UIKit
import XCTest
@testable import mParticle_Apple_SDK_Swift

final class MPStateMachineTests: XCTestCase {
    private var connector: MPUserDefaultsConnectorMock!
    private var userDefaults: MPUserDefaults!
    private var state: MPStateMachinePRIVATE!

    override func setUp() {
        super.setUp()
        connector = MPUserDefaultsConnectorMock()
        userDefaults = MPUserDefaults(connector: connector)
        state = MPStateMachinePRIVATE(userDefaults: userDefaults,
                                      connector: connector,
                                      messageQueue: .main,
                                      sdkVersion: "0.0.0",
                                      deploymentTarget: 0,
                                      buildSDK: 0)
    }

    override func tearDown() {
        userDefaults.resetDefaults()
        super.tearDown()
    }

    func testDetectEnvironmentOnSimulatorIsDevelopment() {
        #if targetEnvironment(simulator)
        XCTAssertEqual(MPStateMachinePRIVATE.detectEnvironment(), 1)
        #endif
    }

    func testEnvironmentOverride() {
        let previous = MPStateMachinePRIVATE.environment()
        MPStateMachinePRIVATE.setEnvironment(2)
        XCTAssertEqual(MPStateMachinePRIVATE.environment(), 2)
        MPStateMachinePRIVATE.setEnvironment(previous)
    }

    func testRunningInBackground() {
        let previous = MPStateMachinePRIVATE.runningInBackground()
        MPStateMachinePRIVATE.setRunningInBackground(true)
        XCTAssertTrue(MPStateMachinePRIVATE.runningInBackground())
        MPStateMachinePRIVATE.setRunningInBackground(false)
        XCTAssertFalse(MPStateMachinePRIVATE.runningInBackground())
        MPStateMachinePRIVATE.setRunningInBackground(previous)
    }

    func testDeviceTokenTypeFromProvisioningProfile() {
        XCTAssertEqual(MPStateMachinePRIVATE.deviceTokenType(fromProvisioningProfile: nil), "")
        XCTAssertEqual(
            MPStateMachinePRIVATE.deviceTokenType(
                fromProvisioningProfile: "<key>aps-environment</key><string>production</string>"
            ),
            Miscellaneous.kMPDeviceTokenTypeProduction
        )
        XCTAssertEqual(
            MPStateMachinePRIVATE.deviceTokenType(
                fromProvisioningProfile: "<key>aps-environment</key><string>development</string>"
            ),
            Miscellaneous.kMPDeviceTokenTypeDevelopment
        )
        XCTAssertEqual(MPStateMachinePRIVATE.deviceTokenType(fromProvisioningProfile: "unrelated"), "")
    }

    func testRampPercentage() {
        XCTAssertFalse(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: nil, deviceIdentifier: "id"))
        XCTAssertFalse(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: NSNull(), deviceIdentifier: "id"))
        XCTAssertTrue(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: 0, deviceIdentifier: "id"))
        XCTAssertFalse(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: 100, deviceIdentifier: "id"))
        XCTAssertFalse(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: -1, deviceIdentifier: "id"))
        XCTAssertFalse(MPStateMachinePRIVATE.dataRamped(applyingRampPercentage: NSNumber(value: Int.min), deviceIdentifier: "id"))
    }

    func testAliasMaxWindowDefaultsTo90() {
        state.configureAliasMaxWindow(NSNull())
        XCTAssertEqual(state.aliasMaxWindow, 90)
        state.configureAliasMaxWindow(30)
        XCTAssertEqual(state.aliasMaxWindow, 30)
    }

    func testAliasMaxWindowTreatsNonPositiveValuesAsMissing() {
        for days in [0, -5, -1e12, .nan] as [Double] {
            state.configureAliasMaxWindow(NSNumber(value: days))
            XCTAssertEqual(state.aliasMaxWindow, 90, "\(days)")
        }
    }

    func testAliasMaxWindowCapsVeryLargeValues() {
        state.configureAliasMaxWindow(NSNumber(value: 1e12))
        XCTAssertEqual(state.aliasMaxWindow, 36_500)
        state.configureAliasMaxWindow(NSNumber(value: Double.infinity))
        XCTAssertEqual(state.aliasMaxWindow, 36_500)
        state.configureAliasMaxWindow(NSNumber(value: 36_499))
        XCTAssertEqual(state.aliasMaxWindow, 36_499)
    }

    func testApplyTriggersAddsCommerceMessageType() {
        XCTAssertTrue(state.applyTriggers([
            RemoteConfig.kMPRemoteConfigTriggerEventsKey: ["event-hash"],
            RemoteConfig.kMPRemoteConfigTriggerMessageTypesKey: ["e", "pm"]
        ]))
        XCTAssertEqual(state.triggerEventTypes as? [String], ["event-hash"])
        XCTAssertEqual(state.triggerMessageTypes as? [String], ["cm", "e", "pm"])
    }

    func testApplyNullTriggersKeepsCommerceOnly() {
        XCTAssertTrue(state.applyTriggers(nil))
        XCTAssertNil(state.triggerEventTypes)
        XCTAssertEqual(state.triggerMessageTypes as? [String], ["cm"])
        XCTAssertFalse(state.applyTriggers(NSNull()))
        XCTAssertEqual(state.triggerMessageTypes as? [String], ["cm"])
    }

    func testOptOutPersistence() {
        XCTAssertFalse(state.optOut)
        state.optOut = true
        XCTAssertTrue(state.optOut)

        let reloaded = MPStateMachinePRIVATE(userDefaults: userDefaults,
                                             connector: connector,
                                             messageQueue: .main,
                                             sdkVersion: "0.0.0",
                                             deploymentTarget: 0,
                                             buildSDK: 0)
        XCTAssertTrue(reloaded.optOut)
    }

    func testSearchAdsInfoMapping() {
        let mapped = MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: [
            "attribution": true,
            "orgId": 12,
            "campaignId": 34,
            "conversionType": "Download",
            "clickDate": "2020-01-01",
            "adGroupId": 56,
            "countryOrRegion": "US",
            "keywordId": 78,
            "adId": 90
        ])
        let version = mapped?["Version4.0"] as? NSDictionary
        XCTAssertEqual(version?["iad-org-id"] as? String, "12")
        XCTAssertEqual(version?["iad-campaign-id"] as? String, "34")
        XCTAssertEqual(version?["iad-conversion-type"] as? String, "Download")
        XCTAssertEqual(version?["iad-ad-id"] as? String, "90")
    }

    /// Apple's documented payload for a non-attributed install carries only `attribution`. The
    /// eight absent keys have to be omitted: the ObjC original put them straight into a dictionary
    /// literal, which raises "attempt to insert nil object" on the first one.
    func testSearchAdsInfoMappingOfANonAttributedInstall() {
        let mapped = MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: ["attribution": false])
        let version = try? XCTUnwrap(mapped?["Version4.0"] as? NSDictionary)

        XCTAssertEqual(version?.count, 1)
        XCTAssertEqual(version?["iad-attribution"] as? Bool, false)
    }

    /// The five id keys were read with `-stringValue`, which NSString does not implement. They are
    /// converted only when they arrive as numbers, and passed through otherwise.
    func testSearchAdsInfoMappingOfStringTypedIdentifiers() {
        let mapped = MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: [
            "attribution": true,
            "orgId": "12",
            "campaignId": "34",
            "adGroupId": "56",
            "keywordId": "78",
            "adId": "90"
        ])
        let version = mapped?["Version4.0"] as? NSDictionary

        XCTAssertEqual(version?["iad-org-id"] as? String, "12")
        XCTAssertEqual(version?["iad-campaign-id"] as? String, "34")
        XCTAssertEqual(version?["iad-adgroup-id"] as? String, "56")
        XCTAssertEqual(version?["iad-keyword-id"] as? String, "78")
        XCTAssertEqual(version?["iad-ad-id"] as? String, "90")
    }

    func testSearchAdsInfoMappingDropsNullValues() {
        let mapped = MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: [
            "attribution": NSNull(),
            "orgId": NSNull(),
            "campaignId": NSNull(),
            "conversionType": NSNull(),
            "clickDate": NSNull(),
            "adGroupId": NSNull(),
            "countryOrRegion": NSNull(),
            "keywordId": NSNull(),
            "adId": NSNull()
        ])

        XCTAssertEqual((mapped?["Version4.0"] as? NSDictionary)?.count, 0)
    }

    func testSearchAdsInfoMappingRejectsANonObjectRoot() {
        XCTAssertNil(MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: nil))
        XCTAssertNil(MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: NSNull()))
        XCTAssertNil(MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: [1, 2]))
        XCTAssertNil(MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: "attribution"))
        XCTAssertNil(MPStateMachinePRIVATE.searchAdsInfo(fromAdAttribution: 7))
    }

    func testManualLatchPersistsAcrossMpIdChangeAndCachesInMemory() {
        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }
        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )

        XCTAssertFalse(state.isManualScreenLoggingLatched())
        XCTAssertFalse(state.isManualScreenLoggingLatched())
        XCTAssertFalse(state.isManualScreenLoggingLatched())
        XCTAssertEqual(userDefaults.latchReadCount, 1)

        state.recordNativeManualScreenLogging()
        state.recordNativeManualScreenLogging()
        state.recordNativeManualScreenLogging()
        XCTAssertEqual(userDefaults.latchWriteCount, 1)
        XCTAssertTrue(state.isManualScreenLoggingLatched())
        XCTAssertEqual(userDefaults.latchReadCount, 1)

        connector.currentMpId = 999
        XCTAssertTrue(state.isManualScreenLoggingLatched())

        let reloadedState = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertTrue(reloadedState.isManualScreenLoggingLatched())

        let expectedPrefix = (Bundle.main.bundleIdentifier ?? "") + "|"
        XCTAssertTrue(state.currentAppVersionToken().hasPrefix(expectedPrefix))
    }

    func testManualLatchIgnoresStaleAppVersionAndReplacesOnNewManualLog() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class PresentedSheetVC: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let buildVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let staleVersionToken = "\(bundleId)|\(shortVersion)-old|\(buildVersion)"
        userDefaults.setMPObject(staleVersionToken, forKey: "mp_auto_screen_manual_latch_version", userId: 0)

        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertTrue(staleVersionToken.hasPrefix(bundleId + "|"))
        XCTAssertNotEqual(staleVersionToken, state.currentAppVersionToken())
        XCTAssertFalse(state.isManualScreenLoggingLatched())

        state.enableAutoLogPageView = true
        state.setAutoScreenSkippedControllerPredicate { _ in true }

        let home = PresentingVC()
        let sheet = PresentedSheetVC()
#if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
#else
        sheet.modalPresentationStyle = .overCurrentContext
#endif
        sheet.stubbedPresenting = home
        home.stubbedPresented = sheet

        let homeSnapshot = MPScreenSnapshot(controller: home, scene: nil, isOverlay: false)
        let sheetSnapshot = MPScreenSnapshot(controller: sheet, scene: nil, isOverlay: false)
        let homeId = state.screenViewIdManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: homeSnapshot
        )
        XCTAssertNotNil(homeId)
        XCTAssertEqual(
            state.screenViewIdManager.resolvePlacementScreenViewId(optOut: false, snapshot: sheetSnapshot),
            homeId
        )

        state.recordNativeManualScreenLogging()
        XCTAssertTrue(state.isManualScreenLoggingLatched())
        XCTAssertEqual(
            userDefaults.mpObject(forKey: "mp_auto_screen_manual_latch_version", userId: 0) as? String,
            state.currentAppVersionToken()
        )

        let staleBuildToken = "\(bundleId)|\(shortVersion)|\(buildVersion)-old"
        userDefaults.setMPObject(staleBuildToken, forKey: "mp_auto_screen_manual_latch_version", userId: 0)
        let buildReloadedState = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertNotEqual(staleBuildToken, buildReloadedState.currentAppVersionToken())
        XCTAssertFalse(buildReloadedState.isManualScreenLoggingLatched())
    }

#if os(iOS)
    func testManualLatchIsDisabledInAppExtension() {
        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }
        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        let currentToken = state.currentAppVersionToken()
        userDefaults.setMPObject(currentToken, forKey: "mp_auto_screen_manual_latch_version", userId: 0)
        let writesBeforeExtension = userDefaults.latchWriteCount

        let selector = #selector(getter: Bundle.bundlePath)
        guard let method = class_getInstanceMethod(Bundle.self, selector) else {
            XCTFail("Expected Bundle.bundlePath method to exist")
            return
        }
        typealias BundlePathIMP = @convention(c) (AnyObject, Selector) -> NSString
        let originalIMP = method_getImplementation(method)
        let original = unsafeBitCast(originalIMP, to: BundlePathIMP.self)
        let block: @convention(block) (AnyObject) -> NSString = { receiver in
            if (receiver as? Bundle) === Bundle.main {
                return "/tmp/SyntheticExtension.appex"
            }
            return original(receiver, selector)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
        defer { method_setImplementation(method, originalIMP) }

        XCTAssertTrue(MPStateMachinePRIVATE.isAppExtension())
        XCTAssertFalse(state.isManualScreenLoggingLatched())
        state.recordNativeManualScreenLogging()
        XCTAssertEqual(userDefaults.latchWriteCount, writesBeforeExtension)
    }
#endif

    func testMintScreenViewIdUsesExplicitClaimControllerAndScene() {
        let detachedHost = UIViewController()
        let mintedId = state.mintOrAdoptScreenViewId(
            callerId: nil,
            controller: detachedHost,
            scene: nil
        )
        XCTAssertNotNil(mintedId)
        XCTAssertFalse(mintedId?.isEmpty ?? true)
    }

    func testClearScreenViewIdsAndOptOutDispatchDistinctAutoScreenEvents() {
        state.clearScreenViewIds()
        state.optOut = true
        XCTAssertEqual(connector.autoScreenEvents, [2, 7])
    }

    func testManualLatchDisablesAutoTrackingMatchingOnScreenViewIdManager() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class PresentedSheetVC: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }
        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )

        state.enableAutoLogPageView = true
        state.setAutoScreenSkippedControllerPredicate { _ in true }

        let home = PresentingVC()
        let sheet = PresentedSheetVC()
#if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
#else
        sheet.modalPresentationStyle = .overCurrentContext
#endif
        sheet.stubbedPresenting = home
        home.stubbedPresented = sheet

        let homeSnapshot = MPScreenSnapshot(controller: home, scene: nil, isOverlay: false)
        let sheetSnapshot = MPScreenSnapshot(controller: sheet, scene: nil, isOverlay: false)
        let homeId = state.screenViewIdManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: homeSnapshot
        )
        XCTAssertNotNil(homeId)
        XCTAssertEqual(
            state.screenViewIdManager.resolvePlacementScreenViewId(optOut: false, snapshot: sheetSnapshot),
            homeId
        )

        state.recordNativeManualScreenLogging()
        state.enableAutoLogPageView = true

        let postLatchId = state.screenViewIdManager.resolvePlacementScreenViewId(
            optOut: false,
            snapshot: sheetSnapshot
        )
        XCTAssertNotNil(postLatchId)
        XCTAssertNotEqual(postLatchId, homeId)
    }

    func testManualLatchUsesManualModeForExplicitSnapshotOnExpandedSDKController() {
        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }
        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )

        let didomiVC = Didomi.ConsentNoticeViewController()
        state.enableAutoLogPageView = true
        XCTAssertFalse(state.isManualScreenLoggingLatched())

        let autoSnapshot = MPScreenViewIdManager.snapshot(
            for: didomiVC,
            scene: nil,
            autoTrackingEnabled: true
        )
        XCTAssertTrue(autoSnapshot.isOverlay)
        XCTAssertNil(
            state.mintOrAdoptScreenViewId(
                callerId: nil,
                controller: didomiVC,
                scene: nil
            )
        )

        state.recordNativeManualScreenLogging()
        XCTAssertTrue(state.isManualScreenLoggingLatched())

        let mintedId = state.mintOrAdoptScreenViewId(
            callerId: nil,
            controller: didomiVC,
            scene: nil
        )
        XCTAssertNotNil(mintedId)

        let manualSnapshot = MPScreenViewIdManager.snapshot(
            for: didomiVC,
            scene: nil,
            autoTrackingEnabled: false
        )
        XCTAssertFalse(manualSnapshot.isOverlay)
        XCTAssertEqual(
            state.screenViewIdManager.resolvePlacementScreenViewId(
                optOut: false,
                snapshot: manualSnapshot
            ),
            mintedId
        )
    }

    func testShouldDeferEarlyPlacementsDefersUntilAutoLogPageViewApplied() {
        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        userDefaults.deleteConfiguration()
        defer { userDefaults.resetDefaults() }
        let state = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )

        XCTAssertFalse(state.enableAutoLogPageView)
        XCTAssertTrue(state.mp_shouldDeferEarlyPlacements())

        state.enableAutoLogPageView = false
        XCTAssertFalse(state.mp_shouldDeferEarlyPlacements())

        state.enableAutoLogPageView = true
        XCTAssertTrue(state.mp_shouldDeferEarlyPlacements())

        state.enableAutoLogPageView = false
        XCTAssertFalse(state.mp_shouldDeferEarlyPlacements())
    }

    func testShouldDeferEarlyPlacementsReadsPersistedConfigBeforeRestore() {
        let connector = MutableMpIdConnectorMock()
        let userDefaults = CountingUserDefaults(connector: connector)
        defer { userDefaults.resetDefaults() }

        let now = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            [RemoteConfig.kMPRemoteConfigFlagsKey: [RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: "False"]],
            eTag: "etag-off",
            requestTimestamp: now,
            currentAge: 0,
            maxAge: nil
        )
        let cachedOffState = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertFalse(cachedOffState.mp_shouldDeferEarlyPlacements())
        cachedOffState.enableAutoLogPageView = true
        XCTAssertTrue(cachedOffState.mp_shouldDeferEarlyPlacements())

        userDefaults.setConfiguration(
            [RemoteConfig.kMPRemoteConfigFlagsKey: [RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: "True"]],
            eTag: "etag-on",
            requestTimestamp: now,
            currentAge: 0,
            maxAge: nil
        )
        let cachedOnState = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertTrue(cachedOnState.mp_shouldDeferEarlyPlacements())
        cachedOnState.enableAutoLogPageView = false
        XCTAssertFalse(cachedOnState.mp_shouldDeferEarlyPlacements())

        userDefaults.setConfiguration(
            [:],
            eTag: "etag-empty",
            requestTimestamp: now,
            currentAge: 0,
            maxAge: nil
        )
        let cachedEmptyState = MPStateMachinePRIVATE(
            userDefaults: userDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )
        XCTAssertFalse(cachedEmptyState.mp_shouldDeferEarlyPlacements())
    }

    func testEnsureLaunchBookkeepingRecordedRunsOnceAcrossCallers() {
        let isolatedDefaults = MPBackendMemoryUserDefaults()
        let isolatedState = MPStateMachinePRIVATE(
            userDefaults: isolatedDefaults,
            connector: connector,
            messageQueue: .main,
            sdkVersion: "0.0.0",
            deploymentTarget: 0,
            buildSDK: 0
        )

        let group = DispatchGroup()
        let gate = DispatchSemaphore(value: 0)
        for _ in 0..<8 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                gate.wait()
                isolatedState.ensureLaunchBookkeepingRecorded()
                XCTAssertNotNil(isolatedDefaults[MPApplicationKeys.kMPAppInitialLaunchTimeKey])
                XCTAssertEqual((isolatedDefaults[MPApplicationKeys.kMPAppLaunchCountKey] as? NSNumber)?.intValue, 1)
                XCTAssertEqual(
                    (isolatedDefaults[MPApplicationKeys.kMPAppLaunchCountSinceUpgradeKey] as? NSNumber)?.intValue, 1
                )
                XCTAssertNotNil(isolatedDefaults[MPApplicationKeys.kMPAppUpgradeDateKey])
                group.leave()
            }
        }
        for _ in 0..<8 { gate.signal() }
        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)

        let mainDrained = expectation(description: "main queue startup block drained")
        DispatchQueue.main.async { mainDrained.fulfill() }
        wait(for: [mainDrained], timeout: 2)

        XCTAssertNotNil(isolatedDefaults[MPApplicationKeys.kMPAppInitialLaunchTimeKey])
        XCTAssertEqual((isolatedDefaults[MPApplicationKeys.kMPAppLaunchCountKey] as? NSNumber)?.intValue, 1)
        XCTAssertEqual((isolatedDefaults[MPApplicationKeys.kMPAppLaunchCountSinceUpgradeKey] as? NSNumber)?.intValue, 1)
        XCTAssertNotNil(isolatedDefaults[MPApplicationKeys.kMPAppUpgradeDateKey])
    }
}

private enum Didomi {
    final class ConsentNoticeViewController: UIViewController {}
}

private final class MutableMpIdConnectorMock: MPUserDefaultsConnectorMock {
    var currentMpId: NSNumber = 1

    override func mpId() -> NSNumber {
        currentMpId
    }
}

private final class CountingUserDefaults: MPUserDefaults {
    var latchReadCount = 0
    var latchWriteCount = 0

    override func mpObject(forKey key: String, userId: NSNumber) -> Any? {
        if key == "mp_auto_screen_manual_latch_version" {
            latchReadCount += 1
        }
        return super.mpObject(forKey: key, userId: userId)
    }

    override func setMPObject(_ value: Any?, forKey key: String, userId: NSNumber) {
        if key == "mp_auto_screen_manual_latch_version" {
            latchWriteCount += 1
        }
        super.setMPObject(value, forKey: key, userId: userId)
    }
}
