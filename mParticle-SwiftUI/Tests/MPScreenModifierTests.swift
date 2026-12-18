import mParticle_Apple_SDK
@testable import mParticle_SwiftUI
import SwiftUI
import UIKit
import XCTest

private struct MPTestClaimRecord {
    let name: String
    let payload: [String: Any]?

    var controller: UIViewController? {
        payload?[MPSwiftUIClaimBridge.controllerKey] as? UIViewController
    }

    var noTrackFlag: Bool? {
        (payload?[MPSwiftUIClaimBridge.noTrackKey] as? NSNumber)?.boolValue
    }

    var claimId: String? {
        payload?[MPSwiftUIClaimBridge.claimIdKey] as? String
    }

    var isRelease: Bool {
        (payload?[MPSwiftUIClaimBridge.releaseClaimKey] as? NSNumber)?.boolValue ?? false
    }
}

private struct MPRecordedBackendScreen {
    let name: String
    let attributes: [String: Any]?
    let screenViewId: String?
    let shouldUploadEvent: Bool

    var isAutoPageView: Bool {
        (attributes?["is_auto_page_view"] as? String) == "true"
    }
}

private final class MPTestBackendRecorder: NSObject {
    private let lock = NSLock()
    private var _events: [MPRecordedBackendScreen] = []
    @objc var eventSet = NSMutableSet()

    var events: [MPRecordedBackendScreen] {
        lock.lock()
        defer { lock.unlock() }
        return _events
    }

    func reset() {
        lock.lock()
        _events.removeAll()
        lock.unlock()
    }

    @objc(logScreen:screenViewId:completionHandler:)
    func logScreen(
        _ event: MPEvent,
        screenViewId: String?,
        completionHandler: @escaping (MPEvent, UInt) -> Void
    ) {
        lock.lock()
        _events.append(
            MPRecordedBackendScreen(
                name: event.name,
                attributes: event.customAttributes,
                screenViewId: screenViewId,
                shouldUploadEvent: event.shouldUploadEvent
            )
        )
        lock.unlock()
        completionHandler(event, 0)
    }

    @objc(setOptOut:completionHandler:)
    func setOptOut(_ optOut: Bool, completionHandler: @escaping (Bool, UInt) -> Void) {
        completionHandler(optOut, 0)
    }
}

private final class MPScreenTestModel: ObservableObject {
    @Published var itemId: String = "item-1"
    @Published var counter: Int = 0
    @Published var step: Int = 1
    @Published var selectedTab: Int = 0
    @Published var showSheet: Bool = false
    @Published var navPath: [String] = []
    @Published var noTrackDisabled: Bool = true
    @Published var showNoTrackView: Bool = true
}

private struct MPIdChangeTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        Text("Item \(model.itemId) (\(model.counter))")
            .mpScreen("Product", id: model.itemId, attributes: ["item": model.itemId])
    }
}

private struct MPStateRouteTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        if model.step == 1 {
            AnyView(Text("Step 1").mpScreen("StepOne"))
        } else {
            AnyView(Text("Step 2").mpScreen("StepTwo"))
        }
    }
}

private struct MPTabTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            Text("First")
                .mpScreen("TabA")
                .tabItem { Text("First") }
                .tag(0)
            Text("Second")
                .mpScreen("TabB")
                .tabItem { Text("Second") }
                .tag(1)
        }
    }
}

private struct MPSheetTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        Text("Base")
            .mpScreen("BaseScreen")
            .sheet(isPresented: $model.showSheet) {
                Text("Sheet")
                    .mpScreen("SheetScreen")
            }
    }
}

@available(iOS 16.0, tvOS 16.0, *)
private struct MPNavStackTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        NavigationStack(path: $model.navPath) {
            Text("Root")
                .mpScreen("RootScreen")
                .navigationDestination(for: String.self) { value in
                    Text("Detail \(value)")
                        .mpScreen("DetailScreen", id: value)
                }
        }
    }
}

private struct MPNoTrackTestView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        Group {
            if model.showNoTrackView {
                Text("Private")
                    .mpNoTrack(model.noTrackDisabled)
            } else {
                Text("Public")
            }
        }
    }
}

private struct MPTrackedHostView: View {
    var body: some View {
        Text("Tracked")
    }
}

private struct MPNoTrackHostView: View {
    @ObservedObject var model: MPScreenTestModel

    var body: some View {
        if model.showNoTrackView {
            Text("OptedOutHost")
                .mpNoTrack(model.noTrackDisabled)
        } else {
            Text("RestoredHost")
        }
    }
}

final class MPScreenModifierTests: XCTestCase {
    private var recordedClaims: [MPTestClaimRecord] = []
    private var activeWindows: [UIWindow] = []
    private var previousOptOut = false
    private var previousBackendController: Any?
    private var previousAutoLogPageView = false
    private var previousManualLatchValues: [String: Any] = [:]
    private var backendRecorder: MPTestBackendRecorder?

    override func setUp() {
        super.setUp()
        recordedClaims = []
        activeWindows = []
        let shared = MParticle.sharedInstance()
        previousOptOut = shared.optOut
        previousBackendController = shared.value(forKey: "backendController")
        if let stateMachine = shared.value(forKey: "stateMachine") as? NSObject {
            previousAutoLogPageView = (stateMachine.value(forKey: "enableAutoLogPageView") as? Bool) ?? false
            stateMachine.setValue(false, forKey: "enableAutoLogPageView")
        }
        previousManualLatchValues = snapshotManualScreenLatch()
        clearManualScreenLatch()
        MPSwiftUIClaimBridge.claimHandler = { [weak self] name, payload in
            self?.recordedClaims.append(MPTestClaimRecord(name: name, payload: payload))
        }
    }

    override func tearDown() {
        MPSwiftUIClaimBridge.claimHandler = nil
        let shared = MParticle.sharedInstance()
        if let stateMachine = shared.value(forKey: "stateMachine") as? NSObject {
            stateMachine.setValue(false, forKey: "enableAutoLogPageView")
            stateMachine.perform(NSSelectorFromString("clearScreenViewIds"))
            stateMachine.setValue(previousAutoLogPageView, forKey: "enableAutoLogPageView")
        }
        shared.setValue(previousBackendController, forKey: "backendController")
        backendRecorder = nil
        shared.optOut = previousOptOut
        clearManualScreenLatch()
        for (key, value) in previousManualLatchValues {
            UserDefaults.standard.set(value, forKey: key)
        }
        previousManualLatchValues = [:]
        for window in activeWindows {
            window.rootViewController = nil
            window.isHidden = true
        }
        activeWindows.removeAll()
        pumpRunLoop()
        super.tearDown()
    }

    private func snapshotManualScreenLatch() -> [String: Any] {
        var values: [String: Any] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation()
            where key.contains("mp_auto_screen_manual_latch_version") {
            values[key] = value
        }
        return values
    }

    private func clearManualScreenLatch() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.contains("mp_auto_screen_manual_latch_version") {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func enableCorePipeline(autoTracking: Bool) -> MPTestBackendRecorder {
        MPSwiftUIClaimBridge.claimHandler = nil
        clearManualScreenLatch()
        let shared = MParticle.sharedInstance()
        shared.optOut = false
        let recorder = MPTestBackendRecorder()
        backendRecorder = recorder
        shared.setValue(recorder, forKey: "backendController")
        if let stateMachine = shared.value(forKey: "stateMachine") as? NSObject {
            stateMachine.setValue(false, forKey: "enableAutoLogPageView")
            stateMachine.perform(NSSelectorFromString("clearScreenViewIds"))
            stateMachine.setValue(autoTracking, forKey: "enableAutoLogPageView")
        }
        pumpRunLoop()
        recorder.reset()
        return recorder
    }

    private func activeWindowScene() -> UIWindowScene? {
        guard let app = UIApplication.value(forKey: "sharedApplication") as? UIApplication else {
            return nil
        }
        let scenes = app.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
    }

    private func makeTestWindow(rootViewController: UIViewController) -> UIWindow {
        let scene = activeWindowScene()
        let frame = scene?.coordinateSpace.bounds ?? UIScreen.main.bounds
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
            window.frame = frame
        } else {
            window = UIWindow(frame: frame)
        }
        window.rootViewController = rootViewController
        window.makeKeyAndVisible()
        activeWindows.append(window)
        return window
    }

    @discardableResult
    private func host<V: View>(_ view: V) -> (UIWindow, UIHostingController<V>) {
        let controller = UIHostingController(rootView: view)
        let window = makeTestWindow(rootViewController: controller)
        controller.view.layoutIfNeeded()
        pumpRunLoop()
        return (window, controller)
    }

    private var screenClaimNames: [String] {
        recordedClaims.map(\.name).filter { !$0.isEmpty }
    }

    private var screenClaims: [MPTestClaimRecord] {
        recordedClaims.filter { !$0.name.isEmpty }
    }

    private func pumpRunLoop(_ duration: TimeInterval = 0.08) {
        RunLoop.main.run(until: Date().addingTimeInterval(duration))
    }

    private func waitForCondition(
        timeout: TimeInterval = 2.0,
        _ predicate: () -> Bool
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while !predicate() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        pumpRunLoop(0.08)
    }

    private func waitForEvents(
        _ recorder: MPTestBackendRecorder,
        count: Int,
        timeout: TimeInterval = 1.5
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while recorder.events.count < count && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        pumpRunLoop(0.1)
    }

    private func withoutAnimations(_ updates: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, updates)
    }

    func testHiddenSelectorAvailableOnMParticle() {
        let instance = MParticle.sharedInstance()
        XCTAssertTrue(instance.responds(to: MPSwiftUIClaimBridge.claimSelector))

        MPSwiftUIClaimBridge.claimHandler = nil
        let invoked = MPSwiftUIClaimBridge.invoke(
            screenName: "SelectorProbe",
            payload: ["source": "unit-test"],
            on: instance
        )
        XCTAssertTrue(invoked)
    }

    func testMpScreenEmitsOnAppearWithAttributesAndHostController() {
        let (_, controller) = host(
            Text("Home").mpScreen("HomeScreen", attributes: ["tier": "gold"])
        )

        let screenClaims = recordedClaims.filter { !$0.name.isEmpty }
        XCTAssertEqual(screenClaims.count, 1)
        XCTAssertEqual(screenClaims.first?.name, "HomeScreen")
        XCTAssertEqual(screenClaims.first?.payload?["tier"] as? String, "gold")
        XCTAssertTrue(screenClaims.first?.controller === controller)
    }

    func testMpScreenIgnoresEmptyName() {
        _ = host(Text("Empty").mpScreen(""))
        let screenClaims = recordedClaims.filter { !$0.name.isEmpty }
        XCTAssertTrue(screenClaims.isEmpty)
    }

    func testExplicitIdChangeEmitsNewVisitAndRecompositionSuppressesDuplicate() {
        let model = MPScreenTestModel()
        _ = host(MPIdChangeTestView(model: model))

        XCTAssertEqual(recordedClaims.map(\.name), ["Product"])
        XCTAssertEqual(recordedClaims.first?.payload?["item"] as? String, "item-1")

        // Unrelated state recomposition with the same id must not emit a duplicate.
        model.counter += 1
        pumpRunLoop()
        XCTAssertEqual(recordedClaims.count, 1)

        // Changing id while visible must emit a new screen visit.
        model.itemId = "item-2"
        pumpRunLoop()
        XCTAssertEqual(recordedClaims.count, 2)
        XCTAssertEqual(recordedClaims.last?.name, "Product")
        XCTAssertEqual(recordedClaims.last?.payload?["item"] as? String, "item-2")
    }

    func testStateOnlyAndAnyViewErasedRoutesEmitDistinctClaims() {
        let model = MPScreenTestModel()
        let (_, controller) = host(MPStateRouteTestView(model: model))

        XCTAssertEqual(screenClaimNames, ["StepOne"])
        XCTAssertTrue(screenClaims.first?.controller === controller)

        model.step = 2
        pumpRunLoop()
        XCTAssertEqual(screenClaimNames, ["StepOne", "StepTwo"])
        XCTAssertTrue(screenClaims.last?.controller === controller)

        model.step = 1
        pumpRunLoop()
        XCTAssertEqual(screenClaimNames, ["StepOne", "StepTwo", "StepOne"])
    }

    func testNavigationStackPushAndPopEmitsClaims() {
        let recorder = enableCorePipeline(autoTracking: true)
        if #available(iOS 16.0, tvOS 16.0, *) {
            let model = MPScreenTestModel()
            _ = host(MPNavStackTestView(model: model))
            waitForEvents(recorder, count: 1)

            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen"])
            XCTAssertNotNil(recorder.events.first?.screenViewId)

            withoutAnimations {
                model.navPath.append("sku-42")
            }
            waitForEvents(recorder, count: 2)
            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen", "DetailScreen"])

            withoutAnimations {
                model.navPath.removeAll()
            }
            waitForEvents(recorder, count: 3)
            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen", "DetailScreen", "RootScreen"])
            XCTAssertTrue(recorder.events.allSatisfy { !$0.isAutoPageView })
        } else {
            let first = UIHostingController(rootView: Text("Root").mpScreen("RootScreen"))
            let nav = UINavigationController(rootViewController: first)
            _ = makeTestWindow(rootViewController: nav)
            waitForEvents(recorder, count: 1)
            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen"])

            let second = UIHostingController(rootView: Text("Detail").mpScreen("DetailScreen"))
            nav.pushViewController(second, animated: false)
            waitForEvents(recorder, count: 2)
            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen", "DetailScreen"])

            nav.popViewController(animated: false)
            waitForEvents(recorder, count: 3)
            XCTAssertEqual(recorder.events.map(\.name), ["RootScreen", "DetailScreen", "RootScreen"])
        }
    }

    func testTabViewSwitchEmitsClaims() {
        let model = MPScreenTestModel()
        _ = host(MPTabTestView(model: model))

        XCTAssertEqual(screenClaimNames, ["TabA"])

        model.selectedTab = 1
        waitForCondition { self.screenClaimNames.count >= 2 }
        XCTAssertEqual(screenClaimNames, ["TabA", "TabB"])
    }

    func testSheetPresentationEmitsClaimWithDistinctController() {
        let model = MPScreenTestModel()
        let (_, rootController) = host(MPSheetTestView(model: model))

        XCTAssertEqual(screenClaimNames, ["BaseScreen"])
        XCTAssertTrue(recordedClaims.first?.controller === rootController)

        model.showSheet = true
        waitForCondition { self.recordedClaims.contains { $0.name == "SheetScreen" } }

        let sheetClaim = recordedClaims.first { $0.name == "SheetScreen" }
        XCTAssertNotNil(sheetClaim)
        XCTAssertNotNil(sheetClaim?.controller)
        XCTAssertFalse(sheetClaim?.controller === rootController)
    }

    func testForegroundReactivationDoesNotEmitDuplicateVisit() {
        _ = host(Text("Feed").mpScreen("FeedScreen", id: "main"))
        XCTAssertEqual(recordedClaims.map(\.name), ["FeedScreen"])

        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        pumpRunLoop()

        XCTAssertEqual(recordedClaims.map(\.name), ["FeedScreen"])
    }

    func testMpNoTrackOptOutAndToggleAndDismantleCleanup() {
        let model = MPScreenTestModel()
        let (_, controller) = host(MPNoTrackTestView(model: model))

        let optOutRecords = recordedClaims.filter { $0.noTrackFlag != nil }
        XCTAssertTrue(optOutRecords.contains { $0.noTrackFlag == true && $0.controller === controller })
        XCTAssertTrue(recordedClaims.filter { !$0.name.isEmpty }.isEmpty)

        model.noTrackDisabled = false
        pumpRunLoop()
        XCTAssertEqual(recordedClaims.last?.noTrackFlag, false)

        model.noTrackDisabled = true
        pumpRunLoop()
        XCTAssertEqual(recordedClaims.last?.noTrackFlag, true)

        // Dismantling the view with .mpNoTrack releases the opt-out.
        model.showNoTrackView = false
        pumpRunLoop()
        XCTAssertEqual(recordedClaims.last?.noTrackFlag, false)
    }

    func testMpNoTrackSurvivesDisappearReturnAndAllowsManualLogScreenEvent() {
        let recorder = enableCorePipeline(autoTracking: true)
        let model = MPScreenTestModel()
        let first = UIHostingController(rootView: MPNoTrackHostView(model: model))
        let nav = UINavigationController(rootViewController: first)
        _ = makeTestWindow(rootViewController: nav)
        pumpRunLoop(0.2)

        // Automatic tracking must be suppressed on the .mpNoTrack hosting controller.
        XCTAssertTrue(recorder.events.isEmpty)

        // Navigating away (onDisappear) and popping back must NOT emit an automatic view for first.
        let second = UIHostingController(rootView: MPTrackedHostView())
        nav.pushViewController(second, animated: false)
        waitForEvents(recorder, count: 1)
        XCTAssertEqual(recorder.events.map(\.name), ["MPTrackedHostView"])

        nav.popViewController(animated: false)
        pumpRunLoop(0.2)
        XCTAssertEqual(recorder.events.map(\.name), ["MPTrackedHostView"])

        // Manual logScreenEvent: still uploads normally while .mpNoTrack is active.
        let manualEvent = MPEvent(name: "ManualUnderNoTrack", type: .navigation)
        XCTAssertNotNil(manualEvent)
        if let manualEvent {
            manualEvent.shouldUploadEvent = true
            MParticle.sharedInstance().logScreenEvent(manualEvent)
        }
        pumpRunLoop(0.2)
        XCTAssertEqual(recorder.events.map(\.name), ["MPTrackedHostView", "ManualUnderNoTrack"])
        XCTAssertEqual(recorder.events.last?.shouldUploadEvent, true)
        XCTAssertEqual(recorder.events.last?.isAutoPageView, false)
    }

    func testCrossSceneIsolationCarriesDistinctHostControllers() {
        let (_, controllerA) = host(Text("Scene A").mpScreen("SceneAScreen"))
        let (_, controllerB) = host(Text("Scene B").mpScreen("SceneBScreen"))

        let screenClaims = recordedClaims.filter { !$0.name.isEmpty }
        XCTAssertEqual(screenClaims.map(\.name), ["SceneAScreen", "SceneBScreen"])
        guard screenClaims.count == 2 else {
            return
        }
        XCTAssertTrue(screenClaims[0].controller === controllerA)
        XCTAssertTrue(screenClaims[1].controller === controllerB)
        XCTAssertFalse(controllerA === controllerB)
    }

    func testCallbackOrderRacesEmitSingleClaimedEventWithAutoTrackingOn() {
        let recorder = enableCorePipeline(autoTracking: true)

        // Order A: SwiftUI .mpScreen claim executes before explicit viewDidAppear.
        let (_, controllerA) = host(MPTrackedHostView().mpScreen("RaceScreenA"))
        controllerA.viewDidAppear(false)
        pumpRunLoop(0.2)

        XCTAssertEqual(recorder.events.map(\.name), ["RaceScreenA"])
        XCTAssertEqual(recorder.events.first?.isAutoPageView, false)
        XCTAssertNotNil(recorder.events.first?.screenViewId)

        // Order B: UIKit viewDidAppear fires before SwiftUI claim executes on same run-loop turn.
        recorder.reset()
        let controllerB = UIHostingController(rootView: MPTrackedHostView())
        let windowB = makeTestWindow(rootViewController: controllerB)
        controllerB.viewDidAppear(false)
        MPSwiftUIClaimBridge.claimScreen(
            name: "RaceScreenB",
            attributes: ["order": "uikit-first"],
            controller: controllerB,
            scene: windowB.windowScene,
            claimId: "race-b"
        )
        pumpRunLoop(0.2)

        XCTAssertEqual(recorder.events.map(\.name), ["RaceScreenB"])
        XCTAssertEqual(recorder.events.first?.isAutoPageView, false)
        XCTAssertEqual(recorder.events.first?.attributes?["order"] as? String, "uikit-first")
        XCTAssertNotNil(recorder.events.first?.screenViewId)
    }

    func testSameNameOutgoingDisappearDoesNotTriggerExtraAutoEvent() {
        let recorder = enableCorePipeline(autoTracking: true)
        let (_, controller) = host(MPTrackedHostView())
        recorder.reset()

        // Outgoing appearance claims "Product" (token-1), incoming claims "Product" (token-2) on same host.
        MPSwiftUIClaimBridge.claimScreen(
            name: "Product",
            attributes: ["item": "1"],
            controller: controller,
            scene: controller.viewIfLoaded?.window?.windowScene,
            claimId: "token-1"
        )
        MPSwiftUIClaimBridge.claimScreen(
            name: "Product",
            attributes: ["item": "2"],
            controller: controller,
            scene: controller.viewIfLoaded?.window?.windowScene,
            claimId: "token-2"
        )
        // Outgoing view's onDisappear releases token-1 after incoming claim arrived.
        MPSwiftUIClaimBridge.releaseClaim(
            name: "Product",
            claimId: "token-1",
            controller: controller,
            scene: controller.viewIfLoaded?.window?.windowScene
        )
        pumpRunLoop(0.2)

        XCTAssertEqual(recorder.events.map(\.name), ["Product", "Product"])
        XCTAssertTrue(recorder.events.allSatisfy { !$0.isAutoPageView })
    }

    func testSdkOptOutSuppressesCoreSelectorClaimAndControlAfterOptIn() {
        let recorder = enableCorePipeline(autoTracking: true)
        MParticle.sharedInstance().optOut = true

        _ = host(Text("OptedOut").mpScreen("OptedOutScreen"))
        pumpRunLoop(0.2)
        XCTAssertTrue(recorder.events.isEmpty)

        MParticle.sharedInstance().optOut = false
        _ = host(Text("OptedIn").mpScreen("OptedInScreen"))
        pumpRunLoop(0.2)
        XCTAssertEqual(recorder.events.map(\.name), ["OptedInScreen"])
        XCTAssertNotNil(recorder.events.first?.screenViewId)
    }
}
