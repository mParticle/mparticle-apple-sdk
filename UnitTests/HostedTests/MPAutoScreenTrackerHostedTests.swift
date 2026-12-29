import mParticle_Apple_SDK
import ObjectiveC
#if canImport(SwiftUI)
import SwiftUI
#endif
import UIKit
import XCTest
@testable internal import mParticle_Apple_SDK_Swift

private extension MPAutoScreenTracker {
    func configureCallbacks(
        isOptedOut: (() -> Bool)? = nil,
        isManualLatched: (() -> Bool)? = nil,
        emitResolved: @escaping (String, [String: Any], UIViewController, UIWindowScene?, @escaping (Bool) -> Void) -> Void
    ) {
        configureCallbacksRaw(isOptedOut: isOptedOut, isManualLatched: isManualLatched, emit: emitResolved)
    }
}

private struct EmittedHostedScreen {
    let name: String
    let screenViewId: String?
    let controller: UIViewController
    let scene: UIWindowScene?
}

private final class RealWindowHomeViewController: UIViewController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class RealWindowSecondSceneViewController: UIViewController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class RealWindowSheetViewController: UIViewController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class RealWindowSheetDetailViewController: UIViewController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class RealWindowCustomContainerViewController: UIViewController {
    private var currentChild: UIViewController?

    func setChild(_ child: UIViewController) {
        if let existing = currentChild {
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
        }
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
        child.didMove(toParent: self)
        currentChild = child
        view.layoutIfNeeded()
    }
}

private final class RealWindowNavController: UINavigationController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class RealWindowAlertController: UIAlertController {
    var onViewDidAppear: ((UIViewController) -> Void)?
    var onViewDidDisappear: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        onViewDidDisappear?(self)
    }
}

private final class FlutterViewController: UIViewController {}

private final class DepartingWindowSceneStub: NSObject {
    override func isKind(of aClass: AnyClass) -> Bool {
        aClass == UIWindowScene.self || super.isKind(of: aClass)
    }
}

final class MPAutoScreenTrackerHostedTests: XCTestCase {
    override func setUp() {
        super.setUp()
        MPAutoScreenTracker.isWindowSceneEligibleOverride = { _ in true }
    }

    override func tearDown() {
        MPAutoScreenTracker.isWindowSceneEligibleOverride = nil
        super.tearDown()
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
        window.layoutIfNeeded()
        return window
    }

    private func teardownWindow(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private func drainMainQueue(description: String = "settle") {
        let exp = expectation(description: description)
        DispatchQueue.main.async {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 2.0)
    }

    private func waitForLifecyclePass(_ seconds: TimeInterval = 0.15) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        drainMainQueue(description: "lifecycle settle")
    }

    #if os(iOS)
    private func withAppExtensionBundlePath<T>(_ body: () throws -> T) rethrows -> T {
        let selector = #selector(getter: Bundle.bundlePath)
        guard let method = class_getInstanceMethod(Bundle.self, selector) else {
            return try body()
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
        return try body()
    }

    func testAppExtensionGuardDisablesTrackerAndActiveTargetWindow() {
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        XCTAssertTrue(MPScreenViewIdManager.hasActivePlacementWindow(autoTrackingEnabled: true))
        XCTAssertTrue(MPScreenViewIdManager.hasActivePlacementWindow(autoTrackingEnabled: false))

        let appearSelector = #selector(UIViewController.viewDidAppear(_:))
        let appearMethod = class_getInstanceMethod(UIViewController.self, appearSelector)
        let impBefore = appearMethod.map { method_getImplementation($0) }
        let hooksWereInstalled = MPAutoScreenTracker.shared.areHooksInstalled

        withAppExtensionBundlePath {
            XCTAssertTrue(MPStateMachinePRIVATE.isAppExtension())
            XCTAssertFalse(MPScreenViewIdManager.hasActivePlacementWindow(autoTrackingEnabled: true))
            XCTAssertFalse(MPScreenViewIdManager.hasActivePlacementWindow(autoTrackingEnabled: false))

            let tracker = MPAutoScreenTracker()
            tracker.setEnabled(true, installSwizzles: true)
            XCTAssertFalse(tracker.isEnabled)
            XCTAssertFalse(tracker.areHooksInstalled)

            MPAutoScreenTracker.installAppearanceHooksIfNeeded()
            if !hooksWereInstalled, let appearMethod {
                XCTAssertEqual(method_getImplementation(appearMethod), impBefore)
            }
        }

        XCTAssertFalse(MPStateMachinePRIVATE.isAppExtension())
        XCTAssertTrue(MPScreenViewIdManager.hasActivePlacementWindow(autoTrackingEnabled: true))
    }
    #endif

    private func withTemporarySharedCallbacks(
        _ shared: MPAutoScreenTracker,
        isOptedOut: @escaping () -> Bool,
        isManualLatched: @escaping () -> Bool,
        emit: @escaping (String, [String: Any], UIViewController, UIWindowScene?, @escaping (Bool) -> Void) -> Void,
        body: () -> Void
    ) {
        let ivarNames = ["_isOptedOutProvider", "_isManualLatchedProvider", "_emitAutomaticScreen"]
        let saved: [(Ivar, Any?)] = ivarNames.compactMap { name in
            guard let ivar = class_getInstanceVariable(MPAutoScreenTracker.self, name) else {
                return nil
            }
            return (ivar, object_getIvar(shared, ivar))
        }
        XCTAssertEqual(saved.count, ivarNames.count, "Expected MPAutoScreenTracker callback ivars to exist")
        shared.configureCallbacksRaw(
            isOptedOut: isOptedOut,
            isManualLatched: isManualLatched,
            emit: emit
        )
        defer {
            for (ivar, value) in saved {
                object_setIvar(shared, ivar, value)
            }
            shared.notifyAutoScreenActiveStateDidChange()
        }
        body()
    }

    func testBeforeAppearanceHooksThirdPartySwizzlesCoexistOncePerPage() throws {
        let shared = MPAutoScreenTracker.shared
        let appearIMP = class_getInstanceMethod(UIViewController.self, #selector(UIViewController.viewDidAppear(_:)))
            .map { method_getImplementation($0) }
        guard !shared.areHooksInstalled,
              !ThirdPartySwizzleState.preHooksInstalled,
              appearIMP.map({ imp_getBlock($0) == nil }) ?? true else {
            throw XCTSkip("MPAutoScreenTracker appearance hooks were already installed earlier in this test process.")
        }

        let page1 = RealWindowHomeViewController()
        let page2 = RealWindowSheetDetailViewController()
        page2.modalPresentationStyle = .fullScreen
        let trackedIDs: Set<ObjectIdentifier> = [ObjectIdentifier(page1), ObjectIdentifier(page2)]
        let setImpRecorder = SwizzleHookRecorder(trackedIDs: trackedIDs)
        let exchangeRecorder = SwizzleHookRecorder(trackedIDs: trackedIDs)

        ThirdPartySwizzleState.installPreHooksIfNeeded()
        ThirdPartySwizzleState.preRecorders = (setImpRecorder, exchangeRecorder)
        defer { ThirdPartySwizzleState.preRecorders = nil }

        let wasEnabled = shared.isEnabled
        var emitted: [String] = []
        withTemporarySharedCallbacks(
            shared,
            isOptedOut: { false },
            isManualLatched: { false },
            emit: { name, _, _, _, completion in
                emitted.append(name)
                completion(true)
            },
            body: {
                shared.resetAllState()
                shared.setEnabled(true, installSwizzles: true)
                defer {
                    shared.setEnabled(wasEnabled, installSwizzles: false)
                    shared.resetAllState()
                }
                waitForLifecyclePass()
                emitted.removeAll()
                setImpRecorder.reset()
                exchangeRecorder.reset()

                var page1Appear = 0
                var page1Disappear = 0
                var page2Appear = 0
                var page2Disappear = 0
                page1.onViewDidAppear = { _ in page1Appear += 1 }
                page1.onViewDidDisappear = { _ in page1Disappear += 1 }
                page2.onViewDidAppear = { _ in page2Appear += 1 }
                page2.onViewDidDisappear = { _ in page2Disappear += 1 }

                let window = makeTestWindow(rootViewController: page1)
                defer { teardownWindow(window) }
                waitForLifecyclePass()

                let presentExp = expectation(description: "present detail vc (pre-hook coexistence)")
                page1.present(page2, animated: false) { presentExp.fulfill() }
                wait(for: [presentExp], timeout: 2.0)
                waitForLifecyclePass()

                let dismissExp = expectation(description: "dismiss detail vc (pre-hook coexistence)")
                page1.dismiss(animated: false) { dismissExp.fulfill() }
                wait(for: [dismissExp], timeout: 2.0)
                waitForLifecyclePass()

                XCTAssertEqual(page1Appear, 2)
                XCTAssertEqual(page1Disappear, 1)
                XCTAssertEqual(page2Appear, 1)
                XCTAssertEqual(page2Disappear, 1)

                XCTAssertFalse(setImpRecorder.reentryDetected)
                XCTAssertFalse(exchangeRecorder.reentryDetected)
                XCTAssertEqual(setImpRecorder.appearCount(for: page1), page1Appear)
                XCTAssertEqual(setImpRecorder.disappearCount(for: page1), page1Disappear)
                XCTAssertEqual(setImpRecorder.appearCount(for: page2), page2Appear)
                XCTAssertEqual(setImpRecorder.disappearCount(for: page2), page2Disappear)
                XCTAssertEqual(exchangeRecorder.appearCount(for: page1), page1Appear)
                XCTAssertEqual(exchangeRecorder.disappearCount(for: page1), page1Disappear)
                XCTAssertEqual(exchangeRecorder.appearCount(for: page2), page2Appear)
                XCTAssertEqual(exchangeRecorder.disappearCount(for: page2), page2Disappear)
                XCTAssertEqual(
                    emitted,
                    ["RealWindowHomeViewController", "RealWindowSheetDetailViewController", "RealWindowHomeViewController"]
                )
            }
        )
    }

    func testThirdPartySwizzlesInstalledAfterAppearanceHooksCoexistOncePerPage() {
        let shared = MPAutoScreenTracker.shared
        let wasEnabled = shared.isEnabled
        var emitted: [String] = []
        withTemporarySharedCallbacks(
            shared,
            isOptedOut: { false },
            isManualLatched: { false },
            emit: { name, _, _, _, completion in
                emitted.append(name)
                completion(true)
            },
            body: {
                shared.resetAllState()
                shared.setEnabled(true, installSwizzles: true)
                defer {
                    shared.setEnabled(wasEnabled, installSwizzles: false)
                    shared.resetAllState()
                }
                waitForLifecyclePass()

                let page1 = RealWindowHomeViewController()
                let page2 = RealWindowSheetDetailViewController()
                page2.modalPresentationStyle = .fullScreen
                let trackedIDs: Set<ObjectIdentifier> = [ObjectIdentifier(page1), ObjectIdentifier(page2)]
                let setImpRecorder = SwizzleHookRecorder(trackedIDs: trackedIDs)
                let exchangeRecorder = SwizzleHookRecorder(trackedIDs: trackedIDs)

                let appearSel = #selector(UIViewController.viewDidAppear(_:))
                let disappearSel = #selector(UIViewController.viewDidDisappear(_:))
                let postAppearSel = #selector(UIViewController.mpTest_postThirdPartyAppear(_:))
                let postDisappearSel = #selector(UIViewController.mpTest_postThirdPartyDisappear(_:))
                guard let appearMethod = class_getInstanceMethod(UIViewController.self, appearSel),
                      let disappearMethod = class_getInstanceMethod(UIViewController.self, disappearSel),
                      let postAppearMethod = class_getInstanceMethod(UIViewController.self, postAppearSel),
                      let postDisappearMethod = class_getInstanceMethod(UIViewController.self, postDisappearSel) else {
                    XCTFail("Expected UIViewController lifecycle methods to exist")
                    return
                }

                typealias ViewLifecycleIMP = @convention(c) (AnyObject, Selector, Bool) -> Void
                let origAppearIMP = method_getImplementation(appearMethod)
                let origDisappearIMP = method_getImplementation(disappearMethod)
                let origAppear = unsafeBitCast(origAppearIMP, to: ViewLifecycleIMP.self)
                let origDisappear = unsafeBitCast(origDisappearIMP, to: ViewLifecycleIMP.self)

                // Style A: method_setImplementation wrapping (Sentry/Datadog/New Relic style).
                let appearBlock: @convention(block) (AnyObject, Bool) -> Void = { receiver, animated in
                    guard let vc = receiver as? UIViewController else {
                        origAppear(receiver, appearSel, animated)
                        return
                    }
                    if !setImpRecorder.enterAppear(vc) { return }
                    defer { setImpRecorder.exitAppear(vc) }
                    origAppear(receiver, appearSel, animated)
                }
                let disappearBlock: @convention(block) (AnyObject, Bool) -> Void = { receiver, animated in
                    guard let vc = receiver as? UIViewController else {
                        origDisappear(receiver, disappearSel, animated)
                        return
                    }
                    if !setImpRecorder.enterDisappear(vc) { return }
                    defer { setImpRecorder.exitDisappear(vc) }
                    origDisappear(receiver, disappearSel, animated)
                }
                method_setImplementation(appearMethod, imp_implementationWithBlock(appearBlock))
                method_setImplementation(disappearMethod, imp_implementationWithBlock(disappearBlock))

                // Style B: method_exchangeImplementations wrapping (Firebase/Amplitude style).
                ThirdPartySwizzleState.postExchangeRecorder = exchangeRecorder
                method_exchangeImplementations(appearMethod, postAppearMethod)
                method_exchangeImplementations(disappearMethod, postDisappearMethod)
                defer {
                    // Undo in reverse order so MPAutoScreenTracker's underlying hook remains intact.
                    method_exchangeImplementations(disappearMethod, postDisappearMethod)
                    method_exchangeImplementations(appearMethod, postAppearMethod)
                    ThirdPartySwizzleState.postExchangeRecorder = nil
                    method_setImplementation(disappearMethod, origDisappearIMP)
                    method_setImplementation(appearMethod, origAppearIMP)
                }

                emitted.removeAll()
                var page1Appear = 0
                var page1Disappear = 0
                var page2Appear = 0
                var page2Disappear = 0
                page1.onViewDidAppear = { _ in page1Appear += 1 }
                page1.onViewDidDisappear = { _ in page1Disappear += 1 }
                page2.onViewDidAppear = { _ in page2Appear += 1 }
                page2.onViewDidDisappear = { _ in page2Disappear += 1 }

                let window = makeTestWindow(rootViewController: page1)
                defer { teardownWindow(window) }
                waitForLifecyclePass()

                let presentExp = expectation(description: "present detail vc (post-hook coexistence)")
                page1.present(page2, animated: false) { presentExp.fulfill() }
                wait(for: [presentExp], timeout: 2.0)
                waitForLifecyclePass()

                let dismissExp = expectation(description: "dismiss detail vc (post-hook coexistence)")
                page1.dismiss(animated: false) { dismissExp.fulfill() }
                wait(for: [dismissExp], timeout: 2.0)
                waitForLifecyclePass()

                XCTAssertEqual(page1Appear, 2)
                XCTAssertEqual(page1Disappear, 1)
                XCTAssertEqual(page2Appear, 1)
                XCTAssertEqual(page2Disappear, 1)

                XCTAssertFalse(setImpRecorder.reentryDetected)
                XCTAssertFalse(exchangeRecorder.reentryDetected)
                XCTAssertEqual(setImpRecorder.appearCount(for: page1), page1Appear)
                XCTAssertEqual(setImpRecorder.disappearCount(for: page1), page1Disappear)
                XCTAssertEqual(setImpRecorder.appearCount(for: page2), page2Appear)
                XCTAssertEqual(setImpRecorder.disappearCount(for: page2), page2Disappear)
                XCTAssertEqual(exchangeRecorder.appearCount(for: page1), page1Appear)
                XCTAssertEqual(exchangeRecorder.disappearCount(for: page1), page1Disappear)
                XCTAssertEqual(exchangeRecorder.appearCount(for: page2), page2Appear)
                XCTAssertEqual(exchangeRecorder.disappearCount(for: page2), page2Disappear)
                XCTAssertEqual(
                    emitted,
                    ["RealWindowHomeViewController", "RealWindowSheetDetailViewController", "RealWindowHomeViewController"]
                )
            }
        )
    }

    func testRealWindowPageSheetPresentationAndDismissalRelogsUnderlyingScreenAndMatchesPlacementId() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        XCTAssertNotNil(window.windowScene)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "real window home appear")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let firstHomeId = emitted.first?.screenViewId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        let sheet = RealWindowSheetViewController()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        var sawDetachedDisappear = false
        sheet.onViewDidAppear = { [weak tracker] vc in tracker?.handleViewDidAppear(vc) }
        sheet.onViewDidDisappear = { [weak tracker] vc in
            if vc.isBeingDismissed && vc.viewIfLoaded?.window == nil && vc.presentingViewController == nil {
                sawDetachedDisappear = true
            }
            tracker?.handleViewDidDisappear(vc)
        }

        let presentExp = expectation(description: "real pageSheet present")
        home.present(sheet, animated: false) {
            presentExp.fulfill()
        }
        wait(for: [presentExp], timeout: 2.0)
        drainMainQueue(description: "real pageSheet appear settle")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController", "RealWindowSheetViewController"])
        XCTAssertTrue(emitted.last?.controller === sheet)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)

        let dismissExp = expectation(description: "real pageSheet dismiss")
        sheet.dismiss(animated: false) {
            dismissExp.fulfill()
        }
        wait(for: [dismissExp], timeout: 2.0)
        drainMainQueue(description: "real pageSheet dismiss settle")

        XCTAssertTrue(sawDetachedDisappear)
        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSheetViewController",
                "RealWindowHomeViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let secondHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(secondHomeId)
        XCTAssertNotEqual(secondHomeId, firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondHomeId)
    }

    func testRealWindowPresentedNavigationSheetPushAndDismissalRelogsUnderlyingScreen() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        XCTAssertNotNil(window.windowScene)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "real window home appear before nav sheet")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let firstHomeId = emitted.first?.screenViewId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        let sheetRoot = RealWindowSheetViewController()
        let sheetNav = RealWindowNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .formSheet
        #else
        sheetNav.modalPresentationStyle = .overCurrentContext
        #endif
        var sawDetachedDisappear = false
        sheetRoot.onViewDidAppear = { [weak tracker] vc in tracker?.handleViewDidAppear(vc) }
        sheetRoot.onViewDidDisappear = { [weak tracker] vc in
            let dismissing = vc.isBeingDismissed || vc.navigationController?.isBeingDismissed == true
            if dismissing && vc.viewIfLoaded?.window == nil && vc.presentingViewController == nil {
                sawDetachedDisappear = true
            }
            tracker?.handleViewDidDisappear(vc)
        }
        sheetNav.onViewDidAppear = { [weak tracker] vc in tracker?.handleViewDidAppear(vc) }
        sheetNav.onViewDidDisappear = { [weak tracker] vc in
            if vc.isBeingDismissed && vc.viewIfLoaded?.window == nil && vc.presentingViewController == nil {
                sawDetachedDisappear = true
            }
            tracker?.handleViewDidDisappear(vc)
        }

        let presentExp = expectation(description: "real formSheet nav present")
        home.present(sheetNav, animated: false) {
            presentExp.fulfill()
        }
        wait(for: [presentExp], timeout: 2.0)
        drainMainQueue(description: "real formSheet nav appear settle")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController", "RealWindowSheetViewController"])
        XCTAssertTrue(emitted.last?.controller === sheetRoot)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)

        let sheetDetail = RealWindowSheetDetailViewController()
        let pushAppearExp = expectation(description: "real formSheet pushed detail appear")
        var didFulfillPushAppear = false
        sheetDetail.onViewDidAppear = { [weak tracker] vc in
            tracker?.handleViewDidAppear(vc)
            if !didFulfillPushAppear {
                didFulfillPushAppear = true
                pushAppearExp.fulfill()
            }
        }
        sheetDetail.onViewDidDisappear = { [weak tracker] vc in
            let dismissing = vc.isBeingDismissed || vc.navigationController?.isBeingDismissed == true
            if dismissing && vc.viewIfLoaded?.window == nil && vc.presentingViewController == nil {
                sawDetachedDisappear = true
            }
            tracker?.handleViewDidDisappear(vc)
        }
        sheetNav.pushViewController(sheetDetail, animated: false)
        wait(for: [pushAppearExp], timeout: 2.0)
        drainMainQueue(description: "real formSheet push appear settle")
        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSheetViewController",
                "RealWindowSheetDetailViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === sheetDetail)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)

        let dismissExp = expectation(description: "real formSheet nav dismiss after push")
        sheetNav.dismiss(animated: false) {
            dismissExp.fulfill()
        }
        wait(for: [dismissExp], timeout: 2.0)
        drainMainQueue(description: "real formSheet nav dismiss settle")

        XCTAssertTrue(sawDetachedDisappear)
        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSheetViewController",
                "RealWindowSheetDetailViewController",
                "RealWindowHomeViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let secondHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(secondHomeId)
        XCTAssertNotEqual(secondHomeId, firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondHomeId)
    }

    func testRealWindowSkippedModalDismissalKeepsScreenAndId() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        XCTAssertNotNil(window.windowScene)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "real window home appear before alert")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let originalId = emitted.first?.screenViewId
        XCTAssertNotNil(originalId)

        let alert = RealWindowAlertController(title: "Notice", message: "Check", preferredStyle: .alert)
        var sawDismissingDisappear = false
        alert.onViewDidAppear = { [weak tracker] vc in tracker?.handleViewDidAppear(vc) }
        alert.onViewDidDisappear = { [weak tracker] vc in
            if vc.isBeingDismissed {
                sawDismissingDisappear = true
            }
            tracker?.handleViewDidDisappear(vc)
        }

        let presentExp = expectation(description: "real alert present")
        home.present(alert, animated: false) {
            presentExp.fulfill()
        }
        wait(for: [presentExp], timeout: 2.0)
        drainMainQueue(description: "real alert appear settle")
        XCTAssertEqual(emitted.count, 1)

        let dismissExp = expectation(description: "real alert dismiss")
        alert.dismiss(animated: false) {
            dismissExp.fulfill()
        }
        wait(for: [dismissExp], timeout: 2.0)
        drainMainQueue(description: "real alert dismiss settle")

        XCTAssertTrue(sawDismissingDisappear)
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), originalId)
    }

    func testOpeningAndClosingSecondWindowSceneRelogsUnderlyingScreenAndMatchesPlacementId() throws {
#if os(tvOS)
        throw XCTSkip("Multiple UIWindowScenes require iPadOS.")
#else
        guard let app = UIApplication.value(forKey: "sharedApplication") as? UIApplication,
              app.supportsMultipleScenes else {
            throw XCTSkip("Multiple UIWindowScenes require an iPadOS simulator.")
        }

        MPAutoScreenTracker.isWindowSceneEligibleOverride = nil

        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected primary window to be attached to a UIWindowScene")
            return
        }

        let tracker = MPAutoScreenTracker()
        let idManager = MPScreenViewIdManager(autoTrackingEnabled: true)
        var emitted: [EmittedHostedScreen] = []
        var onEmit: (() -> Void)?
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
            onEmit?()
        })
        tracker.setEnabled(true, installSwizzles: true)
        defer { tracker.setEnabled(false, installSwizzles: false) }

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "first scene home appear")
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === scene1)
        let firstHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        let existingSessionIDs = Set(app.connectedScenes.map { $0.session.persistentIdentifier })
        var openedScene: UIWindowScene?
        var openedSessionID: String?
        var secondWindow: UIWindow?
        let secondVC = RealWindowSecondSceneViewController()
        let activateExp = expectation(description: "second UIWindowScene activates")
        var didActivate = false
        let connectObserver = NotificationCenter.default.addObserver(
            forName: UIScene.willConnectNotification,
            object: nil,
            queue: .main
        ) { note in
            guard openedSessionID == nil,
                  let candidate = note.object as? UIWindowScene,
                  !existingSessionIDs.contains(candidate.session.persistentIdentifier) else {
                return
            }
            openedScene = candidate
            openedSessionID = candidate.session.persistentIdentifier
            let window = UIWindow(windowScene: candidate)
            window.frame = candidate.coordinateSpace.bounds
            window.rootViewController = secondVC
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            secondWindow = window
        }
        let activateObserver = NotificationCenter.default.addObserver(
            forName: UIScene.didActivateNotification,
            object: nil,
            queue: .main
        ) { note in
            guard !didActivate,
                  let candidate = note.object as? UIWindowScene,
                  let expectedSessionID = openedSessionID,
                  candidate.session.persistentIdentifier == expectedSessionID,
                  candidate === openedScene else {
                return
            }
            didActivate = true
            activateExp.fulfill()
        }
        defer {
            NotificationCenter.default.removeObserver(connectObserver)
            NotificationCenter.default.removeObserver(activateObserver)
        }

        if #available(iOS 17.0, *) {
            let request = UISceneSessionActivationRequest()
            app.activateSceneSession(for: request) { error in
                XCTFail("Failed to activate second scene session: \(error)")
            }
        } else {
            app.requestSceneSessionActivation(nil, userActivity: nil, options: nil) { error in
                XCTFail("Failed to activate second scene session: \(error)")
            }
        }

        wait(for: [activateExp], timeout: 5.0)
        guard let scene2 = openedScene,
              let window2 = secondWindow,
              let expectedSessionID = openedSessionID,
              scene2.session.persistentIdentifier == expectedSessionID else {
            XCTFail("Expected a second UIWindowScene matching the requested session")
            return
        }
        XCTAssertFalse(scene2 === scene1)
        defer {
            teardownWindow(window2)
            if app.connectedScenes.contains(scene2) {
                app.requestSceneSessionDestruction(scene2.session, options: nil, errorHandler: nil)
            }
        }

        drainMainQueue(description: "second scene activation settle")
        let disconnectExp = expectation(description: "second UIWindowScene disconnects")
        var didDisconnect = false
        let disconnectObserver = NotificationCenter.default.addObserver(
            forName: UIScene.didDisconnectNotification,
            object: scene2,
            queue: .main
        ) { _ in
            guard !didDisconnect else { return }
            didDisconnect = true
            disconnectExp.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(disconnectObserver) }

        if scene1.activationState == .foregroundActive && scene2.activationState == .foregroundActive {
            tracker.handleViewDidAppear(secondVC)
            drainMainQueue(description: "split-view dual active scenes decline emission")
            XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])

            app.requestSceneSessionDestruction(scene2.session, options: nil) { error in
                XCTFail("Failed to destroy second scene session: \(error)")
            }
            wait(for: [disconnectExp], timeout: 5.0)
            drainMainQueue(description: "post-disconnect settle without duplicate")
            XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
            XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)
            return
        }

        XCTAssertEqual(
            emitted.map(\.name),
            ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"]
        )
        XCTAssertTrue(emitted.last?.controller === secondVC)
        XCTAssertTrue(emitted.last?.scene === scene2)
        let secondSceneId = emitted.last?.screenViewId
        XCTAssertNotNil(secondSceneId)
        XCTAssertNotEqual(secondSceneId, firstHomeId)

        let relogExp = expectation(description: "underlying first scene re-logs on second scene close")
        var didRelog = false
        onEmit = {
            if !didRelog && emitted.count >= 3 {
                didRelog = true
                relogExp.fulfill()
            }
        }

        app.requestSceneSessionDestruction(scene2.session, options: nil) { error in
            XCTFail("Failed to destroy second scene session: \(error)")
        }

        wait(for: [disconnectExp, relogExp], timeout: 5.0)
        onEmit = nil
        drainMainQueue(description: "post-disconnect settle")

        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSecondSceneViewController",
                "RealWindowHomeViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === scene1)
        let returnedHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(returnedHomeId)
        XCTAssertNotEqual(returnedHomeId, firstHomeId)
        XCTAssertNotEqual(returnedHomeId, secondSceneId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), returnedHomeId)

        NotificationCenter.default.post(name: UIScene.didActivateNotification, object: scene1)
        drainMainQueue(description: "no duplicate after return")
        XCTAssertEqual(emitted.count, 3)
#endif
    }

    func testClosingSecondSceneRelogsUnderlyingScreenAndMatchesPlacementId() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }
        XCTAssertNil(window2.windowScene)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: scene1,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        XCTAssertTrue(emitted.last?.scene === scene1)
        let firstHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(
            emitted.map(\.name),
            ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"]
        )
        XCTAssertNil(emitted.last?.scene)
        let secondId = emitted.last?.screenViewId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstHomeId)

        tracker.handleSceneDidActivate(
            Notification(name: UIScene.didActivateNotification, object: scene1)
        )
        drainMainQueue(description: "scene1 reactivates after second scene")

        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSecondSceneViewController",
                "RealWindowHomeViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === scene1)
        let returnedHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(returnedHomeId)
        XCTAssertNotEqual(returnedHomeId, firstHomeId)
        XCTAssertNotEqual(returnedHomeId, secondId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), returnedHomeId)

        tracker.handleSceneDidActivate(
            Notification(name: UIScene.didActivateNotification, object: scene1)
        )
        drainMainQueue(description: "scene1 deduplicates after re-log")
        XCTAssertEqual(emitted.count, 3)
    }

    func testReturningToSceneWithSwiftUIClaimAfterSecondSceneEmissionRestoresClaimNameAndId() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }
        XCTAssertNil(window2.windowScene)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: scene1,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let claimToken = tracker.claimSwiftUIScreenRaw(
            name: "HomeClaim",
            claimId: "home-claim-id",
            attributes: ["tab": "main"],
            controller: home,
            scene: scene1
        )
        tracker.commitSwiftUIScreenClaim(token: claimToken, controller: home, scene: scene1)
        let firstClaimId = idManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: MPScreenViewIdManager.snapshot(for: home, scene: scene1, autoTrackingEnabled: true)
        )
        XCTAssertNotNil(firstClaimId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstClaimId)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted.map(\.name), ["RealWindowSecondSceneViewController"])
        let secondId = emitted.last?.screenViewId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstClaimId)

        tracker.handleSceneDidActivate(
            Notification(name: UIScene.didActivateNotification, object: scene1)
        )
        drainMainQueue(description: "scene1 restores suspended SwiftUI claim")

        XCTAssertEqual(
            emitted.map(\.name),
            ["RealWindowSecondSceneViewController", "HomeClaim"]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === scene1)
        let restoredClaimId = emitted.last?.screenViewId
        XCTAssertNotNil(restoredClaimId)
        XCTAssertNotEqual(restoredClaimId, firstClaimId)
        XCTAssertNotEqual(restoredClaimId, secondId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), restoredClaimId)

        tracker.handleSceneDidActivate(
            Notification(name: UIScene.didActivateNotification, object: scene1)
        )
        drainMainQueue(description: "scene1 does not duplicate restored claim")
        XCTAssertEqual(emitted.count, 2)
    }

    func testSceneDisconnectCleansUpStateAndBackgroundDoesNotDuplicateActiveScene() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        tracker.handleSceneDidEnterBackground(
            Notification(name: UIScene.didEnterBackgroundNotification, object: scene1)
        )
        drainMainQueue(description: "backgrounding sole scene does not double-log")
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        tracker.handleSceneDidDisconnect(
            Notification(name: UIScene.didDisconnectNotification, object: scene1)
        )
        drainMainQueue(description: "disconnect clears scene state")
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(
            emitted,
            ["RealWindowHomeViewController", "RealWindowHomeViewController"]
        )
    }

    func testBackgroundingOtherSceneSettlesSurvivingActiveSceneOnce() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        let idManager = MPScreenViewIdManager(autoTrackingEnabled: true)
        var emitted: [EmittedHostedScreen] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        let firstHomeId = emitted.last?.screenViewId
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted.count, 2)

        let departingScene = DepartingWindowSceneStub()
        tracker.handleSceneDidEnterBackground(
            Notification(name: UIScene.didEnterBackgroundNotification, object: departingScene)
        )
        drainMainQueue(description: "surviving active scene settles once")
        XCTAssertEqual(
            emitted.map(\.name),
            [
                "RealWindowHomeViewController",
                "RealWindowSecondSceneViewController",
                "RealWindowHomeViewController"
            ]
        )
        let returnedId = emitted.last?.screenViewId
        XCTAssertNotNil(returnedId)
        XCTAssertNotEqual(returnedId, firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), returnedId)

        tracker.handleSceneDidEnterBackground(
            Notification(name: UIScene.didEnterBackgroundNotification, object: departingScene)
        )
        drainMainQueue(description: "surviving active scene deduplicates")
        XCTAssertEqual(emitted.count, 3)
    }

    func testReturningToSceneWithSettledSwiftUIClaimRestoresClaimAndPreservesCallerScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        let idManager = MPScreenViewIdManager(autoTrackingEnabled: true)
        var emitted: [EmittedHostedScreen] = []
        var emittedAttrs: [[String: Any]] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, scene, completion in
            let callerId = attrs["screen_view_id"] as? String
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: callerId,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            emittedAttrs.append(attrs)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let callerVisitId = "caller-visit-id-1"
        let claimToken = tracker.claimSwiftUIScreenRaw(
            name: "HomeClaim",
            claimId: "home-claim-id",
            attributes: ["screen_view_id": callerVisitId, "tab": "main"],
            controller: home,
            scene: scene1
        )
        let firstId = idManager.mintOrAdoptScreenViewId(
            callerId: callerVisitId,
            optOut: false,
            snapshot: MPScreenViewIdManager.snapshot(for: home, scene: scene1, autoTrackingEnabled: true)
        )
        XCTAssertEqual(firstId, callerVisitId)
        tracker.commitSwiftUIScreenClaim(token: claimToken, controller: home, scene: scene1)

        // Settle the pending claim so only the committed claim remains before switching scenes.
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 0)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted.map(\.name), ["RealWindowSecondSceneViewController"])

        tracker.handleSceneDidActivate(
            Notification(name: UIScene.didActivateNotification, object: scene1)
        )
        drainMainQueue(description: "scene1 restores committed claim from suspended list")

        XCTAssertEqual(emitted.map(\.name), ["RealWindowSecondSceneViewController", "HomeClaim"])
        XCTAssertEqual(emittedAttrs.last?["screen_view_id"] as? String, callerVisitId)
        XCTAssertEqual(emittedAttrs.last?["tab"] as? String, "main")
        let restoredId = emitted.last?.screenViewId
        XCTAssertEqual(restoredId, callerVisitId)
        XCTAssertEqual(
            idManager.resolvePlacementScreenViewId(callerId: callerVisitId, optOut: false),
            restoredId
        )
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), restoredId)
    }

    func testRejectedAutomaticEmissionAndLateCompletionProtectPeerScene() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let detail = RealWindowSheetDetailViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        var mode = "accept"
        var delayedCompletion: ((Bool) -> Void)?
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            if mode == "reject" {
                completion(false)
            } else if mode == "delay" {
                delayedCompletion = completion
            } else {
                completion(true)
            }
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        mode = "reject"
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"])

        mode = "accept"
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 2, "Rejected emission on B must not invalidate A")

        mode = "delay"
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertNotNil(delayedCompletion)

        mode = "accept"
        window1.rootViewController = detail
        window1.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: detail, scene: scene1)
        XCTAssertEqual(emitted.last, "RealWindowSheetDetailViewController")
        let countBeforeLateCompletion = emitted.count

        delayedCompletion?(true)
        tracker.evaluateVisibleScreenNow(root: detail, scene: scene1)
        XCTAssertEqual(
            emitted.count,
            countBeforeLateCompletion,
            "Late completion from older peer emission must not invalidate newer scene state"
        )
    }

    func testSwiftUIClaimRollbackSmallChildAndCoveredModal() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        // 1. Rolled-back SwiftUI claim on B must not invalidate A.
        let rolledBackToken = tracker.claimSwiftUIScreenRaw(
            name: "FailedClaim",
            claimId: nil,
            attributes: nil,
            controller: secondVC,
            scene: nil
        )
        tracker.rollbackSwiftUIScreenClaim(token: rolledBackToken, controller: secondVC, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        // 2. Small embedded SwiftUI child commit on B must invalidate A.
        let smallChild = RealWindowSheetDetailViewController()
        secondVC.addChild(smallChild)
        smallChild.view.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        secondVC.view.addSubview(smallChild.view)
        smallChild.didMove(toParent: secondVC)
        window2.layoutIfNeeded()

        let smallToken = tracker.claimSwiftUIScreenRaw(
            name: "SmallEmbeddedClaim",
            claimId: nil,
            attributes: nil,
            controller: smallChild,
            scene: nil
        )
        tracker.commitSwiftUIScreenClaim(token: smallToken, controller: smallChild, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "RealWindowHomeViewController"])

        // 3. Modal-covered SwiftUI claim commit on B must invalidate A while preserving local suspension.
        let modal = RealWindowSheetViewController()
        modal.modalPresentationStyle = .fullScreen
        let presentExp = expectation(description: "present modal on window2")
        secondVC.present(modal, animated: false) { presentExp.fulfill() }
        wait(for: [presentExp], timeout: 2.0)
        defer { secondVC.dismiss(animated: false) }
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        let countBeforeCoveredClaim = emitted.count
        let coveredToken = tracker.claimSwiftUIScreenRaw(
            name: "CoveredClaim",
            claimId: nil,
            attributes: nil,
            controller: secondVC,
            scene: nil
        )
        tracker.commitSwiftUIScreenClaim(token: coveredToken, controller: secondVC, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, countBeforeCoveredClaim + 1)
        XCTAssertEqual(emitted.last, "RealWindowHomeViewController")
    }

    func testReturningToSceneWithNamedSwiftUISheetReplaysSheet() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        let sheet: UIViewController
        #if canImport(SwiftUI)
        sheet = UIHostingController(rootView: AnyView(EmptyView()))
        #else
        sheet = RealWindowSheetViewController()
        #endif
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        let presentExp = expectation(description: "present sheet over home")
        home.present(sheet, animated: false) { presentExp.fulfill() }
        wait(for: [presentExp], timeout: 2.0)
        defer { home.dismiss(animated: false) }

        let sheetToken = tracker.claimSwiftUIScreenRaw(
            name: "NamedSheet",
            claimId: "sheet-1",
            attributes: nil,
            controller: sheet,
            scene: scene1
        )
        tracker.commitSwiftUIScreenClaim(token: sheetToken, controller: sheet, scene: scene1)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"])

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(
            emitted,
            ["RealWindowHomeViewController", "RealWindowSecondSceneViewController", "NamedSheet"]
        )

        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 3, "Replayed sheet must deduplicate until dismissed")
    }

    #if canImport(SwiftUI)
    func testReturningToSceneWithAnyViewErasedRootRestoresPendingClaim() {
        let tracker = MPAutoScreenTracker()
        let erasedRoot = UIHostingController(rootView: AnyView(EmptyView()))
        let window1 = makeTestWindow(rootViewController: erasedRoot)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let claimToken = tracker.claimSwiftUIScreenRaw(
            name: "ErasedRootClaim",
            claimId: nil,
            attributes: nil,
            controller: erasedRoot,
            scene: scene1
        )
        tracker.commitSwiftUIScreenClaim(token: claimToken, controller: erasedRoot, scene: scene1)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted, ["RealWindowSecondSceneViewController"])

        tracker.evaluateVisibleScreenNow(root: erasedRoot, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowSecondSceneViewController", "ErasedRootClaim"])
    }
    #endif

    func testDeferredContainerRollbackAndNavigationPushBoundary() {
        let tracker = MPAutoScreenTracker()
        let container = RealWindowCustomContainerViewController()
        let child1 = RealWindowHomeViewController()
        let child2 = RealWindowSheetDetailViewController()
        let window1 = makeTestWindow(rootViewController: container)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        var rejectNext = false
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            if rejectNext {
                rejectNext = false
                completion(false)
            } else {
                completion(true)
            }
        })
        tracker.setEnabled(true, installSwizzles: false)

        // Claim on container before adding child so suppression target is deferred.
        let containerToken = tracker.claimSwiftUIScreenRaw(
            name: "ContainerClaim",
            claimId: nil,
            attributes: nil,
            controller: container,
            scene: scene1
        )
        tracker.commitSwiftUIScreenClaim(token: containerToken, controller: container, scene: scene1)
        container.setChild(child1)

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted, ["RealWindowSecondSceneViewController"])

        // Reject first restoration, then swap visible child and retry.
        rejectNext = true
        tracker.evaluateVisibleScreenNow(root: container, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowSecondSceneViewController", "ContainerClaim"])

        container.setChild(child2)
        tracker.evaluateVisibleScreenNow(root: container, scene: scene1)
        XCTAssertEqual(
            emitted,
            ["RealWindowSecondSceneViewController", "ContainerClaim", "ContainerClaim"],
            "Deferred flag must survive rollback so retry still restores ContainerClaim over child2"
        )

        // Deferred claim owned by a UINavigationController must not restore over a pushed screen.
        let nav = UINavigationController()
        window1.rootViewController = nav
        window1.layoutIfNeeded()

        let navToken = tracker.claimSwiftUIScreenRaw(
            name: "NavRootClaim",
            claimId: nil,
            attributes: nil,
            controller: nav,
            scene: scene1
        )
        tracker.commitSwiftUIScreenClaim(token: navToken, controller: nav, scene: scene1)

        let navRoot = RealWindowHomeViewController()
        let pushed = RealWindowSheetDetailViewController()
        nav.setViewControllers([navRoot, pushed], animated: false)
        window1.layoutIfNeeded()

        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)

        tracker.evaluateVisibleScreenNow(root: nav, scene: scene1)
        XCTAssertEqual(emitted.last, "RealWindowSheetDetailViewController")
    }

    func testBackgroundCompletionsInvalidatePeerSceneOnMainThread() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    home,
                    scene: scene1,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedHostedScreen] = []
        var pendingCompletion: ((Bool) -> Void)?
        var captureNext = false
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(
                callerId: nil,
                optOut: false,
                snapshot: snapshot
            )
            emitted.append(
                EmittedHostedScreen(
                    name: name,
                    screenViewId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            if captureNext {
                captureNext = false
                pendingCompletion = completion
            } else {
                completion(true)
            }
        })
        tracker.setEnabled(true, installSwizzles: false)

        // 1. Automatic emission: A settles once while B's completion is held, then B succeeds off-main.
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController"])
        let firstHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        captureNext = true
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted.map(\.name), ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"])
        let secondId = emitted.last?.screenViewId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstHomeId)
        guard let autoCompletion = pendingCompletion else {
            XCTFail("Expected captured automatic emission completion")
            return
        }
        pendingCompletion = nil

        // Close B and let A settle once before B's completion reaches the main queue.
        window2.isHidden = true
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 2, "Return is suppressed while peer emission is still in flight")

        let autoDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            autoCompletion(true)
            autoDone.signal()
        }
        XCTAssertEqual(autoDone.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(emitted.count, 2, "Automatic completion must not invalidate or replay off the main thread")

        // Drain main queue for completion hop and scheduled survivor settle; no second test-driven evaluation.
        drainMainQueue(description: "automatic completion runs on main thread")
        drainMainQueue(description: "suppressed survivor settles once after automatic completion")
        XCTAssertEqual(emitted.map(\.name), [
            "RealWindowHomeViewController",
            "RealWindowSecondSceneViewController",
            "RealWindowHomeViewController"
        ])
        let returnedHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(returnedHomeId)
        XCTAssertNotEqual(returnedHomeId, firstHomeId)
        XCTAssertNotEqual(returnedHomeId, secondId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), returnedHomeId)

        // 2. Explicit SwiftUI claim commit: A settles once after B closes and before B's claim commits.
        window2.isHidden = false
        let claimToken = tracker.claimSwiftUIScreenRaw(
            name: "BackgroundCommitClaim",
            claimId: nil,
            attributes: nil,
            controller: secondVC,
            scene: nil
        )
        window2.isHidden = true
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 3, "Return is suppressed while peer SwiftUI claim is uncommitted")

        let commitDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            tracker.commitSwiftUIScreenClaim(token: claimToken, controller: nil, scene: nil)
            commitDone.signal()
        }
        XCTAssertEqual(commitDone.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(emitted.count, 3, "Claim commit must not invalidate or replay off the main thread")

        drainMainQueue(description: "claim commit runs on main thread")
        drainMainQueue(description: "suppressed survivor settles once after claim commit")
        XCTAssertEqual(emitted.map(\.name), [
            "RealWindowHomeViewController",
            "RealWindowSecondSceneViewController",
            "RealWindowHomeViewController",
            "RealWindowHomeViewController"
        ])
        let postCommitHomeId = emitted.last?.screenViewId
        XCTAssertNotNil(postCommitHomeId)
        XCTAssertNotEqual(postCommitHomeId, returnedHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), postCommitHomeId)

        // 3. Explicit SwiftUI claim rollback: A settles once before rollback and stays deduplicated.
        window2.isHidden = false
        let rollbackToken = tracker.claimSwiftUIScreenRaw(
            name: "BackgroundRollbackClaim",
            claimId: nil,
            attributes: nil,
            controller: secondVC,
            scene: nil
        )
        window2.isHidden = true
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 4)

        let rollbackDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            tracker.rollbackSwiftUIScreenClaim(token: rollbackToken, controller: nil, scene: nil)
            rollbackDone.signal()
        }
        XCTAssertEqual(rollbackDone.wait(timeout: .now() + 5), .success)

        drainMainQueue(description: "claim rollback runs on main thread")
        drainMainQueue(description: "claim rollback leaves survivor deduplicated")
        XCTAssertEqual(emitted.count, 4, "Rolled-back peer claim must leave surviving scene deduplicated")
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), postCommitHomeId)
    }

    func testSmallChildPendingClaimPreservesSuppressedReturnUntilCommit() {
        let tracker = MPAutoScreenTracker()
        let home = RealWindowHomeViewController()
        let window1 = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window1) }
        guard let scene1 = window1.windowScene else {
            XCTFail("Expected hosted window1 to have a UIWindowScene")
            return
        }

        let smallChild = RealWindowSheetDetailViewController()
        home.addChild(smallChild)
        smallChild.view.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        home.view.addSubview(smallChild.view)
        smallChild.didMove(toParent: home)
        window1.layoutIfNeeded()

        let secondVC = RealWindowSecondSceneViewController()
        let window2 = UIWindow(frame: window1.bounds)
        window2.rootViewController = secondVC
        window2.isHidden = false
        window2.layoutIfNeeded()
        defer { teardownWindow(window2) }

        var emitted: [String] = []
        var pendingCompletion: ((Bool) -> Void)?
        var captureNext = false
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            if captureNext {
                captureNext = false
                pendingCompletion = completion
            } else {
                completion(true)
            }
        })
        tracker.setEnabled(true, installSwizzles: false)

        // 1. Hold B's callback, settle A, start a small child claim in A, complete B, then roll back the child.
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        captureNext = true
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "RealWindowSecondSceneViewController"])
        guard let firstCompletion = pendingCompletion else {
            XCTFail("Expected captured completion for second scene")
            return
        }
        pendingCompletion = nil

        window2.isHidden = true
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 2)

        let rolledBackChildToken = tracker.claimSwiftUIScreenRaw(
            name: "PendingSmallChildRollback",
            claimId: nil,
            attributes: nil,
            controller: smallChild,
            scene: scene1
        )
        firstCompletion(true)
        drainMainQueue(description: "peer completion waits while small child claim is pending")
        XCTAssertEqual(emitted.count, 2)
        tracker.rollbackSwiftUIScreenClaim(token: rolledBackChildToken, controller: smallChild, scene: scene1)

        drainMainQueue(description: "suppressed return replays after peer completes and small child rolls back")
        XCTAssertEqual(emitted, [
            "RealWindowHomeViewController",
            "RealWindowSecondSceneViewController",
            "RealWindowHomeViewController"
        ])

        // 2. When B completes before the small child commits (serial message queue order), B must not replay A.
        window2.isHidden = false
        captureNext = true
        tracker.evaluateVisibleScreenNow(root: secondVC, scene: nil)
        XCTAssertEqual(emitted.count, 4)
        guard let secondCompletion = pendingCompletion else {
            XCTFail("Expected captured completion for second scene")
            return
        }
        pendingCompletion = nil

        window2.isHidden = true
        tracker.evaluateVisibleScreenNow(root: home, scene: scene1)
        XCTAssertEqual(emitted.count, 4)

        let committedChildToken = tracker.claimSwiftUIScreenRaw(
            name: "PendingSmallChildCommit",
            claimId: nil,
            attributes: nil,
            controller: smallChild,
            scene: scene1
        )
        secondCompletion(true)
        drainMainQueue(description: "peer completion does not settle while small child claim is pending")
        XCTAssertEqual(emitted.count, 4)
        tracker.commitSwiftUIScreenClaim(token: committedChildToken, controller: smallChild, scene: scene1)

        drainMainQueue(description: "committed small child drops suppressed return after earlier peer completion")
        XCTAssertEqual(emitted.count, 4)
    }

    func testMultiSceneWrapperRouteInvalidatedByPeerNativeEmissionReEmitsWithoutCallerScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let hostA = FlutterViewController()
        let windowA = makeTestWindow(rootViewController: hostA)
        defer { teardownWindow(windowA) }
        guard let sceneA = windowA.windowScene else {
            XCTFail("Expected hosted windowA to have a UIWindowScene")
            return
        }

        let nativeB = RealWindowSecondSceneViewController()
        let windowB = UIWindow(frame: windowA.bounds)
        windowB.rootViewController = nativeB
        windowB.isHidden = false
        windowB.layoutIfNeeded()
        defer { teardownWindow(windowB) }
        XCTAssertNil(windowB.windowScene)

        var emitted: [(String, String?)] = []
        var pendingNativeCompletion: ((Bool) -> Void)?
        var holdNextNativeCompletion = false

        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append((name, attrs["screen_view_id"] as? String))
            if holdNextNativeCompletion {
                holdNextNativeCompletion = false
                pendingNativeCompletion = completion
            } else {
                completion(true)
            }
        })
        tracker.configureWrapperEmitCallback { name, attrs, _, _, completion in
            emitted.append((name, attrs["screen_view_id"] as? String))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: ["screen_view_id": "caller-sv-1"],
            controller: hostA,
            scene: sceneA
        )
        XCTAssertEqual(emitted.map(\.0), ["/home"])
        XCTAssertEqual(emitted.last?.1, "caller-sv-1")

        // Peer scene B logs a native screen, invalidating scene A's wrapper route.
        tracker.evaluateVisibleScreenNow(root: nativeB, scene: nil)
        XCTAssertEqual(emitted.map(\.0), ["/home", "RealWindowSecondSceneViewController"])

        // When scene B closes and scene A settles, scene A re-emits without the stale caller screen_view_id.
        windowB.isHidden = true
        tracker.evaluateVisibleScreenNow(root: hostA, scene: sceneA)
        XCTAssertEqual(emitted.map(\.0), [
            "/home",
            "RealWindowSecondSceneViewController",
            "/home"
        ])
        XCTAssertNil(emitted.last?.1)

        // If scene A evaluates while peer scene B's native emission is still in flight,
        // completion of scene B's emission defers and replays scene A automatically.
        windowB.isHidden = false
        holdNextNativeCompletion = true
        tracker.evaluateVisibleScreenNow(root: nativeB, scene: nil)
        XCTAssertEqual(emitted.count, 4)
        guard let heldCompletion = pendingNativeCompletion else {
            XCTFail("Expected held completion for peer native emission")
            return
        }
        pendingNativeCompletion = nil

        windowB.isHidden = true
        tracker.evaluateVisibleScreenNow(root: hostA, scene: sceneA)
        XCTAssertEqual(emitted.count, 4)

        heldCompletion(true)
        drainMainQueue(description: "peer native completion settles suppressed wrapper scene")
        XCTAssertEqual(emitted.map(\.0), [
            "/home",
            "RealWindowSecondSceneViewController",
            "/home",
            "RealWindowSecondSceneViewController",
            "/home"
        ])
    }

    func testMultiSceneWrapperEmissionInvalidatesPeerNativeSceneAndRollbackDoesNot() {
        let tracker = MPAutoScreenTracker()
        let nativeA = RealWindowHomeViewController()
        let windowA = makeTestWindow(rootViewController: nativeA)
        defer {
            MPAutoScreenTracker.connectedWindowScenesOverride = nil
            teardownWindow(windowA)
        }
        guard let sceneA = windowA.windowScene else {
            XCTFail("Expected hosted windowA to have a UIWindowScene")
            return
        }

        let hostB = FlutterViewController()
        let windowB = UIWindow(frame: windowA.bounds)
        windowB.rootViewController = hostB
        windowB.isHidden = false
        windowB.layoutIfNeeded()
        defer { teardownWindow(windowB) }
        XCTAssertNil(windowB.windowScene)

        var emitted: [String] = []
        var wrapperShouldSucceed = false

        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(wrapperShouldSucceed)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: nativeA, scene: sceneA)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController"])

        // A rolled-back wrapper emission on peer scene B must not invalidate scene A.
        wrapperShouldSucceed = false
        MPAutoScreenTracker.connectedWindowScenesOverride = { _ in [] }
        tracker.reportWrapperRoute(
            name: "/peer-fail",
            routeKey: "/peer-fail/1",
            attributes: nil,
            controller: hostB,
            scene: nil
        )
        MPAutoScreenTracker.connectedWindowScenesOverride = nil
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "/peer-fail"])

        tracker.evaluateVisibleScreenNow(root: nativeA, scene: sceneA)
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "/peer-fail"])

        // A successful wrapper emission on peer scene B invalidates scene A so it re-logs on return.
        wrapperShouldSucceed = true
        MPAutoScreenTracker.connectedWindowScenesOverride = { _ in [] }
        tracker.reportWrapperRoute(
            name: "/peer-ok",
            routeKey: "/peer-ok/1",
            attributes: nil,
            controller: hostB,
            scene: nil
        )
        MPAutoScreenTracker.connectedWindowScenesOverride = nil
        XCTAssertEqual(emitted, ["RealWindowHomeViewController", "/peer-fail", "/peer-ok"])

        windowB.isHidden = true
        tracker.evaluateVisibleScreenNow(root: nativeA, scene: sceneA)
        XCTAssertEqual(emitted, [
            "RealWindowHomeViewController",
            "/peer-fail",
            "/peer-ok",
            "RealWindowHomeViewController"
        ])
    }

    /// Runs early lookups against a real window and plays the calls of `.mpScreen` pages.
    private final class EarlyPlacementProbe {
        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        lazy var stateMachine = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)

        func lookUp(_ done: @escaping (String?) -> Void) {
            MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
                withStateMachine: stateMachine,
                capturedGeneration: stateMachine.screenViewIdGeneration(),
                completion: done
            )
        }

        /// Logs the page view of a SwiftUI page and returns its ID.
        func claim(_ claimId: String, controller: UIViewController) -> String? {
            let token = MPAutoScreenTracker.shared.claimSwiftUIScreenRaw(
                name: claimId,
                claimId: claimId,
                attributes: nil,
                controller: controller,
                scene: nil
            )
            let screenViewId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            MPAutoScreenTracker.shared.rollbackSwiftUIScreenClaim(token: token, controller: controller, scene: nil)
            MPAutoScreenTracker.swiftUIScreenWasClaimed(claimId, controller: controller, screenViewId: screenViewId)
            return screenViewId
        }
    }

    func testEarlyPlacementWaitsOnlyWhileSwiftUIScreenIsOpening() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let probe = EarlyPlacementProbe()
        let previousId = probe.idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(previousId)
        var results: [String?] = []

        // 1. No page is opening: the current ID is used without a wait.
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup without an opening page")
        XCTAssertEqual(results, [previousId])

        // 2. A page that is claimed ends the wait on the next main-queue turn, with its own ID.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("pushed", appeared: true)
        probe.lookUp { results.append($0) }
        waitForLifecyclePass(0.05)
        XCTAssertTrue(results.isEmpty)
        let pushedId = probe.claim("pushed", controller: home)
        XCTAssertNotNil(pushedId)
        XCTAssertNotEqual(pushedId, previousId)
        XCTAssertTrue(results.isEmpty)
        drainMainQueue(description: "lookup after the claim")
        XCTAssertEqual(results, [pushedId])

        // 3. A page that disappears before its claim ends the wait on the next main-queue turn. It has no ID.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("withdrawn", appeared: true)
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup waits for a page that disappears")
        XCTAssertTrue(results.isEmpty)
        MPAutoScreenTracker.swiftUIScreenStoppedOpening("withdrawn")
        drainMainQueue(description: "lookup after the page disappeared")
        XCTAssertEqual(results, [nil])

        // 4. A page that is never claimed ends the wait by itself.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("never claimed", appeared: true)
        let neverClaimed = expectation(description: "wait ends by itself")
        probe.lookUp {
            results.append($0)
            neverClaimed.fulfill()
        }
        drainMainQueue(description: "lookup waits for a page that is never claimed")
        XCTAssertTrue(results.isEmpty)
        wait(for: [neverClaimed], timeout: 1.0)
        XCTAssertEqual(results, [nil])

        // 5. Opt-out during the wait returns no ID.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("opt-out", appeared: true)
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup waits before the opt-out")
        XCTAssertTrue(results.isEmpty)
        probe.stateMachine.optOut = true
        MPAutoScreenTracker.swiftUIScreenStoppedOpening("opt-out")
        drainMainQueue(description: "lookup after the opt-out")
        XCTAssertEqual(results, [nil])

        // 6. A generation change during the wait returns no ID, also when the page is claimed.
        probe.stateMachine.optOut = false
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("cleared", appeared: true)
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup waits before the generation change")
        XCTAssertTrue(results.isEmpty)
        probe.idManager.clear()
        _ = probe.claim("cleared", controller: home)
        drainMainQueue(description: "lookup after the generation change")
        XCTAssertEqual(results, [nil])
    }

    func testEarlyPlacementUsesTheIdOfItsOwnSwiftUIScreen() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)
        let probe = EarlyPlacementProbe()
        XCTAssertNotNil(probe.idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))
        var results: [String?] = []

        // An offer can run before the `onAppear` of `.mpScreen` on the same page. The page is already built then.
        MPAutoScreenTracker.swiftUIScreenIsOpening("own", appeared: false)
        probe.lookUp { results.append($0) }
        MPAutoScreenTracker.swiftUIScreenIsOpening("own", appeared: true)
        drainMainQueue(description: "lookup waits for its page")
        XCTAssertTrue(results.isEmpty)

        // Another page is claimed first: the lookup keeps its own page.
        let otherId = probe.claim("other", controller: home)
        drainMainQueue(description: "other page is claimed")
        XCTAssertTrue(results.isEmpty)
        let ownId = probe.claim("own", controller: home)
        drainMainQueue(description: "own page is claimed")
        XCTAssertNotNil(ownId)
        XCTAssertNotEqual(ownId, otherId)
        XCTAssertEqual(results, [ownId])

        // The page is visible when it asks. A page that opens before the queued lookup runs does not count.
        results = []
        probe.lookUp { results.append($0) }
        MPAutoScreenTracker.swiftUIScreenIsOpening("next", appeared: true)
        drainMainQueue(description: "lookup of the visible page")
        XCTAssertEqual(results, [ownId])
        _ = probe.claim("next", controller: home)

        // SwiftUI built a page that it does not show: the visible page keeps its ID, without a wait.
        let visibleId = probe.claim("visible", controller: home)
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("not shown", appeared: false)
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup next to a page that is not shown")
        XCTAssertEqual(results, [visibleId])
        MPAutoScreenTracker.swiftUIScreenStoppedOpening("not shown")

        // The claim logs a page view without an ID: no ID, not the ID of the page below.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("overlay", appeared: true)
        probe.lookUp { results.append($0) }
        MPAutoScreenTracker.swiftUIScreenWasClaimed("overlay", controller: home, screenViewId: nil)
        drainMainQueue(description: "overlay is claimed")
        XCTAssertEqual(results, [nil])
    }

    func testEarlyPlacementReturnsNoIdWhenItsSwiftUIScreenIsUnknownOrGone() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)
        let probe = EarlyPlacementProbe()
        XCTAssertNotNil(probe.idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))
        var results: [String?] = []

        // Two pages are opening when the offer is requested: it can belong to either of them.
        MPAutoScreenTracker.swiftUIScreenIsOpening("first", appeared: true)
        MPAutoScreenTracker.swiftUIScreenIsOpening("second", appeared: true)
        probe.lookUp { results.append($0) }
        _ = probe.claim("second", controller: home)
        _ = probe.claim("first", controller: home)
        drainMainQueue(description: "two pages are opening")
        XCTAssertEqual(results, [nil])

        // Another page is logged before the queued lookup runs, then the page of the offer disappears.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("gone", appeared: true)
        probe.lookUp { results.append($0) }
        _ = probe.claim("replacement", controller: home)
        drainMainQueue(description: "lookup waits for the page that disappears")
        XCTAssertTrue(results.isEmpty)
        MPAutoScreenTracker.swiftUIScreenStoppedOpening("gone")
        drainMainQueue(description: "page disappeared after another page was logged")
        XCTAssertEqual(results, [nil])

        // A manual screen is logged on the same controller during the wait, then the page disappears.
        results = []
        MPAutoScreenTracker.swiftUIScreenIsOpening("gone again", appeared: true)
        probe.lookUp { results.append($0) }
        drainMainQueue(description: "lookup waits before the manual screen")
        XCTAssertNotNil(probe.idManager.mintOrAdoptScreenViewId(callerId: "manual", optOut: false))
        MPAutoScreenTracker.swiftUIScreenStoppedOpening("gone again")
        drainMainQueue(description: "page disappeared after a manual screen")
        XCTAssertEqual(results, [nil])
    }

    func testEarlyPlacementWaitsForSwiftUIScreenThatOpensBeforeItsControllerAppears() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        // The page that opens during the wait is on the controller of the offer, or on another one.
        for isOwnPage in [true, false] {
            let root = RealWindowHomeViewController()
            let nav = RealWindowNavController(rootViewController: root)
            let window = makeTestWindow(rootViewController: nav)
            defer { teardownWindow(window) }
            root.viewDidAppear(false)
            let probe = EarlyPlacementProbe()
            XCTAssertNotNil(probe.idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))

            let pushed = RealWindowSheetViewController()
            pushed.loadViewIfNeeded()
            pushed.viewDidDisappear(false)
            nav.pushViewController(pushed, animated: false)
            window.layoutIfNeeded()

            var results: [String?] = []
            probe.lookUp { results.append($0) }
            drainMainQueue(description: "lookup waits for viewDidAppear")
            XCTAssertTrue(results.isEmpty)
            let controllerId = probe.idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            XCTAssertNotNil(controllerId)
            MPAutoScreenTracker.swiftUIScreenIsOpening("late", appeared: true)
            pushed.viewDidAppear(false)
            drainMainQueue(description: "lookup waits for the claim")
            XCTAssertTrue(results.isEmpty)
            let claimedId = probe.claim("late", controller: isOwnPage ? pushed : UIViewController())
            drainMainQueue(description: "page is claimed")
            XCTAssertNotNil(claimedId)
            XCTAssertNotEqual(claimedId, controllerId)
            XCTAssertEqual(results, [isOwnPage ? claimedId : controllerId])
        }
    }

    func testEarlyPlacementViewDidLoadOnModalWaitsForAppearAndNeverUsesPreviousPageId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        let modal = RealWindowHeldAppearanceViewController()
        modal.modalPresentationStyle = .fullScreen
        var resolvedId: String?
        let exp = expectation(description: "modal early offer waits for modal viewDidAppear")
        var didComplete = false

        let presentExp = expectation(description: "modal presentation completes")
        home.present(modal, animated: false) {
            presentExp.fulfill()
        }
        modal.loadViewIfNeeded()
        wait(for: [presentExp], timeout: 2.0)
        XCTAssertNotNil(modal.view.window)

        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            didComplete = true
            exp.fulfill()
        }
        drainMainQueue(description: "next runloop pass before modal viewDidAppear")
        XCTAssertFalse(didComplete)

        modal.releaseAppear()
        wait(for: [exp], timeout: 2.0)
        XCTAssertNotNil(resolvedId)
        XCTAssertNotEqual(resolvedId, homeId)

        home.dismiss(animated: false)
    }

    func testEarlyPlacementViewDidLoadOnPushAndHalfSheetUsesNewPageId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let root = RealWindowHomeViewController()
        let nav = RealWindowNavController(rootViewController: root)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        root.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let rootId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(rootId)

        let pushed = RealWindowSheetViewController()
        pushed.loadViewIfNeeded()
        pushed.viewDidDisappear(false)
        nav.pushViewController(pushed, animated: false)
        window.layoutIfNeeded()

        var pushedId: String?
        let pushExp = expectation(description: "pushed VC early offer resolves to pushed VC id")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            pushedId = id
            pushExp.fulfill()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            pushed.viewDidAppear(false)
        }
        wait(for: [pushExp], timeout: 2.0)
        XCTAssertNotNil(pushedId)
        XCTAssertNotEqual(pushedId, rootId)

        let halfSheet = RealWindowSheetDetailViewController()
        #if !os(tvOS)
        halfSheet.modalPresentationStyle = .pageSheet
        #else
        halfSheet.modalPresentationStyle = .overCurrentContext
        #endif
        halfSheet.loadViewIfNeeded()
        halfSheet.viewDidDisappear(false)
        pushed.present(halfSheet, animated: false)
        window.layoutIfNeeded()

        var sheetId: String?
        let sheetExp = expectation(description: "half sheet early offer resolves to sheet id")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            sheetId = id
            sheetExp.fulfill()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            halfSheet.viewDidAppear(false)
        }
        wait(for: [sheetExp], timeout: 2.0)
        XCTAssertNotNil(sheetId)
        XCTAssertNotEqual(sheetId, pushedId)
        XCTAssertNotEqual(sheetId, rootId)

        pushed.dismiss(animated: false)
    }

    func testEarlyPlacementAnimatedPushWithDefaultTimeoutResolvesNewPageId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = -1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let root = RealWindowHomeViewController()
        let nav = RealWindowNavController(rootViewController: root)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        root.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let rootId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(rootId)

        let pushed = RealWindowEarlyOfferViewController()
        var pushedId: String?
        var didRequestOffer = false
        let pushExp = expectation(description: "animated push early offer resolves to pushed VC id with default timeout")
        pushed.onViewDidLoad = {
            didRequestOffer = true
            MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
                withStateMachine: sm,
                capturedGeneration: sm.screenViewIdGeneration()
            ) { id in
                pushedId = id
                pushExp.fulfill()
            }
        }
        nav.pushViewController(pushed, animated: true)

        wait(for: [pushExp], timeout: 5.0)
        XCTAssertTrue(didRequestOffer)
        XCTAssertNotNil(pushedId)
        XCTAssertNotEqual(pushedId, rootId)
        XCTAssertTrue(MPAutoScreenTracker.hasViewControllerAppeared(pushed))
    }

    func testEarlyPlacementAnimatedSheetWithDefaultTimeoutResolvesNewPageId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = -1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        let sheet = RealWindowEarlyOfferViewController()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        var sheetId: String?
        var didRequestOffer = false
        let sheetExp = expectation(description: "animated sheet early offer resolves to sheet id with default timeout")
        sheet.onViewDidLoad = {
            didRequestOffer = true
            MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
                withStateMachine: sm,
                capturedGeneration: sm.screenViewIdGeneration()
            ) { id in
                sheetId = id
                sheetExp.fulfill()
            }
        }
        let presentExp = expectation(description: "animated sheet presentation completes")
        home.present(sheet, animated: true) {
            presentExp.fulfill()
        }

        wait(for: [sheetExp, presentExp], timeout: 5.0)
        XCTAssertTrue(didRequestOffer)
        XCTAssertNotNil(sheetId)
        XCTAssertNotEqual(sheetId, homeId)
        XCTAssertTrue(MPAutoScreenTracker.hasViewControllerAppeared(sheet))

        let dismissExp = expectation(description: "animated sheet dismiss completes")
        home.dismiss(animated: false) {
            dismissExp.fulfill()
        }
        wait(for: [dismissExp], timeout: 2.0)
    }

    func testEarlyPlacementViewWillAppearOnTabSwitchResolvesNewTabId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let tab1 = RealWindowHomeViewController()
        let tab2 = RealWindowSheetViewController()
        let tabs = UITabBarController()
        tabs.viewControllers = [tab1, tab2]
        tabs.selectedIndex = 0
        let window = makeTestWindow(rootViewController: tabs)
        defer { teardownWindow(window) }
        tab1.viewDidAppear(false)
        tab2.viewDidDisappear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let tab1Id = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(tab1Id)

        var resolvedId: String?
        let exp = expectation(description: "tab switch resolves to new tab id")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        tabs.selectedIndex = 1
        window.layoutIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            tab2.viewDidAppear(false)
        }
        wait(for: [exp], timeout: 2.0)
        XCTAssertNotNil(resolvedId)
        XCTAssertNotEqual(resolvedId, tab1Id)
    }

    func testEarlyPlacementVisibleTabDoesNotWaitUntilTimeout() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.5
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let tab1 = RealWindowHomeViewController()
        let tab2 = RealWindowSheetViewController()
        let tabs = UITabBarController()
        tabs.viewControllers = [tab1, tab2]
        tabs.selectedIndex = 0
        let window = makeTestWindow(rootViewController: tabs)
        defer { teardownWindow(window) }
        tab1.viewDidAppear(false)
        tab2.loadViewIfNeeded()
        tab2.viewDidDisappear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let tab1Id = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(tab1Id)

        let start = Date()
        var resolvedId: String?
        let exp = expectation(description: "visible tab resolves immediately without waiting for timeout")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
        XCTAssertEqual(resolvedId, tab1Id)
    }

    func testEarlyPlacementSeedsAlreadyVisibleControllersWhenHooksInstalledLate() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.5
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let tab1 = RealWindowHomeViewController()
        let tab2 = RealWindowSheetViewController()
        let tabs = UITabBarController()
        tabs.viewControllers = [tab1, tab2]
        tabs.selectedIndex = 0
        let window = makeTestWindow(rootViewController: tabs)
        defer { teardownWindow(window) }
        tab2.loadViewIfNeeded()

        let disappeared = RealWindowSheetDetailViewController()
        disappeared.loadViewIfNeeded()
        tab1.addChild(disappeared)
        disappeared.view.frame = tab1.view.bounds
        tab1.view.addSubview(disappeared.view)
        disappeared.didMove(toParent: tab1)
        window.layoutIfNeeded()
        disappeared.viewDidDisappear(false)

        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(tab1))
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(tab2))
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(disappeared))

        MPAutoScreenTracker.seedAlreadyVisibleControllers()

        XCTAssertTrue(MPAutoScreenTracker.hasViewControllerAppeared(tab1))
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(tab2))
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(disappeared))

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let tab1Id = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(tab1Id)

        let start = Date()
        var resolvedId: String?
        let exp = expectation(description: "seeded visible controller resolves immediately without timing out")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
        XCTAssertEqual(resolvedId, tab1Id)
    }

    func testEarlyPlacementTimeoutReturnsNilNeverPreviousPageId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 0.08
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        let stuckModal = RealWindowHeldAppearanceViewController()
        stuckModal.modalPresentationStyle = .fullScreen
        home.present(stuckModal, animated: false)
        stuckModal.loadViewIfNeeded()
        window.layoutIfNeeded()

        var resolvedId: String? = "sentinel"
        var didComplete = false
        let exp = expectation(description: "timeout returns nil instead of previous page id")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            didComplete = true
            exp.fulfill()
        }
        drainMainQueue(description: "still pending before timeout deadline")
        XCTAssertFalse(didComplete)
        wait(for: [exp], timeout: 1.0)
        XCTAssertNil(resolvedId)

        home.dismiss(animated: false)
    }

    func testEarlyPlacementRejectsDifferentControllerAfterWait() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let root = RealWindowHomeViewController()
        let nav = RealWindowNavController(rootViewController: root)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        root.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        _ = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        let first = RealWindowSheetViewController()
        first.loadViewIfNeeded()
        nav.pushViewController(first, animated: false)
        window.layoutIfNeeded()
        first.viewDidDisappear(false)

        var resolvedId: String? = "sentinel"
        let exp = expectation(description: "different controller after wait yields nil")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        drainMainQueue(description: "start waiting for first controller")

        let second = RealWindowSheetDetailViewController()
        second.loadViewIfNeeded()
        nav.pushViewController(second, animated: false)
        window.layoutIfNeeded()
        second.viewDidAppear(false)
        first.viewDidAppear(false)

        wait(for: [exp], timeout: 2.0)
        XCTAssertNil(resolvedId)
    }

    func testEarlyPlacementSettledControllerSkippingSuperViewDidAppearResolvesId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.5
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        let modal = RealWindowSkipSuperAppearViewController()
        modal.modalPresentationStyle = .fullScreen
        let presentExp = expectation(description: "skip-super modal presentation completes")
        home.present(modal, animated: false) {
            presentExp.fulfill()
        }
        modal.loadViewIfNeeded()
        wait(for: [presentExp], timeout: 2.0)
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(modal))

        var resolvedId: String?
        let immediateExp = expectation(description: "unseen settled skip-super controller resolves immediately")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            immediateExp.fulfill()
        }
        wait(for: [immediateExp], timeout: 1.0)
        XCTAssertNotNil(resolvedId)
        XCTAssertNotEqual(resolvedId, homeId)

        modal.viewDidDisappear(false)
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 0.08
        var afterDisappearId: String?
        var timeoutCompleted = false
        let timeoutExp = expectation(description: "seen settled skip-super controller resolves at timeout")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            afterDisappearId = id
            timeoutCompleted = true
            timeoutExp.fulfill()
        }
        drainMainQueue(description: "waits after disappearance before timeout")
        XCTAssertFalse(timeoutCompleted)
        wait(for: [timeoutExp], timeout: 1.0)
        XCTAssertNotNil(afterDisappearId)
        XCTAssertNotEqual(afterDisappearId, homeId)

        home.dismiss(animated: false)
    }

    func testEarlyPlacementAlreadyAppearedControllerResolvesAfterExpiredDeadline() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        var resolvedId: String?
        let exp = expectation(description: "already-appeared controller resolves despite expired deadline")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration(),
            deadline: ProcessInfo.processInfo.systemUptime - 1.0
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
        XCTAssertEqual(resolvedId, homeId)
    }

    #if canImport(SwiftUI)
    func testEarlyPlacementSwiftUISheetWithAutoLogOnResolvesSheetId() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0
        defer { MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout }

        let home = UIHostingController(rootView: Text("Home"))
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.viewDidAppear(false)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveVisibleScreenSnapshot(autoTrackingEnabled: true)
            }
        )
        let sm = EarlyPlacementTestStateMachine(idManager: idManager, autoTrackingEnabled: true)
        let homeId = idManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: MPScreenViewIdManager.snapshot(for: home, scene: window.windowScene, autoTrackingEnabled: true)
        )
        XCTAssertNotNil(homeId)

        let sheet = UIHostingController(rootView: Text("Sheet"))
        sheet.loadViewIfNeeded()
        sheet.viewDidDisappear(false)
        home.present(sheet, animated: false)
        window.layoutIfNeeded()

        let sheetId = idManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: MPScreenViewIdManager.snapshot(for: sheet, scene: window.windowScene, autoTrackingEnabled: true)
        )
        XCTAssertNotNil(sheetId)
        XCTAssertNotEqual(sheetId, homeId)

        var resolvedId: String?
        let exp = expectation(description: "SwiftUI sheet early offer resolves to sheet id with AutoLogPageView on")
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: sm,
            capturedGeneration: sm.screenViewIdGeneration()
        ) { id in
            resolvedId = id
            exp.fulfill()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            sheet.viewDidAppear(false)
        }
        wait(for: [exp], timeout: 2.0)
        XCTAssertEqual(resolvedId, sheetId)

        home.dismiss(animated: false)
    }
    #endif

    func testFlagOffLogThenOfferInViewDidLoadOnModalShareOneId() {
        let shared = MParticle.sharedInstance()
        guard let stateMachine = shared.value(forKey: "stateMachine") as? MPStateMachinePRIVATE else {
            XCTFail("Expected MPStateMachinePRIVATE on MParticle.sharedInstance()")
            return
        }

        let previousAutoLogPageView = stateMachine.enableAutoLogPageView
        let previousOptOut = shared.optOut
        var previousManualLatchValues: [String: Any] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation()
            where key.contains("mp_auto_screen_manual_latch_version") {
            previousManualLatchValues[key] = value
        }
        let resetSelector = NSSelectorFromString("mp_resetManualScreenLoggingLatch")
        let mintSelector = NSSelectorFromString("mintOrAdoptScreenViewIdWithCallerId:")
        let resolveSelector = NSSelectorFromString("resolvePlacementScreenViewIdWithCallerId:")

        guard let mintMethod = class_getInstanceMethod(MPStateMachinePRIVATE.self, mintSelector),
              let resolveMethod = class_getInstanceMethod(MPStateMachinePRIVATE.self, resolveSelector) else {
            XCTFail("Expected screen_view_id selectors on MPStateMachinePRIVATE")
            return
        }

        let originalMintIMP = method_getImplementation(mintMethod)
        let originalResolveIMP = method_getImplementation(resolveMethod)
        typealias ScreenIdFn = @convention(c) (AnyObject, Selector, NSString?) -> NSString?
        let originalMint = unsafeBitCast(originalMintIMP, to: ScreenIdFn.self)
        let originalResolve = unsafeBitCast(originalResolveIMP, to: ScreenIdFn.self)

        var loggedId: String?
        var offerId: String?
        var offerResolvedSynchronously = false
        var captureActive = false

        let mintBlock: @convention(block) (AnyObject, NSString?) -> NSString? = { obj, callerId in
            let result = originalMint(obj, mintSelector, callerId)
            if captureActive, obj === stateMachine {
                loggedId = result as String?
            }
            return result
        }
        let resolveBlock: @convention(block) (AnyObject, NSString?) -> NSString? = { obj, callerId in
            let result = originalResolve(obj, resolveSelector, callerId)
            if captureActive, obj === stateMachine {
                offerId = result as String?
                offerResolvedSynchronously = true
            }
            return result
        }
        let mintIMP = imp_implementationWithBlock(mintBlock)
        let resolveIMP = imp_implementationWithBlock(resolveBlock)
        method_setImplementation(mintMethod, mintIMP)
        method_setImplementation(resolveMethod, resolveIMP)

        let home = RealWindowHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        shared.optOut = false
        stateMachine.enableAutoLogPageView = false
        stateMachine.clearScreenViewIds()

        defer {
            captureActive = false
            drainMainQueue(description: "drain any deferred placement before teardown")
            method_setImplementation(mintMethod, originalMintIMP)
            method_setImplementation(resolveMethod, originalResolveIMP)
            imp_removeBlock(mintIMP)
            imp_removeBlock(resolveIMP)
            teardownWindow(window)
            stateMachine.clearScreenViewIds()
            stateMachine.enableAutoLogPageView = previousAutoLogPageView
            shared.optOut = previousOptOut
            for key in UserDefaults.standard.dictionaryRepresentation().keys
                where key.contains("mp_auto_screen_manual_latch_version") {
                UserDefaults.standard.removeObject(forKey: key)
            }
            if stateMachine.responds(to: resetSelector) {
                stateMachine.perform(resetSelector)
            }
            for (key, value) in previousManualLatchValues {
                UserDefaults.standard.set(value, forKey: key)
            }
        }

        home.viewDidAppear(false)
        XCTAssertNotNil(stateMachine.mintOrAdoptScreenViewId(callerId: nil))

        let modal = RealWindowEarlyOfferViewController()
        modal.modalPresentationStyle = .fullScreen
        var didRunViewDidLoad = false
        var hadActiveWindow = false
        modal.onViewDidLoad = {
            didRunViewDidLoad = true
            hadActiveWindow = stateMachine.mp_hasActivePlacementWindow()
            captureActive = true
            shared.logScreen("Modal", eventInfo: nil)
            shared.rokt.selectPlacements("RoktLayout", attributes: [:])
            captureActive = false
        }

        let presentExp = expectation(description: "modal presentation completes")
        home.present(modal, animated: false) {
            presentExp.fulfill()
        }
        wait(for: [presentExp], timeout: 2.0)

        XCTAssertTrue(didRunViewDidLoad)
        XCTAssertTrue(hadActiveWindow)
        XCTAssertTrue(offerResolvedSynchronously)
        XCTAssertNotNil(loggedId)
        XCTAssertEqual(offerId, loggedId)

        let dismissExp = expectation(description: "modal dismiss completes")
        home.dismiss(animated: false) {
            dismissExp.fulfill()
        }
        wait(for: [dismissExp], timeout: 2.0)
    }
}

private final class SwizzleHookRecorder {
    private let trackedIDs: Set<ObjectIdentifier>
    private var appearCounts: [ObjectIdentifier: Int] = [:]
    private var disappearCounts: [ObjectIdentifier: Int] = [:]
    private var inAppear: Set<ObjectIdentifier> = []
    private var inDisappear: Set<ObjectIdentifier> = []
    private(set) var reentryDetected = false

    init(trackedIDs: Set<ObjectIdentifier>) {
        self.trackedIDs = trackedIDs
    }

    func reset() {
        appearCounts.removeAll()
        disappearCounts.removeAll()
        inAppear.removeAll()
        inDisappear.removeAll()
        reentryDetected = false
    }

    func enterAppear(_ vc: UIViewController) -> Bool {
        let id = ObjectIdentifier(vc)
        guard trackedIDs.contains(id) else { return true }
        if inAppear.contains(id) {
            reentryDetected = true
            return false
        }
        inAppear.insert(id)
        appearCounts[id, default: 0] += 1
        return true
    }

    func exitAppear(_ vc: UIViewController) {
        inAppear.remove(ObjectIdentifier(vc))
    }

    func enterDisappear(_ vc: UIViewController) -> Bool {
        let id = ObjectIdentifier(vc)
        guard trackedIDs.contains(id) else { return true }
        if inDisappear.contains(id) {
            reentryDetected = true
            return false
        }
        inDisappear.insert(id)
        disappearCounts[id, default: 0] += 1
        return true
    }

    func exitDisappear(_ vc: UIViewController) {
        inDisappear.remove(ObjectIdentifier(vc))
    }

    func appearCount(for vc: UIViewController) -> Int {
        appearCounts[ObjectIdentifier(vc), default: 0]
    }

    func disappearCount(for vc: UIViewController) -> Int {
        disappearCounts[ObjectIdentifier(vc), default: 0]
    }
}

private enum ThirdPartySwizzleState {
    static var preHooksInstalled = false
    static var preRecorders: (setImp: SwizzleHookRecorder, exchange: SwizzleHookRecorder)?
    static var postExchangeRecorder: SwizzleHookRecorder?

    static func installPreHooksIfNeeded() {
        guard !preHooksInstalled else { return }
        preHooksInstalled = true

        let appearSel = #selector(UIViewController.viewDidAppear(_:))
        let disappearSel = #selector(UIViewController.viewDidDisappear(_:))
        let preAppearSel = #selector(UIViewController.mpTest_preThirdPartyAppear(_:))
        let preDisappearSel = #selector(UIViewController.mpTest_preThirdPartyDisappear(_:))
        guard let appearMethod = class_getInstanceMethod(UIViewController.self, appearSel),
              let disappearMethod = class_getInstanceMethod(UIViewController.self, disappearSel),
              let preAppearMethod = class_getInstanceMethod(UIViewController.self, preAppearSel),
              let preDisappearMethod = class_getInstanceMethod(UIViewController.self, preDisappearSel) else {
            return
        }

        typealias ViewLifecycleIMP = @convention(c) (AnyObject, Selector, Bool) -> Void
        let origAppear = unsafeBitCast(method_getImplementation(appearMethod), to: ViewLifecycleIMP.self)
        let origDisappear = unsafeBitCast(method_getImplementation(disappearMethod), to: ViewLifecycleIMP.self)

        // Style A: method_setImplementation wrapping (Sentry/Datadog/New Relic style).
        let appearBlock: @convention(block) (AnyObject, Bool) -> Void = { receiver, animated in
            guard let recorder = preRecorders?.setImp, let vc = receiver as? UIViewController else {
                origAppear(receiver, appearSel, animated)
                return
            }
            if !recorder.enterAppear(vc) { return }
            defer { recorder.exitAppear(vc) }
            origAppear(receiver, appearSel, animated)
        }
        let disappearBlock: @convention(block) (AnyObject, Bool) -> Void = { receiver, animated in
            guard let recorder = preRecorders?.setImp, let vc = receiver as? UIViewController else {
                origDisappear(receiver, disappearSel, animated)
                return
            }
            if !recorder.enterDisappear(vc) { return }
            defer { recorder.exitDisappear(vc) }
            origDisappear(receiver, disappearSel, animated)
        }
        method_setImplementation(appearMethod, imp_implementationWithBlock(appearBlock))
        method_setImplementation(disappearMethod, imp_implementationWithBlock(disappearBlock))

        // Style B: method_exchangeImplementations wrapping (Firebase/Amplitude style).
        method_exchangeImplementations(appearMethod, preAppearMethod)
        method_exchangeImplementations(disappearMethod, preDisappearMethod)
    }
}

private extension UIViewController {
    @objc dynamic func mpTest_preThirdPartyAppear(_ animated: Bool) {
        guard let recorder = ThirdPartySwizzleState.preRecorders?.exchange else {
            mpTest_preThirdPartyAppear(animated)
            return
        }
        if !recorder.enterAppear(self) { return }
        defer { recorder.exitAppear(self) }
        mpTest_preThirdPartyAppear(animated)
    }

    @objc dynamic func mpTest_preThirdPartyDisappear(_ animated: Bool) {
        guard let recorder = ThirdPartySwizzleState.preRecorders?.exchange else {
            mpTest_preThirdPartyDisappear(animated)
            return
        }
        if !recorder.enterDisappear(self) { return }
        defer { recorder.exitDisappear(self) }
        mpTest_preThirdPartyDisappear(animated)
    }

    @objc dynamic func mpTest_postThirdPartyAppear(_ animated: Bool) {
        guard let recorder = ThirdPartySwizzleState.postExchangeRecorder else {
            mpTest_postThirdPartyAppear(animated)
            return
        }
        if !recorder.enterAppear(self) { return }
        defer { recorder.exitAppear(self) }
        mpTest_postThirdPartyAppear(animated)
    }

    @objc dynamic func mpTest_postThirdPartyDisappear(_ animated: Bool) {
        guard let recorder = ThirdPartySwizzleState.postExchangeRecorder else {
            mpTest_postThirdPartyDisappear(animated)
            return
        }
        if !recorder.enterDisappear(self) { return }
        defer { recorder.exitDisappear(self) }
        mpTest_postThirdPartyDisappear(animated)
    }
}

private final class RealWindowHeldAppearanceViewController: UIViewController {
    private var allowAppear = false

    override func viewDidLoad() {
        super.viewDidLoad()
        if !allowAppear {
            view.isHidden = true
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        guard allowAppear else { return }
        super.viewDidAppear(animated)
    }

    func releaseAppear() {
        allowAppear = true
        view.isHidden = false
        viewDidAppear(false)
    }
}

private final class RealWindowEarlyOfferViewController: UIViewController {
    var onViewDidLoad: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        onViewDidLoad?()
    }
}

private final class RealWindowSkipSuperAppearViewController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {}
}

private final class EarlyPlacementTestStateMachine: NSObject {
    private let idManager: MPScreenViewIdManager
    private let autoTrackingEnabled: Bool
    @objc var enableAutoLogPageView: Bool
    @objc var optOut: Bool = false

    init(idManager: MPScreenViewIdManager, autoTrackingEnabled: Bool) {
        self.idManager = idManager
        self.autoTrackingEnabled = autoTrackingEnabled
        enableAutoLogPageView = autoTrackingEnabled
    }

    @objc(screenViewIdGeneration)
    func screenViewIdGeneration() -> UInt64 {
        idManager.currentGeneration()
    }

    @objc(mp_topVisibleControllerForEarlyPlacement:isOverlay:)
    func mp_topVisibleControllerForEarlyPlacement(
        _ isAmbiguous: UnsafeMutablePointer<ObjCBool>?,
        isOverlay: UnsafeMutablePointer<ObjCBool>?
    ) -> UIViewController? {
        let candidate = MPScreenViewIdManager.resolveTopVisibleControllerCandidate(autoTrackingEnabled: autoTrackingEnabled)
        isAmbiguous?.pointee = ObjCBool(candidate.isAmbiguous)
        isOverlay?.pointee = ObjCBool(candidate.isOverlay)
        return candidate.controller
    }

    @objc(resolvePlacementScreenViewIdWithCallerId:)
    func resolvePlacementScreenViewId(callerId: String?) -> String? {
        idManager.resolvePlacementScreenViewId(callerId: callerId, optOut: optOut)
    }
}
