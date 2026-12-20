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

    @discardableResult
    func claimSwiftUIScreen(
        name: String,
        claimId: String? = nil,
        attributes: [String: Any]? = nil,
        controller: UIViewController? = nil,
        scene: UIWindowScene? = nil
    ) -> UInt64 {
        claimSwiftUIScreenRaw(
            name: name,
            claimId: claimId,
            attributes: attributes,
            controller: controller,
            scene: scene
        )
    }

    func releaseSwiftUIScreenClaim(
        name: String?,
        for viewController: UIViewController,
        scene: UIWindowScene? = nil
    ) {
        releaseSwiftUIScreenClaim(name: name, claimId: nil, for: viewController, scene: scene)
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
    var stubbedPresentedController: UIViewController?

    override var presentedViewController: UIViewController? {
        stubbedPresentedController ?? super.presentedViewController
    }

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

    func testDetachedAlertDismissalKeepsScreenAndId() {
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
        alert.stubbedPresenting = nil
        alert.view.removeFromSuperview()
        alert.stubbedIsBeingDismissed = true
        XCTAssertTrue(alert.isBeingDismissed)
        XCTAssertNil(alert.viewIfLoaded?.window)
        XCTAssertNil(alert.presentingViewController)

        tracker.handleViewDidDisappear(alert)
        drainMainQueue(description: "detached alert dismiss settle")
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: homeSnapshot), originalId)
    }

    func testDetachedApplePaySheetDismissalKeepsScreenAndId() {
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
        paymentSheet.stubbedPresenting = nil
        paymentSheet.view.removeFromSuperview()
        paymentSheet.stubbedIsBeingDismissed = true
        XCTAssertTrue(paymentSheet.isBeingDismissed)
        XCTAssertNil(paymentSheet.viewIfLoaded?.window)
        XCTAssertNil(paymentSheet.presentingViewController)

        tracker.handleViewDidDisappear(paymentSheet)
        drainMainQueue(description: "detached payment sheet dismiss settle")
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

        // Push mpNoTrack inside the sub-60% sheet: must clear T's active record without logging the presenter.
        let noTrack = SampleNoTrackViewController()
        sheetNav.pushViewController(noTrack, animated: false)
        sheetNav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(noTrack)
        drainMainQueue(description: "sub-60% sheet push mpNoTrack does not log presenter")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController", "SamplePartnerDetailViewController"])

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

    func testSetNoTrackSuppressesAndReenablesAutomaticTracking() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let home = SamplePartnerHomeViewController()
        window.rootViewController = home
        window.makeKeyAndVisible()
        _ = home.view

        tracker.setNoTrack(true, for: home)
        tracker.setNoTrack(true, for: home)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertTrue(emitted.isEmpty)

        // Removing one of two overlapping opt-outs keeps the controller opted out.
        tracker.setNoTrack(false, for: home)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertTrue(emitted.isEmpty)

        // Removing the final opt-out re-enables tracking and schedules evaluation.
        tracker.setNoTrack(false, for: home)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
    }

    func testNoTrackAppliedAndRemovedOnAlreadyLoggedScreenDoesNotDuplicate() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let home = SamplePartnerHomeViewController()
        window.rootViewController = home
        window.makeKeyAndVisible()
        _ = home.view

        // Screen is already logged automatically.
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        // A transient .mpNoTrack view appears and disappears in the same host.
        tracker.setNoTrack(true, for: home)
        tracker.handleViewDidAppear(home)
        tracker.setNoTrack(false, for: home)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        // Same guarantee for a SwiftUI-claimed screen whose claim was already consumed.
        let detail = SamplePartnerDetailViewController()
        window.rootViewController = detail
        _ = detail.view
        tracker.claimSwiftUIScreen(name: "CustomDetail", controller: detail, scene: nil)
        tracker.evaluateVisibleScreenNow(root: detail, scene: nil)
        tracker.setNoTrack(true, for: detail)
        tracker.handleViewDidAppear(detail)
        tracker.setNoTrack(false, for: detail)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])
    }

    func testNoTrackRootStillTracksPresentedModal() {
        let tracker = MPAutoScreenTracker()
        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = SamplePresentingViewController()
        let modal = SamplePartnerDetailViewController()
        modal.modalPresentationStyle = .fullScreen
        root.stubbedPresentedController = modal
        window.rootViewController = root
        window.makeKeyAndVisible()
        _ = root.view
        modal.view.frame = window.bounds
        window.addSubview(modal.view)
        tracker.setNoTrack(true, for: root)

        tracker.evaluateVisibleScreenNow(root: root, scene: nil)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    func testSwiftUIClaimSurvivesToggleAndClearsOnReleaseOrRollback() {
        let tracker = MPAutoScreenTracker()
        var autoEmitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            autoEmitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let home = SamplePartnerHomeViewController()
        window.rootViewController = home
        window.makeKeyAndVisible()
        _ = home.view

        // Claim suppresses duplicate even across AutoLogPageView off -> on toggle.
        let token = tracker.claimSwiftUIScreen(name: "CustomSwiftUIScreen", controller: home, scene: nil)
        tracker.setEnabled(false, installSwizzles: false)
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertTrue(autoEmitted.isEmpty)

        // Rollback clears failed claim by token without retaining controller or scene so automatic fallback can emit.
        tracker.rollbackSwiftUIScreenClaim(token: token, controller: nil, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertEqual(autoEmitted, ["SamplePartnerHomeViewController"])

        // Release clears claim when named SwiftUI route disappears.
        tracker.claimSwiftUIScreen(name: "AnotherSwiftUIScreen", controller: home, scene: nil)
        tracker.releaseSwiftUIScreenClaim(name: "AnotherSwiftUIScreen", for: home, scene: nil)
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertEqual(autoEmitted.count, 2)
    }

    func testErasedSwiftUIHostAppearPreservesOwnClaim() {
        let tracker = MPAutoScreenTracker()
        var autoEmitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            autoEmitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = SamplePresentingViewController()
        let erasedHost = UIHostingController(rootView: AnyView(Text("Erased")))
        erasedHost.modalPresentationStyle = .fullScreen
        root.stubbedPresentedController = erasedHost
        window.rootViewController = root
        window.makeKeyAndVisible()
        _ = root.view
        erasedHost.view.frame = window.bounds
        window.addSubview(erasedHost.view)

        tracker.claimSwiftUIScreen(name: "ErasedScreen", controller: erasedHost, scene: nil)
        tracker.handleViewDidAppear(erasedHost)

        // Release schedules a settle pass for the underlying root only if the claim survived viewDidAppear.
        root.stubbedPresentedController = nil
        tracker.releaseSwiftUIScreenClaim(name: "ErasedScreen", for: erasedHost, scene: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(autoEmitted, ["SamplePresentingViewController"])
    }

    func testOutgoingSameNameClaimTokenDoesNotReleaseIncomingClaim() {
        let tracker = MPAutoScreenTracker()
        var autoEmitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            autoEmitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let home = SamplePartnerHomeViewController()
        window.rootViewController = home
        window.makeKeyAndVisible()
        _ = home.view

        // Outgoing appearance claims "Product" with token A; incoming claims "Product" with token B on the same host.
        tracker.claimSwiftUIScreen(name: "Product", claimId: "claim-A", controller: home, scene: nil)
        tracker.claimSwiftUIScreen(name: "Product", claimId: "claim-B", controller: home, scene: nil)

        // Outgoing disappear releases token A; incoming claim B must stay active and suppress automatic emission.
        tracker.releaseSwiftUIScreenClaim(name: "Product", claimId: "claim-A", for: home, scene: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertTrue(autoEmitted.isEmpty)

        // Incoming disappear releases token B; automatic tracking is allowed again.
        tracker.releaseSwiftUIScreenClaim(name: "Product", claimId: "claim-B", for: home, scene: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(autoEmitted, ["SamplePartnerHomeViewController"])
    }

    func testPushingSkippedScreenInPageSheetNavDoesNotLogUnderlyingPresenter() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(presenting)
        drainMainQueue(description: "presenting appear before page-sheet nav")
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheetRoot = SamplePartnerHomeViewController()
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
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

        tracker.handleViewDidAppear(sheetRoot)
        drainMainQueue(description: "page-sheet root appear")
        XCTAssertEqual(emitted, ["SamplePresentingViewController", "SamplePartnerHomeViewController"])

        let skipped = SampleNoTrackViewController()
        sheetNav.pushViewController(skipped, animated: false)
        sheetNav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(skipped)
        drainMainQueue(description: "skipped push in page-sheet nav does not log presenter")
        XCTAssertEqual(emitted, ["SamplePresentingViewController", "SamplePartnerHomeViewController"])

        sheetNav.popViewController(animated: false)
        sheetNav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(sheetRoot)
        drainMainQueue(description: "pop back to page-sheet root logs return")
        XCTAssertEqual(
            emitted,
            [
                "SamplePresentingViewController",
                "SamplePartnerHomeViewController",
                "SamplePartnerHomeViewController"
            ]
        )
    }

    func testOuterHostClaimWithNestedNavigationChildSuppressesForegroundSettleAndReleasesByOwner() {
        let tracker = MPAutoScreenTracker()
        let outerHost = UIHostingController(rootView: AnyView(Text("Outer")))
        let childHost = UIHostingController(rootView: SampleSwiftUIRootView())
        let nav = UINavigationController(rootViewController: childHost)
        let window = makeTestWindow(rootViewController: outerHost)
        defer { teardownWindow(window) }

        outerHost.addChild(nav)
        nav.view.frame = outerHost.view.bounds
        outerHost.view.addSubview(nav.view)
        nav.didMove(toParent: outerHost)
        nav.view.layoutIfNeeded()
        childHost.view.layoutIfNeeded()
        window.layoutIfNeeded()

        let idManager = MPScreenViewIdManager(snapshotProvider: {
            MPScreenViewIdManager.resolveFromRoot(outerHost, scene: window.windowScene)
        })
        let claimSnapshot = MPScreenViewIdManager.snapshot(for: outerHost, scene: window.windowScene)
        let originalVisitId = idManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: claimSnapshot
        )
        XCTAssertNotNil(originalVisitId)

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            _ = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "OuterScreen",
            claimId: "claim-outer",
            controller: outerHost,
            scene: window.windowScene
        )

        // Foreground reactivation / settle passes must suppress the nested child and preserve the visit ID.
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
        XCTAssertEqual(idManager.currentScreenViewId(), originalVisitId)

        // Releasing by the owning outer host clears the consumed claim and resumes automatic tracking.
        tracker.releaseSwiftUIScreenClaim(
            name: "OuterScreen",
            claimId: "claim-outer",
            for: outerHost,
            scene: window.windowScene
        )
        drainMainQueue(description: "release outer nested host claim")
        XCTAssertEqual(emitted, ["SampleSwiftUIRootView"])

        // Re-claiming and pushing a new child must still track the pushed destination.
        emitted.removeAll()
        tracker.claimSwiftUIScreen(
            name: "OuterScreen",
            claimId: "claim-outer-2",
            controller: outerHost,
            scene: window.windowScene
        )
        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    func testOuterHostClaimBeforeNestedNavigationLayoutSuppressesInitialChildAndTracksLaterPush() {
        let tracker = MPAutoScreenTracker()
        let outerHost = UIHostingController(rootView: AnyView(Text("Outer")))
        let childHost = UIHostingController(rootView: SampleSwiftUIRootView())
        let nav = UINavigationController(rootViewController: childHost)
        let window = makeTestWindow(rootViewController: outerHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        // Claim fires before the nested navigation controller is attached and laid out.
        tracker.claimSwiftUIScreen(
            name: "OuterScreen",
            claimId: "claim-pre-layout",
            controller: outerHost,
            scene: window.windowScene
        )

        outerHost.addChild(nav)
        nav.view.frame = outerHost.view.bounds
        outerHost.view.addSubview(nav.view)
        nav.didMove(toParent: outerHost)
        nav.view.layoutIfNeeded()
        childHost.view.layoutIfNeeded()
        window.layoutIfNeeded()

        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        // Releasing the claim confirms childHost is trackable and was suppressed by the deferred claim.
        tracker.releaseSwiftUIScreenClaim(
            name: "OuterScreen",
            claimId: "claim-pre-layout",
            for: outerHost,
            scene: window.windowScene
        )
        drainMainQueue(description: "release pre-layout outer host claim")
        XCTAssertEqual(emitted, ["SampleSwiftUIRootView"])

        // A named destination pushed onto the nested navigation stack still emits.
        emitted.removeAll()
        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    func testOuterHostClaimWithAlreadyLaidOutUnnamedChildStillTracksPushedNamedChild() {
        let tracker = MPAutoScreenTracker()
        let outerHost = UIHostingController(rootView: AnyView(Text("Outer")))
        let unnamedChild = UIHostingController(rootView: AnyView(Text("Inner")))
        let nav = UINavigationController(rootViewController: unnamedChild)
        let window = makeTestWindow(rootViewController: outerHost)
        defer { teardownWindow(window) }

        outerHost.addChild(nav)
        nav.view.frame = outerHost.view.bounds
        outerHost.view.addSubview(nav.view)
        nav.didMove(toParent: outerHost)
        nav.view.layoutIfNeeded()
        unnamedChild.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "OuterScreen",
            claimId: "claim-unnamed-child",
            controller: outerHost,
            scene: window.windowScene
        )

        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    func testClaimedSkippedSheetPreservesClaimAcrossSceneActivationAndLogsReturnOnDismissal() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheet = UIHostingController(rootView: AnyView(Text("Settings")))
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overFullScreen
        sheet.view.backgroundColor = .clear
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        sheet.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheet
        XCTAssertTrue(tracker.shouldSkipController(sheet))

        tracker.claimSwiftUIScreen(
            name: "Settings",
            claimId: "claim-sheet",
            controller: sheet,
            scene: window.windowScene
        )

        // Direct settle and repeated scene reactivations must not re-log the underlying presenter.
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "first scene activation with claimed skipped sheet")
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "second scene activation with claimed skipped sheet")
        } else {
            tracker.evaluateVisibleScreenNow(root: presenting, scene: nil)
        }
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        // Once the claimed sheet is dismissed, scene activation settle logs the return to the presenter.
        presenting.stubbedPresentedController = nil
        sheet.view.removeFromSuperview()
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activation after claimed sheet dismissal")
        } else {
            tracker.evaluateVisibleScreenNow(root: presenting, scene: nil)
        }
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SamplePresentingViewController"]
        )
    }

    func testSiblingContextLocalClaimedSheetDoesNotSuppressNewTrackableSibling() {
        let tracker = MPAutoScreenTracker()
        let container = UIViewController()
        let window = makeTestWindow(rootViewController: container)
        defer { teardownWindow(window) }

        let firstChild = SamplePresentingViewController()
        container.addChild(firstChild)
        firstChild.view.frame = container.view.bounds
        container.view.addSubview(firstChild.view)
        firstChild.didMove(toParent: container)

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        let sheetRoot = UIHostingController(rootView: AnyView(Text("Settings")))
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        sheetNav.view.backgroundColor = .clear
        sheetRoot.view.backgroundColor = .clear
        #endif
        sheetNav.stubbedPresenting = firstChild
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        firstChild.stubbedPresentedController = sheetNav

        tracker.claimSwiftUIScreen(
            name: "Settings",
            claimId: "claim-sibling-sheet",
            controller: sheetRoot,
            scene: window.windowScene
        )

        // Bring a trackable sibling to the front in the same container; firstChild's sheet must not suppress it.
        let secondChild = SamplePartnerDetailViewController()
        container.addChild(secondChild)
        secondChild.view.frame = container.view.bounds
        container.view.addSubview(secondChild.view)
        secondChild.didMove(toParent: container)
        container.view.layoutIfNeeded()

        tracker.evaluateVisibleScreenNow(root: container, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    func testClaimedSkippedSheetDoesNotSuppressTrackableModalPresentedAboveIt() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheetRoot = UIHostingController(rootView: AnyView(Text("Settings")))
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        sheetNav.view.backgroundColor = .clear
        sheetRoot.view.backgroundColor = .clear
        #endif
        sheetNav.stubbedPresenting = presenting
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetNav

        tracker.claimSwiftUIScreen(
            name: "Settings",
            claimId: "claim-sheet-nav",
            controller: sheetRoot,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        // A trackable modal presented above the claimed sheet must still emit.
        let modal = SamplePartnerDetailViewController()
        modal.view.frame = window.bounds
        window.addSubview(modal.view)
        sheetNav.stubbedPresentedController = modal
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SamplePartnerDetailViewController"]
        )
    }

    func testStackedClaimedSheetsSuppressPresenterAfterTopSheetDismisses() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheetARoot = UIHostingController(rootView: AnyView(Text("Sheet A")))
        let sheetANav = SampleDismissableNavController(rootViewController: sheetARoot)
        #if !os(tvOS)
        sheetANav.modalPresentationStyle = .pageSheet
        #else
        sheetANav.modalPresentationStyle = .overFullScreen
        sheetANav.view.backgroundColor = .clear
        sheetARoot.view.backgroundColor = .clear
        #endif
        sheetANav.stubbedPresenting = presenting
        sheetANav.view.frame = window.bounds
        window.addSubview(sheetANav.view)
        sheetANav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetANav

        tracker.claimSwiftUIScreen(
            name: "SheetA",
            claimId: "claim-sheet-a",
            controller: sheetARoot,
            scene: window.windowScene
        )

        let sheetBRoot = UIHostingController(rootView: AnyView(Text("Sheet B")))
        let sheetBNav = SampleDismissableNavController(rootViewController: sheetBRoot)
        #if !os(tvOS)
        sheetBNav.modalPresentationStyle = .pageSheet
        #else
        sheetBNav.modalPresentationStyle = .overFullScreen
        sheetBNav.view.backgroundColor = .clear
        sheetBRoot.view.backgroundColor = .clear
        #endif
        sheetBNav.stubbedPresenting = sheetANav
        sheetBNav.view.frame = window.bounds
        window.addSubview(sheetBNav.view)
        sheetBNav.view.layoutIfNeeded()
        sheetANav.stubbedPresentedController = sheetBNav

        tracker.claimSwiftUIScreen(
            name: "SheetB",
            claimId: "claim-sheet-b",
            controller: sheetBRoot,
            scene: window.windowScene
        )

        // Dismiss top sheet B while sheet A remains visible; sheet A is restored and presenter stays suppressed.
        sheetBNav.stubbedIsBeingDismissed = true
        sheetANav.stubbedPresentedController = nil
        sheetBNav.view.removeFromSuperview()
        tracker.releaseSwiftUIScreenClaim(
            name: "SheetB",
            claimId: "claim-sheet-b",
            for: sheetBRoot,
            scene: window.windowScene
        )
        drainMainQueue(description: "settle after dismissing top stacked sheet")
        XCTAssertEqual(emitted, ["SamplePresentingViewController", "SheetA"])

        // Dismiss sheet A; return to presenter must now be logged.
        sheetANav.stubbedIsBeingDismissed = true
        presenting.stubbedPresentedController = nil
        sheetANav.view.removeFromSuperview()
        tracker.releaseSwiftUIScreenClaim(
            name: "SheetA",
            claimId: "claim-sheet-a",
            for: sheetARoot,
            scene: window.windowScene
        )
        drainMainQueue(description: "settle after dismissing bottom stacked sheet")
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SheetA", "SamplePresentingViewController"]
        )
    }

    func testDismissingTrackableModalAboveClaimedSheetDoesNotRelogUnderlyingPresenter() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheetRoot = UIHostingController(rootView: AnyView(Text("Settings")))
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        sheetNav.view.backgroundColor = .clear
        sheetRoot.view.backgroundColor = .clear
        #endif
        sheetNav.stubbedPresenting = presenting
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetNav

        tracker.claimSwiftUIScreen(
            name: "Settings",
            claimId: "claim-settings-sheet",
            controller: sheetRoot,
            scene: window.windowScene
        )

        let modal = SampleDismissableSheetController()
        modal.stubbedPresenting = sheetNav
        modal.view.frame = window.bounds
        window.addSubview(modal.view)
        sheetNav.stubbedPresentedController = modal
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SampleDismissableSheetController"]
        )

        // Dismiss the trackable modal while the claimed sheet stays open; the claimed sheet is
        // restored and the underlying presenter must not be re-logged.
        modal.stubbedIsBeingDismissed = true
        sheetNav.stubbedPresentedController = nil
        modal.view.removeFromSuperview()
        tracker.handleViewDidDisappear(modal)
        drainMainQueue(description: "settle after dismissing modal above claimed sheet")
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SampleDismissableSheetController", "Settings"]
        )

        // Dismiss the claimed sheet; return to presenter is now logged.
        sheetNav.stubbedIsBeingDismissed = true
        presenting.stubbedPresentedController = nil
        sheetNav.view.removeFromSuperview()
        tracker.releaseSwiftUIScreenClaim(
            name: "Settings",
            claimId: "claim-settings-sheet",
            for: sheetRoot,
            scene: window.windowScene
        )
        drainMainQueue(description: "settle after dismissing claimed sheet")
        XCTAssertEqual(
            emitted,
            [
                "SamplePresentingViewController",
                "SampleDismissableSheetController",
                "Settings",
                "SamplePresentingViewController"
            ]
        )
    }

    func testNavigationPushUnderInteractiveClaimedSheetLogsPushedScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePartnerHomeViewController()
        let nav = SampleDismissableNavController(rootViewController: home)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        let sheetRoot = UIHostingController(rootView: AnyView(Text("Interactive Sheet")))
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        sheetNav.view.backgroundColor = .clear
        sheetRoot.view.backgroundColor = .clear
        #endif
        sheetNav.stubbedPresenting = nav
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        nav.stubbedPresentedController = sheetNav

        tracker.claimSwiftUIScreen(
            name: "InteractiveSheet",
            claimId: "claim-interactive-sheet",
            controller: sheetRoot,
            scene: window.windowScene
        )

        // Original underlying screen stays suppressed while sheet is open.
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerHomeViewController"])

        // Pushing a new screen underneath the interactive sheet must emit it.
        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(detail)
        drainMainQueue(description: "settle after pushing screen under interactive sheet")
        XCTAssertEqual(
            emitted,
            ["SamplePartnerHomeViewController", "SamplePartnerDetailViewController"]
        )

        // Reactivation while still on detail under the sheet does not duplicate detail.
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(
            emitted,
            ["SamplePartnerHomeViewController", "SamplePartnerDetailViewController"]
        )

        // Pushing an mpNoTrack screen underneath the sheet clears detail's active record so popping back re-logs detail.
        let skipped = SampleNoTrackViewController()
        nav.pushViewController(skipped, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(skipped)
        drainMainQueue(description: "settle after pushing mpNoTrack under interactive sheet")
        XCTAssertEqual(
            emitted,
            ["SamplePartnerHomeViewController", "SamplePartnerDetailViewController"]
        )

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(detail)
        drainMainQueue(description: "settle after popping mpNoTrack back to detail under interactive sheet")
        XCTAssertEqual(
            emitted,
            [
                "SamplePartnerHomeViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerDetailViewController"
            ]
        )

        // Popping back to home underneath the sheet logs the return to home.
        nav.popToRootViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "settle after popping back under interactive sheet")
        XCTAssertEqual(
            emitted,
            [
                "SamplePartnerHomeViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerHomeViewController"
            ]
        )

        // Dismissing the sheet does not duplicate the already-active home screen.
        sheetNav.stubbedIsBeingDismissed = true
        nav.stubbedPresentedController = nil
        sheetNav.view.removeFromSuperview()
        tracker.releaseSwiftUIScreenClaim(
            name: "InteractiveSheet",
            claimId: "claim-interactive-sheet",
            for: sheetRoot,
            scene: window.windowScene
        )
        drainMainQueue(description: "settle after dismissing interactive sheet")
        XCTAssertEqual(
            emitted,
            [
                "SamplePartnerHomeViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerHomeViewController"
            ]
        )
    }

    func testSkippedSheetPresentedOverTrackableClaimedSheetSuppressesTrackableSheet() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let trackableSheet = SamplePartnerDetailViewController()
        let sheetANav = SampleDismissableNavController(rootViewController: trackableSheet)
        #if !os(tvOS)
        sheetANav.modalPresentationStyle = .pageSheet
        #else
        sheetANav.modalPresentationStyle = .overFullScreen
        sheetANav.view.backgroundColor = .clear
        #endif
        sheetANav.stubbedPresenting = presenting
        sheetANav.view.frame = window.bounds
        window.addSubview(sheetANav.view)
        sheetANav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetANav

        tracker.claimSwiftUIScreen(
            name: "TrackableSheet",
            claimId: "claim-trackable-sheet",
            controller: trackableSheet,
            scene: window.windowScene
        )

        let skippedSheetRoot = UIHostingController(rootView: AnyView(Text("Skipped Sheet")))
        let sheetBNav = SampleDismissableNavController(rootViewController: skippedSheetRoot)
        #if !os(tvOS)
        sheetBNav.modalPresentationStyle = .pageSheet
        #else
        sheetBNav.modalPresentationStyle = .overFullScreen
        sheetBNav.view.backgroundColor = .clear
        skippedSheetRoot.view.backgroundColor = .clear
        #endif
        sheetBNav.stubbedPresenting = sheetANav
        sheetBNav.view.frame = window.bounds
        window.addSubview(sheetBNav.view)
        sheetBNav.view.layoutIfNeeded()
        sheetANav.stubbedPresentedController = sheetBNav

        tracker.claimSwiftUIScreen(
            name: "SkippedSheet",
            claimId: "claim-skipped-sheet",
            controller: skippedSheetRoot,
            scene: window.windowScene
        )

        // Scene reactivation while skippedSheetRoot is presented above trackableSheet must not emit trackableSheet.
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])
    }

    func testPushingSkippedScreenInClaimedSheetNavDoesNotLogUnderlyingPresenter() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        let sheetRoot = UIHostingController(rootView: AnyView(Text("Sheet A")))
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .pageSheet
        #else
        sheetNav.modalPresentationStyle = .overFullScreen
        sheetNav.view.backgroundColor = .clear
        sheetRoot.view.backgroundColor = .clear
        #endif
        sheetNav.stubbedPresenting = presenting
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheetNav

        tracker.claimSwiftUIScreen(
            name: "SheetA",
            claimId: "claim-sheet-a",
            controller: sheetRoot,
            scene: window.windowScene
        )

        // Pushing a skipped destination inside the sheet's navigation stack moves sheetRoot off-window
        // while sheetNav remains presented; releasing sheetRoot's claim must not log presenting.
        let skippedDestination = UIHostingController(rootView: AnyView(Text("Sheet B")))
        sheetNav.pushViewController(skippedDestination, animated: false)
        sheetNav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.releaseSwiftUIScreenClaim(
            name: "SheetA",
            claimId: "claim-sheet-a",
            for: sheetRoot,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(skippedDestination)
        drainMainQueue(description: "pushing skipped destination in claimed sheet nav")
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        // A later settle pass while still on the skipped destination in the sheet must keep suppressing presenting.
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePresentingViewController"])

        // Dismissing the sheet from the skipped destination logs the return to presenting.
        sheetNav.stubbedIsBeingDismissed = true
        presenting.stubbedPresentedController = nil
        sheetNav.view.removeFromSuperview()
        tracker.handleViewDidDisappear(sheetNav)
        drainMainQueue(description: "dismissing sheet from skipped destination")
        XCTAssertEqual(
            emitted,
            ["SamplePresentingViewController", "SamplePresentingViewController"]
        )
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

    @available(iOS 13.0, tvOS 13.0, *)
    func testClaimedErasedHostingChildOfNamedParentSuppressesParentFallbackAndReleasesByOwner() {
        let tracker = MPAutoScreenTracker()
        let parent = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: parent)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }

        nav.view.frame = window.bounds
        nav.view.layoutIfNeeded()
        parent.view.frame = nav.view.bounds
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

        tracker.claimSwiftUIScreen(
            name: "Foo",
            claimId: "claim-foo",
            controller: erased,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(erased)
        drainMainQueue(description: "erased hosting child appear after claim")
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, [])

        // Pushing an unrelated named controller still emits normally.
        let pushed = SamplePartnerDetailViewController()
        nav.pushViewController(pushed, animated: false)
        nav.view.layoutIfNeeded()
        pushed.view.frame = nav.view.bounds
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])

        // Returning to parent and re-claiming suppresses parent again, and release restores parent tracking.
        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        tracker.claimSwiftUIScreen(
            name: "Foo",
            claimId: "claim-foo-2",
            controller: erased,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])

        tracker.releaseSwiftUIScreenClaim(
            name: "Foo",
            claimId: "claim-foo-2",
            for: erased,
            scene: window.windowScene
        )
        drainMainQueue(description: "release erased hosting child claim")
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController", "SamplePartnerHomeViewController"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testNamedSiblingReplacingClaimedErasedHostingChildBeforeSettleEmitsSibling() {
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

        tracker.claimSwiftUIScreen(
            name: "Foo",
            claimId: "claim-foo",
            controller: erased,
            scene: window.windowScene
        )

        erased.willMove(toParent: nil)
        erased.view.removeFromSuperview()
        erased.removeFromParent()

        let sibling = SamplePartnerDetailViewController()
        parent.addChild(sibling)
        sibling.view.frame = parent.view.bounds
        parent.view.addSubview(sibling.view)
        sibling.didMove(toParent: parent)

        tracker.evaluateVisibleScreenNow(root: parent, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SamplePartnerDetailViewController"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testClippedErasedHostingChildClaimDoesNotSuppressNamedParent() {
        let tracker = MPAutoScreenTracker()
        let parent = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: parent)
        defer { teardownWindow(window) }

        parent.view.frame = window.bounds
        let scrollView = UIScrollView(frame: CGRect(
            x: 0,
            y: 0,
            width: parent.view.bounds.width,
            height: parent.view.bounds.height * 0.4
        ))
        scrollView.clipsToBounds = true
        parent.view.addSubview(scrollView)

        let erased = UIHostingController(rootView: AnyView(EmptyView()))
        parent.addChild(erased)
        erased.view.frame = parent.view.bounds
        scrollView.addSubview(erased.view)
        erased.didMove(toParent: parent)

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Foo",
            claimId: "claim-foo",
            controller: erased,
            scene: window.windowScene
        )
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

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetSessionStatePreservesConsumedSwiftUIClaimAcrossSessionBoundary() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: SampleSwiftUIRootView())
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [(String, [String: Any])] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, attrs))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Product",
            claimId: "claim-product",
            attributes: ["sku": "sku-42"],
            controller: host,
            scene: window.windowScene
        )
        // Consume _activeClaim on the initial evaluation.
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), [])

        // Session boundary while the .mpScreen host remains mounted re-emits the explicit claim with custom attributes and no auto flag.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Product"])
        XCTAssertEqual(emitted[0].1["sku"] as? String, "sku-42")
        XCTAssertNil(emitted[0].1["is_auto_page_view"])
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Product"])

        // A second session boundary still preserves claim ownership and custom attributes.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Product", "Product"])
        XCTAssertEqual(emitted[1].1["sku"] as? String, "sku-42")
        XCTAssertNil(emitted[1].1["is_auto_page_view"])

        // Releasing the claim restores automatic emission for the host.
        tracker.releaseSwiftUIScreenClaim(
            name: "Product",
            claimId: "claim-product",
            for: host,
            scene: window.windowScene
        )
        drainMainQueue(description: "release preserved SwiftUI claim after session reset")
        XCTAssertEqual(emitted.map(\.0), ["Product", "Product", "SampleSwiftUIRootView"])
        XCTAssertEqual(emitted[2].1["is_auto_page_view"] as? String, "true")
        XCTAssertNil(emitted[2].1["sku"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetSessionStatePreservesPresentedSheetClaimAcrossSessionBoundary() {
        let tracker = MPAutoScreenTracker()
        let presenting = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: presenting)
        defer { teardownWindow(window) }

        var emitted: [(String, [String: Any])] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, attrs))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        XCTAssertEqual(emitted[0].1["is_auto_page_view"] as? String, "true")

        let sheet = UIHostingController(rootView: AnyView(Text("Sheet")))
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overFullScreen
        sheet.view.backgroundColor = .clear
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        sheet.view.layoutIfNeeded()
        presenting.stubbedPresentedController = sheet

        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet",
            attributes: ["sheet_id": "checkout-summary"],
            controller: sheet,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])

        // Session boundary while the claimed sheet remains presented re-emits the sheet's explicit claim with custom attributes and no auto flag.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController", "Sheet"])
        XCTAssertEqual(emitted[1].1["sheet_id"] as? String, "checkout-summary")
        XCTAssertNil(emitted[1].1["is_auto_page_view"])
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController", "Sheet"])

        // Dismissing the sheet after the session boundary allows automatic return logging.
        presenting.stubbedPresentedController = nil
        sheet.view.removeFromSuperview()
        tracker.evaluateVisibleScreenNow(root: presenting, scene: window.windowScene)
        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePresentingViewController", "Sheet", "SamplePresentingViewController"]
        )
        XCTAssertEqual(emitted[2].1["is_auto_page_view"] as? String, "true")
        XCTAssertNil(emitted[2].1["sheet_id"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetSessionStateReemitRollbackPreservesSwiftUIClaimAttributes() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: SampleSwiftUIRootView())
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [(String, [String: Any])] = []
        var shouldSucceed = false
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, attrs))
            completion(shouldSucceed)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Product",
            claimId: "claim-rollback",
            attributes: ["sku": "sku-99"],
            controller: host,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        // First re-emit fails and rolls back, keeping custom attributes intact for retry.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Product"])
        XCTAssertEqual(emitted[0].1["sku"] as? String, "sku-99")
        XCTAssertNil(emitted[0].1["is_auto_page_view"])

        shouldSucceed = true
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Product", "Product"])
        XCTAssertEqual(emitted[1].1["sku"] as? String, "sku-99")
        XCTAssertNil(emitted[1].1["is_auto_page_view"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetSessionStateDoesNotSuppressDifferentTabUnderOuterClaimedTabView() {
        let tracker = MPAutoScreenTracker()
        let outerHost = UIHostingController(rootView: AnyView(Text("Main")))
        let tab1 = SamplePartnerHomeViewController()
        let tab2 = SamplePartnerDetailViewController()
        let tabBar = UITabBarController()
        tabBar.viewControllers = [tab1, tab2]
        tabBar.selectedIndex = 0
        let window = makeTestWindow(rootViewController: outerHost)
        defer { teardownWindow(window) }

        outerHost.addChild(tabBar)
        tabBar.view.frame = outerHost.view.bounds
        outerHost.view.addSubview(tabBar.view)
        tabBar.didMove(toParent: outerHost)
        tabBar.view.layoutIfNeeded()
        tab1.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-main",
            controller: outerHost,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, [])

        // Staying on the same suppressed tab across a session reset re-emits the explicit claim name.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["Main"])

        // Switching to a different tab after a background session end must emit the new tab.
        tracker.resetSessionState()
        tabBar.selectedIndex = 1
        tabBar.view.layoutIfNeeded()
        tab2.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["Main", "SamplePartnerDetailViewController"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetAllStateWipesSwiftUIClaimsForOptOut() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: SampleSwiftUIRootView())
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Product",
            claimId: "claim-product",
            controller: host,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, [])

        tracker.resetAllState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["SampleSwiftUIRootView"])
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

    func testDetachedPageSheetDismissalRelogsUnderlyingScreenAndMatchesPlacementId() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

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
        struct EmittedDetachedScreen {
            let name: String
            let mintedId: String?
            let controller: UIViewController
            let scene: UIWindowScene?
        }
        var emitted: [EmittedDetachedScreen] = []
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
                EmittedDetachedScreen(
                    name: name,
                    mintedId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear")
        XCTAssertEqual(emitted.map(\.name), ["SamplePresentingViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let firstHomeId = emitted.first?.mintedId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        let sheet = SampleDismissableSheetController()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        home.stubbedPresentedController = sheet
        sheet.stubbedPresenting = home
        tracker.handleViewDidAppear(sheet)
        drainMainQueue(description: "pageSheet appear settle")
        XCTAssertEqual(emitted.map(\.name), ["SamplePresentingViewController", "SampleDismissableSheetController"])

        // Simulate UIKit detaching the sheet's view and clearing presentingViewController
        // before viewDidDisappear fires, without calling viewDidAppear on the presenter.
        home.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        XCTAssertTrue(sheet.isBeingDismissed)
        XCTAssertNil(sheet.viewIfLoaded?.window)
        XCTAssertNil(sheet.presentingViewController)

        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "detached pageSheet dismiss settle")

        XCTAssertEqual(
            emitted.map(\.name),
            [
                "SamplePresentingViewController",
                "SampleDismissableSheetController",
                "SamplePresentingViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let secondHomeId = emitted.last?.mintedId
        XCTAssertNotNil(secondHomeId)
        XCTAssertNotEqual(secondHomeId, firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondHomeId)
    }

    func testDetachedPresentedNavigationSheetDismissalRelogsUnderlyingScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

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
        struct EmittedDetachedScreen {
            let name: String
            let mintedId: String?
            let controller: UIViewController
            let scene: UIWindowScene?
        }
        var emitted: [EmittedDetachedScreen] = []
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
                EmittedDetachedScreen(
                    name: name,
                    mintedId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home appear before nav sheet")
        XCTAssertEqual(emitted.map(\.name), ["SamplePresentingViewController"])
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let firstHomeId = emitted.first?.mintedId
        XCTAssertNotNil(firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstHomeId)

        let sheetRoot = SamplePartnerDetailViewController()
        let sheetNav = SampleDismissableNavController(rootViewController: sheetRoot)
        #if !os(tvOS)
        sheetNav.modalPresentationStyle = .formSheet
        #else
        sheetNav.modalPresentationStyle = .overCurrentContext
        #endif
        sheetNav.view.frame = window.bounds
        window.addSubview(sheetNav.view)
        sheetNav.view.layoutIfNeeded()
        home.stubbedPresentedController = sheetNav
        sheetNav.stubbedPresenting = home
        tracker.handleViewDidAppear(sheetNav)
        tracker.handleViewDidAppear(sheetRoot)
        drainMainQueue(description: "formSheet nav appear settle")
        XCTAssertEqual(emitted.map(\.name), ["SamplePresentingViewController", "SamplePartnerDetailViewController"])

        let sheetDetail = SamplePartnerHomeViewController()
        sheetNav.pushViewController(sheetDetail, animated: false)
        sheetNav.view.layoutIfNeeded()
        tracker.handleViewDidAppear(sheetDetail)
        drainMainQueue(description: "formSheet pushed detail appear settle")
        XCTAssertEqual(
            emitted.map(\.name),
            [
                "SamplePresentingViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerHomeViewController"
            ]
        )

        // Simulate UIKit detaching the presented navigation controller and clearing
        // presentingViewController before child and container viewDidDisappear callbacks fire.
        home.stubbedPresentedController = nil
        sheetNav.stubbedPresenting = nil
        sheetNav.view.removeFromSuperview()
        sheetNav.stubbedIsBeingDismissed = true
        XCTAssertTrue(sheetNav.isBeingDismissed)
        XCTAssertFalse(sheetDetail.isBeingDismissed)
        XCTAssertNil(sheetNav.viewIfLoaded?.window)
        XCTAssertNil(sheetNav.presentingViewController)
        XCTAssertNil(sheetDetail.viewIfLoaded?.window)
        XCTAssertNil(sheetDetail.presentingViewController)

        tracker.handleViewDidDisappear(sheetDetail)
        tracker.handleViewDidDisappear(sheetNav)
        drainMainQueue(description: "detached formSheet nav dismiss settle")

        XCTAssertEqual(
            emitted.map(\.name),
            [
                "SamplePresentingViewController",
                "SamplePartnerDetailViewController",
                "SamplePartnerHomeViewController",
                "SamplePresentingViewController"
            ]
        )
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let secondHomeId = emitted.last?.mintedId
        XCTAssertNotNil(secondHomeId)
        XCTAssertNotEqual(secondHomeId, firstHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondHomeId)
    }

    func testRestoredClaimAfterSheetDismissalDeduplicatesSubsequentSettles() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }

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
        struct EmittedRestoredScreen {
            let name: String
            let isAutoPageView: Bool
            let mintedId: String?
            let controller: UIViewController
            let scene: UIWindowScene?
        }
        var emitted: [EmittedRestoredScreen] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, scene, completion in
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
                EmittedRestoredScreen(
                    name: name,
                    isAutoPageView: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home",
            controller: home,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "home claim commit")
        XCTAssertTrue(emitted.isEmpty)

        let sheet = SampleDismissableSheetController()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        home.stubbedPresentedController = sheet
        sheet.stubbedPresenting = home
        tracker.handleViewDidAppear(sheet)
        drainMainQueue(description: "sheet appear suspends presenter claim")
        XCTAssertEqual(emitted.map(\.name), ["SampleDismissableSheetController"])

        home.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "sheet dismiss restores presenter claim")

        XCTAssertEqual(emitted.map(\.name), ["SampleDismissableSheetController", "Home"])
        XCTAssertEqual(emitted.last?.isAutoPageView, false)
        XCTAssertTrue(emitted.last?.controller === home)
        XCTAssertTrue(emitted.last?.scene === window.windowScene)
        let restoredHomeId = emitted.last?.mintedId
        XCTAssertNotNil(restoredHomeId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), restoredHomeId)

        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activation after restored claim")
        }
        tracker.handleWindowDidBecomeKey(
            Notification(name: UIWindow.didBecomeKeyNotification, object: window)
        )
        drainMainQueue(description: "window key settle after restored claim")
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "repeat viewDidAppear after restored claim")

        XCTAssertEqual(emitted.map(\.name), ["SampleDismissableSheetController", "Home"])
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), restoredHomeId)
    }
}
