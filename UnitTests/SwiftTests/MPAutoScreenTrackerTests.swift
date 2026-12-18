#if canImport(AVKit)
import AVKit
#endif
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
        emit: ((String, [String: Any], @escaping (Bool) -> Void) -> Void)? = nil
    ) {
        let wrappedEmit: ((String, [String: Any], UIViewController, UIWindowScene?, @escaping (Bool) -> Void) -> Void)? =
            emit.map { block in
                { name, attrs, _, _, completion in
                    block(name, attrs, completion)
                }
            }
        configureCallbacksRaw(isOptedOut: isOptedOut, isManualLatched: isManualLatched, emit: wrappedEmit)
    }

    func configureCallbacks(
        isOptedOut: (() -> Bool)? = nil,
        isManualLatched: (() -> Bool)? = nil,
        emitResolved: @escaping (String, [String: Any], UIViewController, UIWindowScene?, @escaping (Bool) -> Void) -> Void
    ) {
        configureCallbacksRaw(isOptedOut: isOptedOut, isManualLatched: isManualLatched, emit: emitResolved)
    }

    func setEnabled(_ newEnabled: Bool) {
        setEnabled(newEnabled, installSwizzles: true)
    }

    func claimSwiftUIScreen(name: String) {
        claimSwiftUIScreen(name: name, controller: nil, scene: nil)
    }
}

private final class SamplePartnerHomeViewController: UIViewController {}

private final class SamplePartnerDetailViewController: UIViewController {}

private final class SampleNoTrackViewController: UIViewController {
    @objc var mpNoTrack: Bool { true }
}

private final class SampleIsMpNoTrackViewController: UIViewController {
    @objc(isMpNoTrack)
    func isMpNoTrack() -> Bool {
        true
    }
}

private final class RoktUXSwiftUIViewController: UIViewController {}

private final class RNSScreen: UIViewController {}

private final class FlutterViewController: UIViewController {}

private final class _SamplePrivateChildViewController: UIViewController {}

// swiftlint:disable:next type_name
private enum Rokt_Widget {
    final class ResizableHostingController<Content>: UIViewController {}
}

private enum RoktUXHelper {
    final class ModalContainerVC: UIViewController {}
}

private enum StripePaymentSheet {
    final class BottomSheetViewController: UIViewController {}
    final class LoadingViewController: UIViewController {}
}

private final class SamplePresentingViewController: UIViewController {
    var stubbedPresentedController: UIViewController?
    override var presentedViewController: UIViewController? {
        stubbedPresentedController
    }
}

private final class SampleDisableEvalViewController: UIViewController {
    var onNoTrackCheck: (() -> Void)?
    @objc var mpNoTrack: Bool {
        onNoTrackCheck?()
        return false
    }
}

private final class SampleDismissableAlert: UIAlertController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }
}

private final class PKPaymentAuthorizationViewController: UIViewController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }
}

private final class SampleDismissableSheetController: UIViewController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }
}

private final class SampleDismissableNavController: UINavigationController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }
}

private enum SampleNestedScene {
    final class DetailScreenVC: UIViewController {}
}

private final class SampleGenericVC<T>: UIViewController {}

#if canImport(SwiftUI)
@available(iOS 13.0, tvOS 13.0, *)
private struct SampleSwiftUIRootView: View {
    var body: some View {
        Text("Checkout")
    }
}
#endif

final class MPAutoScreenTrackerTests: XCTestCase {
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
        return MPAutoScreenTracker.eligibleWindowScene(in: app)
    }

    private func makeTestWindow(
        frame: CGRect? = nil,
        rootViewController: UIViewController? = nil,
        makeKey: Bool = true
    ) -> UIWindow {
        let scene = activeWindowScene()
        let resolvedFrame = frame ?? scene?.coordinateSpace.bounds ?? UIScreen.main.bounds
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
            window.frame = resolvedFrame
        } else {
            window = UIWindow(frame: resolvedFrame)
        }
        window.rootViewController = rootViewController
        if makeKey {
            window.makeKeyAndVisible()
        } else {
            window.isHidden = false
        }
        window.layoutIfNeeded()
        return window
    }

    private func teardownWindow(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }

    private func drainMainQueue(description: String = "settle") {
        let exp = expectation(description: description)
        DispatchQueue.main.async {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
    }

    func testScreenNamingStripsModuleAndSkipsBareUIKitControllers() {
        let home = SamplePartnerHomeViewController()
        home.title = "Sensitive Customer Name"
        XCTAssertEqual(MPAutoScreenTracker.screenName(for: home), "SamplePartnerHomeViewController")

        XCTAssertNil(MPAutoScreenTracker.screenName(for: UIViewController()))
        XCTAssertNil(MPAutoScreenTracker.screenName(for: UITableViewController()))
        XCTAssertNil(MPAutoScreenTracker.screenName(for: UICollectionViewController()))
        XCTAssertNil(MPAutoScreenTracker.screenName(for: UINavigationController()))
    }

    func testHostingControllerRootViewNameExtraction() {
        XCTAssertEqual(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<ModifiedContent<MyApp.CheckoutView, _EnvironmentKeyWritingModifier<Int>>>"
            ),
            "CheckoutView"
        )
        XCTAssertEqual(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<Optional<ModifiedContent<ProductDetailView, PaddingModifier>>>"
            ),
            "ProductDetailView"
        )
        XCTAssertNil(MPAutoScreenTracker.extractHostingRootViewName(from: "UIHostingController<AnyView>"))
        XCTAssertNil(MPAutoScreenTracker.extractHostingRootViewName(from: "UIHostingController<EmptyView>"))
        XCTAssertNil(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<TupleView<(Text, Text)>>"
            )
        )
        XCTAssertNil(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<_ConditionalContent<A, B>>"
            )
        )
        XCTAssertNil(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<NavigationStack<NavigationPath, HomeView>>"
            )
        )
        XCTAssertNil(
            MPAutoScreenTracker.extractHostingRootViewName(
                from: "UIHostingController<TabView<Int, HomeView>>"
            )
        )
    }

    func testSkipListCoversNoTrackOverlaysSystemAndWrappers() {
        let tracker = MPAutoScreenTracker()
        XCTAssertTrue(tracker.shouldSkipController(SampleNoTrackViewController()))
        XCTAssertTrue(tracker.shouldSkipController(RoktUXSwiftUIViewController()))
        XCTAssertTrue(tracker.shouldSkipController(RNSScreen()))
        XCTAssertTrue(tracker.shouldSkipController(FlutterViewController()))
        XCTAssertTrue(tracker.shouldSkipController(UIAlertController(title: nil, message: nil, preferredStyle: .alert)))
        XCTAssertTrue(tracker.shouldSkipController(UINavigationController()))
        XCTAssertFalse(tracker.shouldSkipController(SamplePartnerHomeViewController()))
    }

    func testStripeAndRoktModuleControllersAreExcluded() {
        let tracker = MPAutoScreenTracker()
        let roktEmbedded = Rokt_Widget.ResizableHostingController<Int>()
        let roktHelper = RoktUXHelper.ModalContainerVC()
        let stripeSheet = StripePaymentSheet.BottomSheetViewController()
        let stripeLoading = StripePaymentSheet.LoadingViewController()

        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(roktEmbedded))
        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(roktHelper))
        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(stripeSheet))
        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(stripeLoading))
        XCTAssertTrue(tracker.shouldSkipController(roktEmbedded))
        XCTAssertTrue(tracker.shouldSkipController(roktHelper))
        XCTAssertTrue(tracker.shouldSkipController(stripeSheet))
        XCTAssertTrue(tracker.shouldSkipController(stripeLoading))
    }

    func testLargeRoktEmbeddedPlacementChildDoesNotOverrideHostScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        home.view.frame = window.bounds
        let embedded = Rokt_Widget.ResizableHostingController<Int>()
        home.addChild(embedded)
        embedded.view.frame = CGRect(
            x: 0,
            y: 0,
            width: window.bounds.width * 0.9,
            height: window.bounds.height * 0.9
        )
        home.view.addSubview(embedded.view)
        embedded.didMove(toParent: home)

        let homeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { homeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: homeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        // Simulating a return-from-background settle pass keeps the host screen and its ID.
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "rokt embedded settle after scene activation")
        } else {
            tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        }
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: homeSnapshot), firstId)
    }

    func testDisabledTrackerDoesNotEmitAndDoesNotInstallSwizzles() {
        let appearBefore = class_getMethodImplementation(
            UIViewController.self,
            #selector(UIViewController.viewDidAppear(_:))
        )
        let disappearBefore = class_getMethodImplementation(
            UIViewController.self,
            #selector(UIViewController.viewDidDisappear(_:))
        )

        let tracker = MPAutoScreenTracker()
        var emitted: [(String, [String: Any])] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, attrs))
            completion(true)
        })

        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        tracker.setEnabled(false)
        XCTAssertFalse(tracker.isEnabled)
        XCTAssertFalse(tracker.areHooksInstalled)
        XCTAssertEqual(
            class_getMethodImplementation(UIViewController.self, #selector(UIViewController.viewDidAppear(_:))),
            appearBefore
        )
        XCTAssertEqual(
            class_getMethodImplementation(UIViewController.self, #selector(UIViewController.viewDidDisappear(_:))),
            disappearBefore
        )
        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
    }

    func testEnabledTrackerEmitsDeduplicatesAndHonorsOptOutAndManualLatch() {
        let tracker = MPAutoScreenTracker()
        var emitted: [(String, [String: Any])] = []
        var optedOut = false
        var manualLatched = false
        tracker.configureCallbacks(
            isOptedOut: { optedOut },
            isManualLatched: { manualLatched },
            emit: { name, attrs, completion in
                emitted.append((name, attrs))
                completion(true)
            }
        )
        tracker.setEnabled(true, installSwizzles: false)

        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()
        _ = home.view

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(emitted.first?.0, "SamplePartnerHomeViewController")
        XCTAssertEqual(emitted.first?.1[MPAutoScreenTracker.autoPageViewAttributeKey] as? String, "true")

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)

        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        _ = detail.view
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 2)
        XCTAssertEqual(emitted.last?.0, "SamplePartnerDetailViewController")

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 3)
        XCTAssertEqual(emitted.last?.0, "SamplePartnerHomeViewController")

        optedOut = true
        let detail2 = SamplePartnerDetailViewController()
        nav.pushViewController(detail2, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        _ = detail2.view
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 3)

        optedOut = false
        manualLatched = true
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 3)
    }

    func testSwiftUIClaimSuppressesDuplicateAutomaticEmission() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        tracker.claimSwiftUIScreen(name: "CheckoutFlow", controller: home, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertTrue(emitted.isEmpty)
    }

    func testSwiftUIClaimExpiresWhenNavigatingToAnotherScreenAndReturning() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()

        tracker.claimSwiftUIScreen(name: "HomeClaim", controller: home, scene: window.windowScene)
        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController", "SamplePartnerHomeViewController"])
    }

    func testNonFullScreenSkippedPresentedControllerFallsBackToPresentingScreen() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let presenting = SamplePresentingViewController()
        let alert = UIAlertController(title: nil, message: nil, preferredStyle: .alert)
        presenting.stubbedPresentedController = alert
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])
    }

    func testActivationOverPresentedAlertBindsUnderlyingScreenIdAndCorrelatesAfterDismissal() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        let alert = UIAlertController(title: "Notice", message: "Check", preferredStyle: .alert)
        home.stubbedPresentedController = alert
        XCTAssertTrue(home.presentedViewController === alert)

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(home, scene: window.windowScene, autoTrackingEnabled: true)
            }
        )
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenSnapshot(controller: controller, scene: scene, isOverlay: false)
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let emittedId = emitted.first?.1
        XCTAssertNotNil(emittedId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)

        home.stubbedPresentedController = nil
        XCTAssertNil(home.presentedViewController)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)
    }

    func testActivationOverPresentedSkippedPageSheetBindsUnderlyingScreenIdAndCorrelatesAfterDismissal() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        let sheet = FlutterViewController()
#if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
#else
        sheet.modalPresentationStyle = .overCurrentContext
#endif
        sheet.view.frame = CGRect(x: 0, y: 80, width: window.bounds.width, height: window.bounds.height - 80)
        window.addSubview(sheet.view)
        home.stubbedPresentedController = sheet
        XCTAssertTrue(
            MPScreenViewIdManager.resolveFromRoot(
                home,
                scene: window.windowScene,
                autoTrackingEnabled: true
            ).controller === sheet
        )

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(home, scene: window.windowScene, autoTrackingEnabled: true)
            }
        )
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenSnapshot(controller: controller, scene: scene, isOverlay: false)
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let emittedId = emitted.first?.1
        XCTAssertNotNil(emittedId)

        home.stubbedPresentedController = nil
        sheet.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)
        XCTAssertEqual(idManager.currentScreenViewId(), emittedId)
    }

    func testSplitViewControllerFallsBackToPrimaryWhenSecondaryIsDetached() {
        let tracker = MPAutoScreenTracker()
        let split = UISplitViewController()
        let primary = SamplePartnerHomeViewController()
        let secondary = SamplePartnerDetailViewController()
        split.viewControllers = [primary, secondary]
        let window = makeTestWindow(rootViewController: split)
        defer { teardownWindow(window) }
        split.view.layoutIfNeeded()
        if primary.parent == nil {
            split.addChild(primary)
        }
        primary.view.frame = split.view.bounds
        if primary.view.window == nil {
            split.view.addSubview(primary.view)
        }
        secondary.viewIfLoaded?.removeFromSuperview()

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(split, scene: window.windowScene, autoTrackingEnabled: true)
            }
        )
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenSnapshot(controller: controller, scene: scene, isOverlay: false)
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        if split.isCollapsed {
            XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
            let emittedId = emitted.first?.1
            XCTAssertNotNil(emittedId)
            XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)
            XCTAssertEqual(idManager.currentScreenViewId(), emittedId)
        } else {
            XCTAssertTrue(emitted.isEmpty)
        }
    }

    func testUncollapsedMultiColumnSplitViewMatchesStage1Ambiguity() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let split = UISplitViewController()
        let sidebar = SamplePartnerHomeViewController()
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: split)
        defer { teardownWindow(window) }
        split.view.layoutIfNeeded()
        if sidebar.parent == nil {
            split.addChild(sidebar)
        }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: window.bounds.width * 0.35, height: window.bounds.height)
        if sidebar.view.window == nil {
            split.view.addSubview(sidebar.view)
        }
        if detail.parent == nil {
            split.addChild(detail)
        }
        detail.view.frame = CGRect(
            x: window.bounds.width * 0.35,
            y: 0,
            width: window.bounds.width * 0.65,
            height: window.bounds.height
        )
        if detail.view.window == nil {
            split.view.addSubview(detail.view)
        }

        let stage1Snapshot = MPScreenViewIdManager.resolveFromRoot(split, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        if !split.isCollapsed {
            XCTAssertTrue(stage1Snapshot.isAmbiguous)
            XCTAssertTrue(emitted.isEmpty)
        } else {
            XCTAssertEqual(emitted.count, 1)
        }
    }

    func testDisableDuringEvaluationPreventsEmission() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let racing = SampleDisableEvalViewController()
        racing.onNoTrackCheck = {
            tracker.setEnabled(false, installSwizzles: false)
        }
        let window = makeTestWindow(rootViewController: racing)
        defer { teardownWindow(window) }

        tracker.evaluateVisibleScreenNow(root: racing, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
        XCTAssertFalse(tracker.isEnabled)
    }

    func testFailedEmissionDoesNotPermanentlyDeduplicateScreen() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        var shouldSucceed = false
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(shouldSucceed)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        shouldSucceed = true
        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"])

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 2)
    }

    func testAlertPresentedAndDismissedKeepsScreenAndId() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        let homeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { homeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: homeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)
        let originalId = emitted.first?.1
        XCTAssertNotNil(originalId)

        let alert = SampleDismissableAlert(title: "Notice", message: "Check", preferredStyle: .alert)
        window.addSubview(alert.view)
        presenting.stubbedPresentedController = alert
        tracker.handleViewDidAppear(alert)
        XCTAssertEqual(emitted.count, 1)

        presenting.stubbedPresentedController = nil
        alert.stubbedPresenting = presenting
        alert.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(alert)
        alert.view.removeFromSuperview()

        drainMainQueue(description: "alert dismiss settle")
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: homeSnapshot), originalId)
    }

    func testApplePaySheetPresentedAndDismissedKeepsScreenAndId() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        let homeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { homeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: homeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)
        let originalId = emitted.first?.1
        XCTAssertNotNil(originalId)

        let paymentSheet = PKPaymentAuthorizationViewController()
        window.addSubview(paymentSheet.view)
        presenting.stubbedPresentedController = paymentSheet
        tracker.handleViewDidAppear(paymentSheet)
        XCTAssertEqual(emitted.count, 1)

        presenting.stubbedPresentedController = nil
        paymentSheet.stubbedPresenting = presenting
        paymentSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(paymentSheet)
        paymentSheet.view.removeFromSuperview()

        drainMainQueue(description: "payment sheet dismiss settle")
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: homeSnapshot), originalId)
    }

    func testTrackedSheetDismissalLogsReturnToUnderlyingScreen() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let firstHomeId = emitted.first?.1
        XCTAssertNotNil(firstHomeId)

        let sheet = SampleDismissableSheetController()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #endif
        window.addSubview(sheet.view)
        presenting.stubbedPresentedController = sheet
        activeSnapshot = MPScreenSnapshot(controller: sheet, scene: window.windowScene, isOverlay: false)
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController", "SampleDismissableSheetController"])

        presenting.stubbedPresentedController = nil
        sheet.stubbedPresenting = presenting
        sheet.stubbedIsBeingDismissed = true
        activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidDisappear(sheet)
        sheet.view.removeFromSuperview()

        drainMainQueue(description: "sheet dismiss re-evaluates presenting screen")
        XCTAssertEqual(
            emitted.map(\.0),
            [
                "SamplePresentingViewController",
                "SampleDismissableSheetController",
                "SamplePresentingViewController"
            ]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstHomeId)
    }

    func testSubSixtyPercentSheetBackNavAndDismissalLogsReturn() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(presenting)
        drainMainQueue(description: "underlying screen appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let firstHomeId = emitted.first?.1

        let trackedT = SamplePartnerDetailViewController()
        let sheetNav = SampleDismissableNavController(rootViewController: trackedT)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .formSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        #endif
        sheetNav.stubbedPresenting = presenting
        sheetNav.view.frame = CGRect(
            x: window.bounds.width * 0.25,
            y: window.bounds.height * 0.5,
            width: window.bounds.width * 0.5,
            height: window.bounds.height * 0.45
        )
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetNav

        activeSnapshot = MPScreenSnapshot(controller: trackedT, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(trackedT)
        drainMainQueue(description: "sub-60% sheet tracked T appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController", "SamplePartnerDetailViewController"])
        let firstTId = emitted.last?.1

        // Push mpNoTrack inside the sub-60% sheet: must clear T's active record.
        let noTrack = SampleNoTrackViewController()
        sheetNav.pushViewController(noTrack, animated: false)
        sheetNav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(noTrack)
        XCTAssertEqual(emitted.count, 2)

        // Pop back to T: must log T again with a new screen_view_id.
        sheetNav.popViewController(animated: false)
        sheetNav.view.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: trackedT, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(trackedT)
        drainMainQueue(description: "sub-60% sheet pop back to T")
        XCTAssertEqual(
            emitted.map(\.0),
            [
                "SamplePresentingViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerDetailViewController"
            ]
        )
        XCTAssertNotEqual(emitted.last?.1, firstTId)

        // Dismiss the sub-60% sheet via the nav container (not the active leaf): must log A again.
        presenting.stubbedPresentedController = nil
        sheetNav.stubbedIsBeingDismissed = true
        activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidDisappear(sheetNav)
        sheetNav.view.removeFromSuperview()
        drainMainQueue(description: "sub-60% sheet dismiss logs A")
        XCTAssertEqual(
            emitted.map(\.0),
            [
                "SamplePresentingViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerDetailViewController",
                "SamplePresentingViewController"
            ]
        )
        XCTAssertNotEqual(emitted.last?.1, firstHomeId)
    }

    func testNavigationPopFromBToALogsAWithNewScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()

        var activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstHomeId = emitted.first?.1
        XCTAssertNotNil(firstHomeId)

        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: detail, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(detail)
        drainMainQueue(description: "detail appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController", "SamplePartnerDetailViewController"])

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home pop appear")

        XCTAssertEqual(
            emitted.map(\.0),
            [
                "SamplePartnerHomeViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerHomeViewController"
            ]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstHomeId)
    }

    func testNestedAndGenericSwiftControllersAreTrackedWithDemangledNames() {
        let tracker = MPAutoScreenTracker()
        let nestedVC = SampleNestedScene.DetailScreenVC()
        let genericVC = SampleGenericVC<String>()

        XCTAssertFalse(tracker.shouldSkipController(nestedVC))
        XCTAssertEqual(MPAutoScreenTracker.screenName(for: nestedVC), "DetailScreenVC")

        XCTAssertFalse(tracker.shouldSkipController(genericVC))
        XCTAssertEqual(MPAutoScreenTracker.screenName(for: genericVC), "SampleGenericVC")
    }

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testRealUIHostingControllerIsRecognizedAndNamed() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: SampleSwiftUIRootView())
        XCTAssertFalse(tracker.shouldSkipController(hosting))
        XCTAssertEqual(MPAutoScreenTracker.screenName(for: hosting), "SampleSwiftUIRootView")

        let erased = UIHostingController(rootView: AnyView(EmptyView()))
        XCTAssertTrue(tracker.shouldSkipController(erased))
        XCTAssertNil(MPAutoScreenTracker.screenName(for: erased))
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testPopFromSkippedUnnamedSwiftUIScreenLogsReturnToPreviousScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()

        var activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear before erased SwiftUI push")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstHomeId = emitted.first?.1
        XCTAssertNotNil(firstHomeId)

        let erased = UIHostingController(rootView: AnyView(EmptyView()))
        nav.pushViewController(erased, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: erased, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(erased)
        XCTAssertEqual(emitted.count, 1)

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear after erased SwiftUI pop")

        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstHomeId)
    }
    #endif

    func testPopFromSkippedWrapperScreenLogsReturnToPreviousScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()

        var activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear before wrapper push")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstHomeId = emitted.first?.1
        XCTAssertNotNil(firstHomeId)

        let flutter = FlutterViewController()
        nav.pushViewController(flutter, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: flutter, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(flutter)
        XCTAssertEqual(emitted.count, 1)

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        activeSnapshot = MPScreenSnapshot(controller: home, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear after wrapper pop")

        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstHomeId)
    }

    func testPageSheetNavWithSkippedRootKeepsUnderlyingScreenAndId() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(presenting)
        drainMainQueue(description: "presenting appear before sheet nav")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        let skippedRoot = FlutterViewController()
        let sheetNav = SampleDismissableNavController(rootViewController: skippedRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        #endif
        sheetNav.stubbedPresenting = presenting
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetNav

        tracker.handleViewDidAppear(skippedRoot)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])

        presenting.stubbedPresentedController = nil
        sheetNav.stubbedIsBeingDismissed = true
        activeSnapshot = MPScreenSnapshot(controller: presenting, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidDisappear(skippedRoot)
        sheetNav.view.removeFromSuperview()

        drainMainQueue(description: "sheet nav dismiss does not duplicate presenting")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: activeSnapshot), firstId)
    }

    func testSecondaryOverlayWindowWithSkippedRootKeepsUnderlyingScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let mainWindow = makeTestWindow(rootViewController: home)
        defer { teardownWindow(mainWindow) }

        var activeSnapshot = MPScreenSnapshot(controller: home, scene: mainWindow.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear before secondary banner window")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        let bannerRoot = FlutterViewController()
        let bannerWindow = makeTestWindow(
            frame: CGRect(x: 0, y: 0, width: mainWindow.bounds.width, height: 80),
            rootViewController: bannerRoot,
            makeKey: false
        )
        defer { teardownWindow(bannerWindow) }

        tracker.handleViewDidAppear(bannerRoot)
        bannerWindow.isHidden = true

        activeSnapshot = MPScreenSnapshot(controller: home, scene: mainWindow.windowScene, isOverlay: false)
        tracker.evaluateVisibleScreenNow(root: home, scene: mainWindow.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: activeSnapshot), firstId)
    }

    func testKeyBannerWindowWithSkippedRootKeepsUnderlyingScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let mainWindow = makeTestWindow(rootViewController: home)
        defer { teardownWindow(mainWindow) }

        var activeSnapshot = MPScreenSnapshot(controller: home, scene: mainWindow.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear before key banner window")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        let bannerRoot = FlutterViewController()
        let bannerWindow = makeTestWindow(
            frame: CGRect(x: 0, y: 0, width: mainWindow.bounds.width, height: 80),
            rootViewController: bannerRoot,
            makeKey: true
        )
        defer { teardownWindow(bannerWindow) }

        XCTAssertFalse(tracker.isInPrimaryWindowAndCoversMostOfIt(bannerRoot))

        tracker.handleViewDidAppear(bannerRoot)
        bannerWindow.isHidden = true
        mainWindow.makeKeyAndVisible()

        activeSnapshot = MPScreenSnapshot(controller: home, scene: mainWindow.windowScene, isOverlay: false)
        tracker.evaluateVisibleScreenNow(root: home, scene: mainWindow.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: activeSnapshot), firstId)
    }

    func testActivationWithKeyBannerWindowCorrelatesScreenIdWhileKeyAndAfterDismissal() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let mainWindow = makeTestWindow(rootViewController: home, makeKey: true)
        defer { teardownWindow(mainWindow) }

        let bannerRoot = FlutterViewController()
        let bannerWindow = makeTestWindow(
            frame: CGRect(x: 0, y: 0, width: mainWindow.bounds.width, height: 80),
            rootViewController: bannerRoot,
            makeKey: true
        )
        defer { teardownWindow(bannerWindow) }

        XCTAssertFalse(tracker.isInPrimaryWindowAndCoversMostOfIt(bannerRoot))

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                guard let primary = MPScreenViewIdManager.primaryWindow(
                    in: [mainWindow, bannerWindow],
                    allowNonNormalFallback: true
                ), let root = primary.rootViewController else {
                    return .unresolved
                }
                return MPScreenViewIdManager.resolveFromRoot(root, scene: primary.windowScene, autoTrackingEnabled: true)
            }
        )
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, scene, completion in
            let snapshot = MPScreenSnapshot(controller: controller, scene: scene, isOverlay: false)
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: mainWindow.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let emittedId = emitted.first?.1
        XCTAssertNotNil(emittedId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)

        bannerWindow.isHidden = true
        mainWindow.makeKeyAndVisible()

        tracker.evaluateVisibleScreenNow(root: home, scene: mainWindow.windowScene)
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), emittedId)
    }

    func testPagingContainerOffScreenPreviousPageLogsReturnAfterSkippedPage() {
        let tracker = MPAutoScreenTracker()
        let container = UIViewController()
        let window = makeTestWindow(rootViewController: container)
        defer { teardownWindow(window) }
        let bounds = window.bounds
        container.view.frame = bounds

        let scrollView = UIScrollView(frame: bounds)
        scrollView.clipsToBounds = true
        scrollView.contentSize = CGSize(width: bounds.width * 2, height: bounds.height)
        container.view.addSubview(scrollView)

        let pageA = SamplePartnerHomeViewController()
        container.addChild(pageA)
        pageA.view.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        scrollView.addSubview(pageA.view)
        pageA.didMove(toParent: container)

        let pageB = FlutterViewController()
        container.addChild(pageB)
        pageB.view.frame = CGRect(x: bounds.width, y: 0, width: bounds.width, height: bounds.height)
        scrollView.addSubview(pageB.view)
        pageB.didMove(toParent: container)

        var activeSnapshot = MPScreenSnapshot(controller: pageA, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(pageA)
        drainMainQueue(description: "paging page A initial appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        scrollView.contentOffset = CGPoint(x: bounds.width, y: 0)
        activeSnapshot = MPScreenSnapshot(controller: pageB, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(pageB)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])

        scrollView.contentOffset = .zero
        activeSnapshot = MPScreenSnapshot(controller: pageA, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(pageA)
        drainMainQueue(description: "paging page A return appear")

        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstId)
    }

    func testStackingContainerOccludedPreviousPageLogsReturnAfterSkippedPage() {
        let tracker = MPAutoScreenTracker()
        let container = UIViewController()
        let window = makeTestWindow(rootViewController: container)
        defer { teardownWindow(window) }
        container.view.frame = window.bounds

        let pageA = SamplePartnerHomeViewController()
        container.addChild(pageA)
        pageA.view.frame = container.view.bounds
        container.view.addSubview(pageA.view)
        pageA.didMove(toParent: container)

        var activeSnapshot = MPScreenSnapshot(controller: pageA, scene: window.windowScene, isOverlay: false)
        let idManager = MPScreenViewIdManager(snapshotProvider: { activeSnapshot })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: activeSnapshot)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(pageA)
        drainMainQueue(description: "stacking page A initial appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        let pageB = FlutterViewController()
        container.addChild(pageB)
        pageB.view.frame = container.view.bounds
        container.view.addSubview(pageB.view)
        pageB.didMove(toParent: container)

        activeSnapshot = MPScreenSnapshot(controller: pageB, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(pageB)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])

        pageB.willMove(toParent: nil)
        pageB.view.removeFromSuperview()
        pageB.removeFromParent()

        activeSnapshot = MPScreenSnapshot(controller: pageA, scene: window.windowScene, isOverlay: false)
        tracker.handleViewDidAppear(pageA)
        drainMainQueue(description: "stacking page A return appear")

        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        XCTAssertNotNil(emitted.last?.1)
        XCTAssertNotEqual(emitted.last?.1, firstId)
    }

    func testExcludedOverlaySubtreeDoesNotEmitEmbeddedChildScreen() {
        let tracker = MPAutoScreenTracker()
        let overlay = RoktUXSwiftUIViewController()
        let embeddedChild = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: overlay)
        defer { teardownWindow(window) }
        overlay.view.frame = window.bounds
        overlay.addChild(embeddedChild)
        embeddedChild.view.frame = overlay.view.bounds
        overlay.view.addSubview(embeddedChild.view)
        embeddedChild.didMove(toParent: overlay)

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: overlay, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
    }

    func testSceneActivationReEvaluatesVisibleScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activation initial settle")
            XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activation deduplicates unchanged screen")
            XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
        } else {
            tracker.reEvaluateVisibleScreenIfEnabled()
            drainMainQueue(description: "legacy re-evaluation dispatch")
            drainMainQueue(description: "legacy re-evaluation settle")
            XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
        }
    }

    func testIsMpNoTrackGetterOptOutIsHonored() {
        let tracker = MPAutoScreenTracker()
        XCTAssertTrue(tracker.shouldSkipController(SampleIsMpNoTrackViewController()))
    }

    func testConcurrentCallbackConfigurationAndEvaluationIsThreadSafe() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

        tracker.setEnabled(true, installSwizzles: false)

        let group = DispatchGroup()
        let writerQueue = DispatchQueue(label: "com.mparticle.test.autoscreen.callbacks", attributes: .concurrent)
        for i in 0..<200 {
            group.enter()
            writerQueue.async {
                tracker.configureCallbacks(
                    isOptedOut: { i % 7 == 0 },
                    isManualLatched: { false },
                    emit: { _, _, completion in completion(false) }
                )
                group.leave()
            }
        }

        for _ in 0..<200 {
            tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        }

        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
    }

    func testNamedParentFallsBackWhenFullBoundsChildIsSkippedSystemOrPrivate() {
        let children: [UIViewController]
        #if canImport(AVKit)
        children = [AVPlayerViewController(), _SamplePrivateChildViewController()]
        #else
        children = [UITableViewController(), _SamplePrivateChildViewController()]
        #endif

        for child in children {
            let tracker = MPAutoScreenTracker()
            let parent = SamplePartnerHomeViewController()
            let window = makeTestWindow(rootViewController: parent)
            defer { teardownWindow(window) }

            parent.view.frame = window.bounds
            parent.addChild(child)
            child.view.frame = parent.view.bounds
            parent.view.addSubview(child.view)
            child.didMove(toParent: parent)

            var emitted: [String] = []
            tracker.configureCallbacks(emit: { name, _, completion in
                emitted.append(name)
                completion(true)
            })
            tracker.setEnabled(true, installSwizzles: false)

            XCTAssertFalse(tracker.shouldSkipController(parent))
            tracker.handleViewDidAppear(parent)
            drainMainQueue(description: "named parent with skipped full-bounds child")
            XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

            tracker.handleViewDidAppear(child)
            tracker.evaluateVisibleScreenNow(root: parent, scene: window.windowScene)
            XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
        }
    }

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testNamedParentFallsBackWhenFullBoundsChildIsErasedHostingController() {
        let tracker = MPAutoScreenTracker()
        let parent = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: parent)
        defer { teardownWindow(window) }

        parent.view.frame = window.bounds
        let erased = UIHostingController(rootView: AnyView(EmptyView()))
        parent.addChild(erased)
        erased.view.frame = parent.view.bounds
        parent.view.addSubview(erased.view)
        erased.didMove(toParent: parent)

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        XCTAssertFalse(tracker.shouldSkipController(parent))
        tracker.handleViewDidAppear(parent)
        drainMainQueue(description: "named parent with erased hosting child")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        tracker.handleViewDidAppear(erased)
        tracker.evaluateVisibleScreenNow(root: parent, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
    }
    #endif

    func testNamedParentDoesNotFallBackWhenFullBoundsChildIsWrapperOrNoTrack() {
        for child in [FlutterViewController(), SampleNoTrackViewController()] {
            let tracker = MPAutoScreenTracker()
            let parent = SamplePartnerHomeViewController()
            let window = makeTestWindow(rootViewController: parent)
            defer { teardownWindow(window) }

            parent.view.frame = window.bounds
            parent.addChild(child)
            child.view.frame = parent.view.bounds
            parent.view.addSubview(child.view)
            child.didMove(toParent: parent)

            var emitted: [String] = []
            tracker.configureCallbacks(emit: { name, _, completion in
                emitted.append(name)
                completion(true)
            })
            tracker.setEnabled(true, installSwizzles: false)

            XCTAssertTrue(tracker.shouldSkipController(parent))
            tracker.evaluateVisibleScreenNow(root: parent, scene: window.windowScene)
            XCTAssertEqual(emitted, [])
        }
    }

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testEmbeddedNavWithErasedHostingRootClearsActiveHostRecord() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }
        host.view.frame = window.bounds

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(host)
        drainMainQueue(description: "host initial appear")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        let erased = UIHostingController(rootView: AnyView(EmptyView()))
        let embeddedNav = UINavigationController(rootViewController: erased)
        host.addChild(embeddedNav)
        embeddedNav.view.frame = host.view.bounds
        host.view.addSubview(embeddedNav.view)
        embeddedNav.didMove(toParent: host)
        embeddedNav.view.layoutIfNeeded()

        tracker.handleViewDidAppear(erased)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        embeddedNav.willMove(toParent: nil)
        embeddedNav.view.removeFromSuperview()
        embeddedNav.removeFromParent()

        tracker.handleViewDidAppear(host)
        drainMainQueue(description: "host return after embedded nav removal")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"])
    }
    #endif

    func testFullScreenSystemModalWithSystemChildKeepsUnderlyingActiveScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.view.frame = window.bounds

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home initial appear before system modal")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        let modal = PKPaymentAuthorizationViewController()
        modal.modalPresentationStyle = .fullScreen
        modal.stubbedPresenting = home
        modal.view.frame = window.bounds
        window.addSubview(modal.view)
        home.view.isHidden = true

#if canImport(AVKit)
        let internalChild: UIViewController = AVPlayerViewController()
#else
        let internalChild: UIViewController = _SamplePrivateChildViewController()
#endif
        modal.addChild(internalChild)
        internalChild.view.frame = modal.view.bounds
        modal.view.addSubview(internalChild.view)
        internalChild.didMove(toParent: modal)

        tracker.handleViewDidAppear(modal)
        tracker.handleViewDidAppear(internalChild)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        modal.view.removeFromSuperview()
        home.view.isHidden = false
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home return after system modal dismissal")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
    }

#if canImport(AVKit)
    func testPushedSystemControllerStillClearsUnderlyingActiveScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.frame = window.bounds
        nav.view.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home initial appear before pushed system controller")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        let player = AVPlayerViewController()
        nav.pushViewController(player, animated: false)
        nav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(player)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home return after popped system controller")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"])
    }
#endif

    func testElevatedFullSizeKeyWindowHidingReEvaluatesMainWindowScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let mainWindow = makeTestWindow(rootViewController: home)
        let lockWindow = UIWindow(frame: mainWindow.bounds)
        lockWindow.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        lockWindow.rootViewController = UIViewController()
        lockWindow.makeKeyAndVisible()
        defer {
            teardownWindow(lockWindow)
            teardownWindow(mainWindow)
        }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        XCTAssertNil(MPScreenViewIdManager.primaryWindow(in: [mainWindow, lockWindow]))
        XCTAssertEqual(emitted, [])

        lockWindow.isHidden = true
        mainWindow.makeKeyAndVisible()
        tracker.handleWindowDidBecomeKey(
            Notification(name: UIWindow.didBecomeKeyNotification, object: mainWindow)
        )
        drainMainQueue(description: "main window becomes key after lock window hides")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        tracker.handleWindowDidBecomeKey(
            Notification(name: UIWindow.didBecomeKeyNotification, object: mainWindow)
        )
        drainMainQueue(description: "repeat key window notification deduplicates active screen")
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
    }
}
