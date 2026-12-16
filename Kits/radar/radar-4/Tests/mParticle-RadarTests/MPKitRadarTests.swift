import XCTest
import CoreLocation
@testable import mParticle_Apple_SDK
@testable import mParticle_Radar

@objc private final class FakeRadarVendor: NSObject {
    static var initializedKeys: [String] = []
    static var startTrackingCount = 0
    static var stopTrackingCount = 0
    static var isTrackingState = false
    static var trackOnceCount = 0
    static var metadata: NSDictionary?
    static var setMetadataCalls: [NSDictionary?] = []
    static var userId: String?
    static var setUserIdCalls: [String?] = []

    static func reset() {
        initializedKeys = []
        startTrackingCount = 0
        stopTrackingCount = 0
        isTrackingState = false
        trackOnceCount = 0
        metadata = nil
        setMetadataCalls = []
        userId = nil
        setUserIdCalls = []
    }

    @objc(initializeWithPublishableKey:)
    static func initialize(withPublishableKey key: String) {
        initializedKeys.append(key)
    }

    @objc(startTrackingWithOptions:)
    static func startTracking(withOptions options: Any?) {
        startTrackingCount += 1
        isTrackingState = true
    }

    @objc(stopTracking)
    static func stopTracking() {
        stopTrackingCount += 1
        isTrackingState = false
    }

    @objc(isTracking)
    static func isTracking() -> Bool {
        return isTrackingState
    }

    @objc(trackOnceWithCompletionHandler:)
    static func trackOnce(withCompletionHandler completionHandler: Any?) {
        trackOnceCount += 1
    }

    @objc(getMetadata)
    static func getMetadata() -> NSDictionary? {
        return metadata
    }

    @objc(setMetadata:)
    static func setMetadata(_ newMetadata: NSDictionary?) {
        metadata = newMetadata?.copy() as? NSDictionary
        setMetadataCalls.append(metadata)
    }

    @objc(getUserId)
    static func getUserId() -> String? {
        return userId
    }

    @objc(setUserId:)
    static func setUserId(_ newUserId: String?) {
        userId = newUserId
        setUserIdCalls.append(newUserId)
    }
}

final class MPKitRadarTests: XCTestCase {

    override func setUp() {
        super.setUp()
        FakeRadarVendor.reset()
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.lastKitUserId")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.trackingStartedByKit")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.trackingOwnershipInitialized")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.userIdOwnershipInitialized")
        MPKitRadar.perform(Selector(("setRadarVendorClass:")), with: FakeRadarVendor.self)
        MPKitRadar.perform(Selector(("setLocationAuthorizationStatusOverride:")), with: nil)
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: nil)
    }

    override func tearDown() {
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: nil)
        MPKitRadar.perform(Selector(("setLocationAuthorizationStatusOverride:")), with: nil)
        MPKitRadar.perform(Selector(("setRadarVendorClass:")), with: nil)
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.lastKitUserId")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.trackingStartedByKit")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.trackingOwnershipInitialized")
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.userIdOwnershipInitialized")
        FakeRadarVendor.reset()
        super.tearDown()
    }

    func testKitCode() throws {
        let kitClass: AnyClass? = NSClassFromString("MPKitRadar")
        XCTAssertNotNil(kitClass, "MPKitRadar class should be loadable")
        XCTAssertEqual(MPKitRadar.kitCode(), NSNumber(value: 117))
    }

    // MARK: - Malformed server configuration

    // Server configuration is parsed JSON, so any value can arrive as a number, boolean or
    // container. A raise is an Objective-C exception Swift cannot catch, so a regression here
    // fails the run by terminating it rather than by a failed assertion.
    // Settings go through the production -setConfiguration: setter, not a full launch: a launch
    // that clears the requirements check starts the real vendor SDK and costs minutes.

    private let nonStringValues: [Any] = [NSNull(), 42, true, [Any](), [String: Any]()]

    private let nonScalarValues: [Any] = [NSNull(), [Any](), [String: Any]()]

    private func kitWithConfiguration(_ configuration: [AnyHashable: Any]) -> MPKitRadar {
        let kit = MPKitRadar()
        kit.configuration = configuration
        return kit
    }

    func testLaunchWithNonStringPublishableKeyReportsRequirementsNotMet() {
        for value in nonStringValues {
            let kit = MPKitRadar()
            let status = kit.didFinishLaunching(withConfiguration: ["publishableKey": value])

            XCTAssertEqual(status.returnCode, .requirementsNotMet,
                           "publishableKey of \(type(of: value)) should not start the kit")
            XCTAssertFalse(kit.started)
        }
    }

    func testRejectedLaunchLeavesTrackingModeUntouched() {
        // runAutomatically used to be read before the requirements check.
        let kit = MPKitRadar()
        kit.didFinishLaunching(withConfiguration: ["runAutomatically": true])

        XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, false)
    }

    func testLaunchWithNonDictionaryConfigurationReportsRequirementsNotMet() {
        // Declared nonnull NSDictionary *, but the container hands over whatever the config parsed to.
        let kit = MPKitRadar()
        let selector = Selector(("didFinishLaunchingWithConfiguration:"))

        for configuration in [NSNull(), NSNumber(value: 1), "settings", [] as NSArray] as [Any] {
            let status = kit.perform(selector, with: configuration)?
                .takeUnretainedValue() as? MPKitExecStatus

            XCTAssertEqual(status?.returnCode, .requirementsNotMet,
                           "configuration of \(type(of: configuration)) should not start the kit")
            XCTAssertEqual(kit.configuration as NSDictionary, [:] as NSDictionary)
        }
    }

    func testNonScalarRunAutomaticallyIsTreatedAsOff() {
        for value in nonScalarValues {
            let kit = kitWithConfiguration(["runAutomatically": value])

            XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, false,
                           "runAutomatically of \(type(of: value)) should be ignored")
        }
    }

    // The container refreshes configuration via -setConfiguration:.
    func testReplacementSettingsClearAPreviousRunAutomatically() {
        let kit = kitWithConfiguration(["runAutomatically": true])
        XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, true)

        for replacement in nonScalarValues {
            kit.configuration = ["runAutomatically": replacement]

            XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, false,
                           "runAutomatically of \(type(of: replacement)) should clear the previous value")
            kit.configuration = ["runAutomatically": true]
        }
    }

    func testScalarRunAutomaticallyIsStillHonoured() {
        for value in [true, 1, "true"] as [Any] {
            let kit = kitWithConfiguration(["runAutomatically": value])

            XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, true,
                           "runAutomatically of \(type(of: value)) should be honoured")
        }
    }

    func testStartWithoutPublishableKeyDoesNotMarkKitStarted() {
        let kit = MPKitRadar()
        kit.configuration = ["runAutomatically": true]
        XCTAssertTrue(kit.responds(to: #selector(MPKitProtocol.start)))
        kit.start()

        XCTAssertFalse(kit.started)
    }

    func testStopClearsStartedFlag() {
        FakeRadarVendor.metadata = ["mParticleId": "42", "appCustom": "keep"]
        FakeRadarVendor.userId = "test-customer-id"

        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue(true, forKey: "runAutomatically")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("test-customer-id", forKey: "lastKitUserId")
        XCTAssertTrue(kit.started)
        XCTAssertEqual(kit.value(forKey: "activeRadarOwner") as? Bool, true)

        XCTAssertTrue(kit.responds(to: #selector(MPKitProtocol.stop)))
        kit.stop()

        XCTAssertFalse(kit.started)
        XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, false)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(kit.value(forKey: "ownershipGeneration") as? UInt64, 0)
        XCTAssertEqual(kit.value(forKey: "activeRadarOwner") as? Bool, false)
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertEqual(FakeRadarVendor.metadata?["appCustom"] as? String, "keep")
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(FakeRadarVendor.setUserIdCalls.count, 1)
        XCTAssertNil(FakeRadarVendor.setUserIdCalls.last ?? "non-nil")
    }

    func testRefreshWithoutPublishableKeyStopsActiveKit() {
        FakeRadarVendor.metadata = ["mParticleId": "42", "appCustom": "keep"]
        FakeRadarVendor.userId = "test-customer-id"

        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue(true, forKey: "runAutomatically")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("test-customer-id", forKey: "lastKitUserId")

        kit.configuration = ["runAutomatically": true]

        XCTAssertFalse(kit.started)
        XCTAssertEqual(kit.value(forKey: "runAutomatically") as? Bool, false)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(kit.value(forKey: "ownershipGeneration") as? UInt64, 0)
        XCTAssertEqual(kit.value(forKey: "activeRadarOwner") as? Bool, false)
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertEqual(FakeRadarVendor.metadata?["appCustom"] as? String, "keep")
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(FakeRadarVendor.setUserIdCalls.count, 1)
        XCTAssertNil(FakeRadarVendor.setUserIdCalls.last ?? "non-nil")
    }

    func testSupersededInstanceStopDoesNotRelinquishReplacementOwnership() {
        FakeRadarVendor.metadata = ["mParticleId": "99", "appCustom": "keep"]
        FakeRadarVendor.userId = "shared-user"

        let oldKit = MPKitRadar()
        let newKit = MPKitRadar()

        let claimSelector = Selector(("claimRadarOwnership"))

        oldKit.perform(claimSelector)
        oldKit.setValue(true, forKey: "started")
        oldKit.setValue(true, forKey: "trackingStartedByKit")
        oldKit.setValue("shared-user", forKey: "lastKitUserId")
        XCTAssertEqual(oldKit.value(forKey: "activeRadarOwner") as? Bool, true)

        newKit.perform(claimSelector)
        newKit.setValue(true, forKey: "started")
        newKit.setValue(true, forKey: "trackingStartedByKit")
        newKit.setValue("shared-user", forKey: "lastKitUserId")

        XCTAssertEqual(oldKit.value(forKey: "activeRadarOwner") as? Bool, false)
        XCTAssertEqual(newKit.value(forKey: "activeRadarOwner") as? Bool, true)

        oldKit.stop()

        XCTAssertFalse(oldKit.started)
        XCTAssertEqual(oldKit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(oldKit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(oldKit.value(forKey: "ownershipGeneration") as? UInt64, 0)
        XCTAssertTrue(newKit.started)
        XCTAssertEqual(newKit.value(forKey: "trackingStartedByKit") as? Bool, true)
        XCTAssertEqual(newKit.value(forKey: "lastKitUserId") as? String, "shared-user")
        XCTAssertEqual(newKit.value(forKey: "activeRadarOwner") as? Bool, true)
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 0)
        XCTAssertEqual(FakeRadarVendor.metadata?["mParticleId"] as? String, "99")
        XCTAssertEqual(FakeRadarVendor.metadata?["appCustom"] as? String, "keep")
        XCTAssertEqual(FakeRadarVendor.userId, "shared-user")
        XCTAssertTrue(FakeRadarVendor.setUserIdCalls.isEmpty)

        newKit.stop()
        XCTAssertEqual(newKit.value(forKey: "activeRadarOwner") as? Bool, false)
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertEqual(FakeRadarVendor.metadata?["appCustom"] as? String, "keep")
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(FakeRadarVendor.setUserIdCalls.count, 1)
        XCTAssertNil(FakeRadarVendor.setUserIdCalls.last ?? "non-nil")
    }

    // MARK: - Opt-out, opt-in, launch consent gate, and reconcile

    func testIsEffectivelyOptedOutReflectsSharedInstanceState() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let kit = MPKitRadar()
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, false)

        XCTAssertTrue(kit.responds(to: #selector(MPKitProtocol.setOptOut(_:))))
        MParticle.sharedInstance().optOut = true
        let optOutStatus = kit.setOptOut(true)
        XCTAssertEqual(optOutStatus.returnCode, .success)
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, true)

        MParticle.sharedInstance().optOut = false
        let optInStatus = kit.setOptOut(false)
        XCTAssertEqual(optInStatus.returnCode, .success)
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, false)

        MParticle.sharedInstance().optOut = true
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, true)
    }

    func testSetOptOutTrueClearsRadarVendorTrackingMetadataAndUserIdForActiveOwner() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        FakeRadarVendor.metadata = ["mParticleId": "42", "appCustom": "keep"]
        FakeRadarVendor.userId = "test-customer-id"

        MParticle.sharedInstance().optOut = false
        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue(true, forKey: "runAutomatically")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("test-customer-id", forKey: "lastKitUserId")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")

        MParticle.sharedInstance().optOut = true
        let status = kit.setOptOut(true)
        XCTAssertEqual(status.returnCode, .success)
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, true)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertEqual(FakeRadarVendor.metadata?["appCustom"] as? String, "keep")
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(FakeRadarVendor.setUserIdCalls.count, 1)
        XCTAssertNil(FakeRadarVendor.setUserIdCalls.last ?? "non-nil")

        kit.stop()
    }

    func testSetOptOutTrueOnNonOwnerLeavesActiveOwnerAndVendorStateUntouched() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        FakeRadarVendor.metadata = ["mParticleId": "99"]
        FakeRadarVendor.userId = "new-user"

        MParticle.sharedInstance().optOut = false
        let oldKit = MPKitRadar()
        let newKit = MPKitRadar()
        let claimSelector = Selector(("claimRadarOwnership"))

        oldKit.perform(claimSelector)
        oldKit.setValue(true, forKey: "started")
        oldKit.setValue(true, forKey: "trackingStartedByKit")
        oldKit.setValue("old-user", forKey: "lastKitUserId")

        newKit.perform(claimSelector)
        newKit.setValue(true, forKey: "started")
        newKit.setValue(true, forKey: "trackingStartedByKit")
        newKit.setValue("new-user", forKey: "lastKitUserId")

        let status = oldKit.setOptOut(true)
        XCTAssertEqual(status.returnCode, .success)
        XCTAssertEqual(oldKit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(oldKit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(newKit.value(forKey: "activeRadarOwner") as? Bool, true)
        XCTAssertEqual(newKit.value(forKey: "trackingStartedByKit") as? Bool, true)
        XCTAssertEqual(newKit.value(forKey: "lastKitUserId") as? String, "new-user")
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 0)
        XCTAssertEqual(FakeRadarVendor.metadata?["mParticleId"] as? String, "99")
        XCTAssertEqual(FakeRadarVendor.userId, "new-user")

        newKit.stop()
    }

    func testSetOptOutFalseRespectsConsentGateWhenKitInactive() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue(true, forKey: "runAutomatically")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")

        MParticle.sharedInstance().optOut = true
        _ = kit.setOptOut(true)
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, true)

        MParticle.sharedInstance().optOut = false
        let status = kit.setOptOut(false)
        XCTAssertEqual(status.returnCode, .success)
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, false)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))

        kit.stop()
    }

    func testStartWhileOptedOutClearsInheritedTrackingAndVendorState() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        FakeRadarVendor.metadata = ["mParticleId": "55"]
        FakeRadarVendor.userId = "stale-user"

        MParticle.sharedInstance().optOut = true
        let kit = MPKitRadar()
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("stale-user", forKey: "lastKitUserId")

        let notificationExpectation = expectation(
            forNotification: NSNotification.Name.mParticleKitDidBecomeActive,
            object: nil
        ) { notification in
            (notification.userInfo?[mParticleKitInstanceKey] as? NSNumber) == MPKitRadar.kitCode()
        }

        kit.start()

        XCTAssertTrue(kit.started)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertGreaterThanOrEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertNil(FakeRadarVendor.userId)

        wait(for: [notificationExpectation], timeout: 2.0)

        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertNil(FakeRadarVendor.userId)

        kit.stop()
    }

    func testStartDefersIdentityAndTrackingToConsentGatedMainQueueReconcile() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let kit = MPKitRadar()
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("stale-user", forKey: "lastKitUserId")

        let notificationExpectation = expectation(
            forNotification: NSNotification.Name.mParticleKitDidBecomeActive,
            object: nil
        ) { notification in
            (notification.userInfo?[mParticleKitInstanceKey] as? NSNumber) == MPKitRadar.kitCode()
        }

        kit.start()

        // start() must not push identity or alter tracking synchronously before kitsSemaphore
        // is released; the main-queue reconcile enforces isKitActive: (consent, brackets, EAU).
        XCTAssertTrue(kit.started)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, true)
        XCTAssertEqual(kit.value(forKey: "lastKitUserId") as? String, "stale-user")

        wait(for: [notificationExpectation], timeout: 2.0)

        // Because the kit is not active in MParticle.sharedInstance(), reconcile clears state.
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))

        kit.stop()
    }

    func testConfigurationRefreshAsyncReconcileClearsStateWhenKitInactive() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("stale-user", forKey: "lastKitUserId")

        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]

        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, true)
        XCTAssertEqual(kit.value(forKey: "lastKitUserId") as? String, "stale-user")

        let reconciled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "trackingStartedByKit == NO"),
            object: kit
        )
        wait(for: [reconciled], timeout: 2.0)

        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))

        kit.stop()
    }

    func testConfigurationRefreshWhileOptedOutClearsStateSynchronously() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        FakeRadarVendor.metadata = ["mParticleId": "88"]
        FakeRadarVendor.userId = "stale-user"

        MParticle.sharedInstance().optOut = true
        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("stale-user", forKey: "lastKitUserId")

        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]

        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(kit.value(forKey: "lastKitUserId"))
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertNil(FakeRadarVendor.userId)

        kit.stop()
    }

    func testRelaunchWithPersistedKitOwnedCustomerIdClearsOnLogoutWhilePreservingHostOwnedId() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false

        // Session 1: kit writes CustomerId to Radar and persists kit ownership.
        let session1Kit = MPKitRadar()
        session1Kit.perform(Selector(("claimRadarOwnership")))
        session1Kit.setValue(true, forKey: "started")
        session1Kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        let loginUser = FakeRadarFilteredUser(
            userId: NSNumber(value: 1001),
            identities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "persisted-cust-1"]
        )
        _ = session1Kit.perform(Selector(("onLoginComplete:request:")), with: loginUser, with: nil)
        XCTAssertEqual(FakeRadarVendor.userId, "persisted-cust-1")
        XCTAssertEqual(UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"), "persisted-cust-1")

        // Simulate cold relaunch: fresh kit instance with no in-memory activeRadarKitUserId,
        // while Radar and UserDefaults still hold the kit-written CustomerId.
        let relaunchedKit = MPKitRadar()
        relaunchedKit.perform(Selector(("claimRadarOwnership")))
        relaunchedKit.setValue(true, forKey: "started")
        relaunchedKit.setValue("test-publishable-key", forKey: "initializedPublishableKey")

        // Logging out immediately after relaunch (even before an identity sync) must clear Radar userId.
        let loggedOutUser = FakeRadarFilteredUser(userId: NSNumber(value: 1002), identities: [:])
        _ = relaunchedKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)

        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertNil(UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"))
        XCTAssertNil(relaunchedKit.value(forKey: "lastKitUserId"))

        // Radar-3 upgrade: Radar already holds the user's CustomerId with no persisted kit marker.
        // Syncing that CustomerId must claim and persist kit ownership so logout clears it.
        FakeRadarVendor.userId = "radar3-upgraded-cust-1"
        let upgradedUser = FakeRadarFilteredUser(
            userId: NSNumber(value: 1003),
            identities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "radar3-upgraded-cust-1"]
        )
        _ = relaunchedKit.perform(Selector(("onLoginComplete:request:")), with: upgradedUser, with: nil)
        XCTAssertEqual(
            UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"),
            "radar3-upgraded-cust-1"
        )
        _ = relaunchedKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertNil(UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"))

        // Host-owned Radar userId (not matching a synced mParticle CustomerId) must not be erased on logout.
        FakeRadarVendor.userId = "host-owned-id"
        let hostUser = FakeRadarFilteredUser(
            userId: NSNumber(value: 1004),
            identities: [:]
        )
        _ = relaunchedKit.perform(Selector(("onLoginComplete:request:")), with: hostUser, with: nil)
        _ = relaunchedKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)
        XCTAssertEqual(FakeRadarVendor.userId, "host-owned-id")

        relaunchedKit.stop()
    }

    func testStaleAllowedEligibilityQueryDoesNotOverrideNewerExclusion() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        MPKitRadar.perform(
            Selector(("setLocationAuthorizationStatusOverride:")),
            with: NSNumber(value: CLAuthorizationStatus.authorizedAlways.rawValue)
        )
        FakeRadarVendor.metadata = ["mParticleId": "77"]
        FakeRadarVendor.userId = "user-77"

        var capturedCompletions: [@convention(block) (Bool) -> Void] = []
        let queryHandler: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { completion in
            capturedCompletions.append(completion)
        }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: queryHandler)

        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")
        kit.setValue("user-77", forKey: "lastKitUserId")

        // First refresh schedules query 0 (will later return allowed = true).
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        // Second refresh schedules query 1 (returns excluded = false first).
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]

        XCTAssertEqual(capturedCompletions.count, 2)

        // Newer exclusion completes first and tears down Radar state.
        capturedCompletions[1](false)
        let exclusionSettled = expectation(description: "newer exclusion reconciles")
        DispatchQueue.main.async { exclusionSettled.fulfill() }
        wait(for: [exclusionSettled], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(FakeRadarVendor.startTrackingCount, 0)

        // Older allowed query completes late and must be ignored.
        capturedCompletions[0](true)
        let staleSettled = expectation(description: "stale allowed query ignored")
        DispatchQueue.main.async { staleSettled.fulfill() }
        wait(for: [staleSettled], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.startTrackingCount, 0)
        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, false)

        kit.stop()
    }

    func testOptInWhileKitInactiveResumesOnNextConfigRefresh() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MPKitRadar.perform(
            Selector(("setLocationAuthorizationStatusOverride:")),
            with: NSNumber(value: CLAuthorizationStatus.authorizedAlways.rawValue)
        )
        let allowActive: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { completion in
            completion(true)
        }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: allowActive)

        let kit = MPKitRadar()
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "trackingStartedByKit")

        // User opts out while active.
        MParticle.sharedInstance().optOut = true
        _ = kit.setOptOut(true)
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)

        // User opts back in while kit is inactive (setOptOut(false) is never delivered to kit).
        MParticle.sharedInstance().optOut = false
        XCTAssertEqual(kit.value(forKey: "effectivelyOptedOut") as? Bool, false)

        // Next configuration refresh resumes Radar tracking.
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        let resumed = expectation(description: "tracking resumed")
        DispatchQueue.main.async { resumed.fulfill() }
        wait(for: [resumed], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.startTrackingCount, 1)
        XCTAssertEqual(kit.value(forKey: "trackingStartedByKit") as? Bool, true)

        kit.stop()
    }

    func testRelaunchWithPersistedKitTrackingStopsRadarWhenExcludedWhilePreservingHostTracking() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        MPKitRadar.perform(
            Selector(("setLocationAuthorizationStatusOverride:")),
            with: NSNumber(value: CLAuthorizationStatus.authorizedAlways.rawValue)
        )

        var allowKit = true
        let queryHandler: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { completion in
            completion(allowKit)
        }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: queryHandler)

        // Session 1: kit starts Radar tracking and persists ownership in UserDefaults.
        let session1Kit = MPKitRadar()
        session1Kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        session1Kit.start()

        let session1Settled = expectation(description: "session 1 reconcile starts tracking")
        DispatchQueue.main.async { session1Settled.fulfill() }
        wait(for: [session1Settled], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.startTrackingCount, 1)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))

        // Simulate cold relaunch: clear in-memory static ownership via stop(), restore persisted
        // UserDefaults marker as it would exist across process termination, and reset vendor counts.
        session1Kit.stop()
        UserDefaults.standard.set(true, forKey: "mParticle.MPKitRadar.trackingStartedByKit")
        FakeRadarVendor.reset()

        // Session 2: relaunch with consent revoked / bracket exclusion (kitActive == false).
        allowKit = false
        let relaunchedKit = MPKitRadar()
        relaunchedKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        relaunchedKit.start()

        let relaunchSettled = expectation(description: "relaunched excluded kit stops tracking")
        DispatchQueue.main.async { relaunchSettled.fulfill() }
        wait(for: [relaunchSettled], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertEqual(relaunchedKit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))
        relaunchedKit.stop()

        // Host-owned Radar tracking (no persisted kit marker) is not stopped on excluded relaunch.
        FakeRadarVendor.reset()
        let hostRelaunchKit = MPKitRadar()
        hostRelaunchKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        hostRelaunchKit.start()

        let hostSettled = expectation(description: "host tracking preserved on excluded relaunch")
        DispatchQueue.main.async { hostSettled.fulfill() }
        wait(for: [hostSettled], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 0)
        hostRelaunchKit.stop()
    }

    func testSequenceBumpCarriesPendingActiveNotification() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        var capturedCompletions: [@convention(block) (Bool) -> Void] = []
        let queryHandler: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { completion in
            capturedCompletions.append(completion)
        }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: queryHandler)

        let notificationExpectation = expectation(
            forNotification: NSNotification.Name.mParticleKitDidBecomeActive,
            object: nil
        ) { notification in
            (notification.userInfo?[mParticleKitInstanceKey] as? NSNumber) == MPKitRadar.kitCode()
        }

        let kit = MPKitRadar()
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        kit.start()

        // Bump reconcileSequence via a configuration refresh before start()'s reconcile completes.
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        XCTAssertEqual(capturedCompletions.count, 2)

        // Complete the newer reconcile; it must carry the pending active notification.
        capturedCompletions[1](true)
        wait(for: [notificationExpectation], timeout: 2.0)

        kit.stop()
    }

    func testRadar3UpgradeSeedsPersistedTrackingMarkerWhenRadarIsTracking() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let holdReconcile: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { _ in }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: holdReconcile)

        // Simulate a radar-3 upgrader: no persisted tracking marker yet, runAutomatically is on,
        // and Radar reports that background tracking is active.
        FakeRadarVendor.isTrackingState = true
        let upgradedKit = MPKitRadar()
        upgradedKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        upgradedKit.start()

        XCTAssertEqual(upgradedKit.value(forKey: "trackingStartedByKit") as? Bool, true)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))

        // Stop before reconcile runs must stop Radar tracking and clear the seeded marker.
        upgradedKit.stop()
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 1)
        XCTAssertFalse(FakeRadarVendor.isTrackingState)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))

        // Subsequent launch after one-time upgrade seed must not claim host-started tracking even with runAutomatically on.
        FakeRadarVendor.reset()
        FakeRadarVendor.isTrackingState = true
        let postUpgradeKit = MPKitRadar()
        postUpgradeKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        postUpgradeKit.start()

        XCTAssertEqual(postUpgradeKit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(UserDefaults.standard.object(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))
        postUpgradeKit.stop()
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 0)
        XCTAssertTrue(FakeRadarVendor.isTrackingState)

        // Negative case: when runAutomatically is false, host-started Radar tracking is not claimed.
        FakeRadarVendor.reset()
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.trackingOwnershipInitialized")
        FakeRadarVendor.isTrackingState = true
        let hostKit = MPKitRadar()
        hostKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        hostKit.start()

        XCTAssertEqual(hostKit.value(forKey: "trackingStartedByKit") as? Bool, false)
        XCTAssertNil(UserDefaults.standard.object(forKey: "mParticle.MPKitRadar.trackingStartedByKit"))

        hostKit.stop()
        XCTAssertEqual(FakeRadarVendor.stopTrackingCount, 0)
        XCTAssertTrue(FakeRadarVendor.isTrackingState)
    }

    func testSetUserAndTrackWhileOptedOutDoesNotPostActiveNotification() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        var notificationPosted = false
        let observer = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.mParticleKitDidBecomeActive,
            object: nil,
            queue: .main
        ) { notification in
            if (notification.userInfo?[mParticleKitInstanceKey] as? NSNumber) == MPKitRadar.kitCode() {
                notificationPosted = true
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        MParticle.sharedInstance().optOut = true
        let kit = MPKitRadar()
        kit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": true]
        kit.perform(Selector(("claimRadarOwnership")))
        kit.setValue(true, forKey: "started")
        kit.setValue("test-publishable-key", forKey: "initializedPublishableKey")
        kit.setValue(true, forKey: "pendingActiveNotification")

        let user = FakeRadarFilteredUser(
            userId: NSNumber(value: 101),
            identities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "opted-out-user"]
        )
        _ = kit.perform(Selector(("onLoginComplete:request:")), with: user, with: nil)

        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2.0)

        XCTAssertFalse(notificationPosted)
        XCTAssertEqual(kit.value(forKey: "pendingActiveNotification") as? Bool, true)

        kit.stop()
    }

    func testRadar3UpgradeLogoutBeforeIdentitySyncClearsPreExistingCustomerId() {
        let previousOptOut = MParticle.sharedInstance().optOut
        defer { MParticle.sharedInstance().optOut = previousOptOut }

        MParticle.sharedInstance().optOut = false
        let holdReconcile: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { _ in }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: holdReconcile)

        // Simulate a Radar 3 -> Radar 4 upgrade before any Radar 4 identity sync:
        // Radar holds both mParticleId metadata and the user's CustomerId matching the current mParticle user.
        FakeRadarVendor.metadata = ["mParticleId": "303"]
        FakeRadarVendor.userId = "radar3-preexisting-customer"

        let upgradedKit = MPKitRadar()
        upgradedKit.kitApi = FakeRadarKitAPI(
            user: FakeRadarFilteredUser(
                userId: NSNumber(value: 303),
                identities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "radar3-preexisting-customer"]
            )
        )
        upgradedKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        upgradedKit.start()

        let loggedOutUser = FakeRadarFilteredUser(userId: NSNumber(value: 304), identities: [:])
        _ = upgradedKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)

        XCTAssertNil(FakeRadarVendor.userId)
        XCTAssertNil(UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"))
        upgradedKit.stop()

        // Negative case 1: Radar 3 wrote mParticleId metadata, host app set Radar userId directly,
        // and the mParticle profile has no CustomerId. Startup reconciliation, deactivation, logout,
        // and stop must preserve the host-managed Radar userId.
        FakeRadarVendor.reset()
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.userIdOwnershipInitialized")
        FakeRadarVendor.metadata = ["mParticleId": "303"]
        FakeRadarVendor.userId = "host-managed-radar-id"

        var allowHostKit = true
        let hostQueryHandler: @convention(block) (@escaping @convention(block) (Bool) -> Void) -> Void = { completion in
            completion(allowHostKit)
        }
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: hostQueryHandler)

        let hostMetadataKit = MPKitRadar()
        hostMetadataKit.kitApi = FakeRadarKitAPI(
            user: FakeRadarFilteredUser(userId: NSNumber(value: 303), identities: [:])
        )
        hostMetadataKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        hostMetadataKit.start()

        let activeReconcile = expectation(description: "active reconcile preserves host userId")
        DispatchQueue.main.async { activeReconcile.fulfill() }
        wait(for: [activeReconcile], timeout: 2.0)

        XCTAssertEqual(FakeRadarVendor.userId, "host-managed-radar-id")
        XCTAssertNil(UserDefaults.standard.string(forKey: "mParticle.MPKitRadar.lastKitUserId"))

        // Deactivation / exclusion reconcile must clear mParticleId metadata but preserve the host userId.
        allowHostKit = false
        hostMetadataKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        let inactiveReconcile = expectation(description: "inactive reconcile preserves host userId")
        DispatchQueue.main.async { inactiveReconcile.fulfill() }
        wait(for: [inactiveReconcile], timeout: 2.0)

        XCTAssertNil(FakeRadarVendor.metadata?["mParticleId"])
        XCTAssertEqual(FakeRadarVendor.userId, "host-managed-radar-id")

        // Logout and stop must also preserve the host-managed Radar userId.
        _ = hostMetadataKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)
        XCTAssertEqual(FakeRadarVendor.userId, "host-managed-radar-id")
        hostMetadataKit.stop()
        XCTAssertEqual(FakeRadarVendor.userId, "host-managed-radar-id")

        // Negative case 2: without mParticleId metadata on first launch, a host-owned userId is preserved.
        FakeRadarVendor.reset()
        UserDefaults.standard.removeObject(forKey: "mParticle.MPKitRadar.userIdOwnershipInitialized")
        MPKitRadar.perform(Selector(("setKitActiveQueryHandler:")), with: holdReconcile)
        FakeRadarVendor.userId = "host-preexisting-user"

        let hostKit = MPKitRadar()
        hostKit.kitApi = FakeRadarKitAPI(
            user: FakeRadarFilteredUser(
                userId: NSNumber(value: 303),
                identities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "host-preexisting-user"]
            )
        )
        hostKit.configuration = ["publishableKey": "test-publishable-key", "runAutomatically": false]
        hostKit.start()
        _ = hostKit.perform(Selector(("onLogoutComplete:request:")), with: loggedOutUser, with: nil)

        XCTAssertEqual(FakeRadarVendor.userId, "host-preexisting-user")
        hostKit.stop()
    }
}

private final class FakeRadarFilteredUser: FilteredMParticleUser {
    private let stubUserId: NSNumber
    private let stubIdentities: [NSNumber: String]

    override var userId: NSNumber { stubUserId }
    override var userIdentities: [NSNumber: String] { stubIdentities }

    init(userId: NSNumber, identities: [NSNumber: String]) {
        self.stubUserId = userId
        self.stubIdentities = identities
        super.init()
    }
}

private final class FakeRadarKitAPI: MPKitAPI {
    private let stubUser: FilteredMParticleUser

    init(user: FilteredMParticleUser) {
        self.stubUser = user
        super.init()
    }

    override func getCurrentUser(withKit kit: MPKitProtocol) -> FilteredMParticleUser {
        return stubUser
    }
}
