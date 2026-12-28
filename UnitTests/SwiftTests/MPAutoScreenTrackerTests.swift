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

private final class RNSScreen: UIViewController {
    var stubbedPresentedController: UIViewController?
    weak var stubbedPresentingController: UIViewController?
    var stubbedIsBeingDismissed = false
    override var presentedViewController: UIViewController? {
        stubbedPresentedController
    }

    override var presentingViewController: UIViewController? {
        stubbedPresentingController ?? super.presentingViewController
    }

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed || super.isBeingDismissed
    }
}

private class FlutterViewController: UIViewController {}

private class CDVViewController: UIViewController {
    var stubbedPresentedController: UIViewController?
    override var presentedViewController: UIViewController? {
        stubbedPresentedController
    }
}

private final class SampleCustomWrapperHostViewController: UIViewController {
    var stubbedPresentedController: UIViewController?
    override var presentedViewController: UIViewController? {
        stubbedPresentedController
    }
}

private final class SampleStubTabBarController: UITabBarController {
    var stubbedPresentedController: UIViewController?
    override var presentedViewController: UIViewController? {
        stubbedPresentedController ?? super.presentedViewController
    }
}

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

private final class SPCartViewController: UIViewController {}
private final class OTOrderSummaryViewController: UIViewController {}
private final class QCSettingsViewController: UIViewController {}
private final class BTCheckoutViewController: UIViewController {}
private final class A0ProfileViewController: UIViewController {}
private final class PayPalCheckoutViewController: UIViewController {}
private final class OrderPaymentSheetViewController: UIViewController {}
private final class STPPaymentStatusViewController: UIViewController {}

private final class PageRenderer: UIViewController {}
private final class NavigationRenderer: UIViewController {}
private final class TabbedRenderer: UIViewController {}

private class MainViewController: CDVViewController {}
private final class ViewController: MainViewController {}

private class CAPBridgeViewController: UIViewController {}
private final class CustomCapacitorBridgeViewController: CAPBridgeViewController {}
private final class CustomFlutterViewController: FlutterViewController {}

private class RCTRootViewController: UIViewController {}
private final class CustomRCTRootViewController: RCTRootViewController {}
private class RCTFabricModalHostViewController: UIViewController {}
private final class CustomRCTFabricModalHostViewController: RCTFabricModalHostViewController {}

// swiftlint:disable:next type_name
private class Microsoft_Maui_Platform_PageViewController: UIViewController {}
private final class CustomMauiPageController: Microsoft_Maui_Platform_PageViewController {}

// swiftlint:disable:next type_name
private class Xamarin_Forms_Platform_iOS_PageRenderer: UIViewController {}
private final class CustomXamarinPageController: Xamarin_Forms_Platform_iOS_PageRenderer {}

private class RCTRootView: UIView {}
private final class CustomRCTRootView: RCTRootView {}
private final class WrapperViewHostController: UIViewController {
    override func loadView() {
        view = CustomRCTRootView()
    }
}

private enum OTPublishersHeadlessSDK {
    final class BannerViewController: UIViewController {
        var stubbedIsBeingDismissed = false
        weak var stubbedPresenting: UIViewController?
        override var isBeingDismissed: Bool { stubbedIsBeingDismissed }
        override var presentingViewController: UIViewController? {
            stubbedPresenting ?? super.presentingViewController
        }
    }
}

private enum UsercentricsUI {
    final class UsercentricsBannerViewController: UIViewController {}
}

private enum ConsentViewController {
    final class SPMessageViewController: UIViewController {}
}

private enum Didomi {
    final class ConsentNoticeViewController: UIViewController {}
}

private enum QuantcastChoice {
    final class QCCMPViewController: UIViewController {}
}

private enum Auth0 {
    final class WebAuthViewController: UIViewController {}
}

private enum BraintreeDropIn {
    final class DropInSheetViewController: UIViewController {}
}

private final class BTDropInController: UIViewController {}
private class BTDropInBaseViewController: UIViewController {}
private final class CustomBTDropInChildController: BTDropInBaseViewController {}

private enum Adyen {
    final class DropInComponentViewController: UIViewController {}
}

private enum AdyenDropIn {
    final class DropInViewController: UIViewController {}
}

private enum AdyenComponents {
    final class CardComponentViewController: UIViewController {}
}

private enum KlarnaMobileSDK {
    final class KlarnaCheckoutViewController: UIViewController {}
}

private enum Stripe {
    final class STPPaymentOptionsViewController: UIViewController {}
}

private enum StripePayments {
    final class STPBankSelectionViewController: UIViewController {}
}

private enum StripePaymentsUI {
    final class STPAddCardViewController: UIViewController {}
}

private final class STDSChallengeResponseViewController: UIViewController {}
private final class STDSProgressViewController: UIViewController {}
private final class SFSafariViewController: UIViewController {}
private final class SFAuthenticationViewController: UIViewController {}

private final class CDVWKInAppBrowserViewController: UIViewController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }
}

private enum PayPalCheckout {
    final class NativeCheckoutViewController: UIViewController {}
}

private enum PayPalWebPayments {
    final class PayPalWebCheckoutViewController: UIViewController {}
}

private enum PayPalNativePayments {
    final class PayPalNativeCheckoutViewController: UIViewController {}
}

private enum PayPalPayments {
    final class PayPalCheckoutViewController: UIViewController {}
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

private final class RoktOverlayDismissableController: UIViewController {
    var stubbedIsBeingDismissed = false
    weak var stubbedPresenting: UIViewController?
    var stubbedPresentedController: UIViewController?

    override var isBeingDismissed: Bool {
        stubbedIsBeingDismissed
    }

    override var presentingViewController: UIViewController? {
        stubbedPresenting ?? super.presentingViewController
    }

    override var presentedViewController: UIViewController? {
        stubbedPresentedController ?? super.presentedViewController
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

    func testNoTrackAppliedAndRemovedOnAlreadyLoggedScreenLogsReturnWithFreshScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let home = SamplePartnerHomeViewController()
        window.rootViewController = home
        window.makeKeyAndVisible()
        _ = home.view

        var currentController: UIViewController = home
        let idManager = MPScreenViewIdManager(snapshotProvider: {
            MPScreenSnapshot(controller: currentController, scene: window.windowScene, isOverlay: false)
        })
        var emitted: [(String, String?)] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            emitted.append((name, mintedId))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        // Screen is already logged automatically.
        tracker.evaluateVisibleScreenNow(root: home, scene: nil)
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        // Returning from a .mpNoTrack view in the same host logs a fresh view and screen_view_id.
        tracker.setNoTrack(true, for: home)
        tracker.handleViewDidAppear(home)
        tracker.setNoTrack(false, for: home)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(emitted.map(\.0), ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"])
        let secondId = emitted.last?.1
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(firstId, secondId)

        // Same partner-exclusion return behavior for a SwiftUI-claimed screen in the same host:
        // returning re-emits the claimed .mpScreen name with a fresh screen_view_id, not the raw UIKit class name.
        let detail = SamplePartnerDetailViewController()
        currentController = detail
        window.rootViewController = detail
        _ = detail.view
        tracker.claimSwiftUIScreen(name: "CustomDetail", controller: detail, scene: nil)
        tracker.evaluateVisibleScreenNow(root: detail, scene: nil)
        let beforeNoTrackId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        tracker.setNoTrack(true, for: detail)
        tracker.handleViewDidAppear(detail)
        tracker.setNoTrack(false, for: detail)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(
            emitted.map(\.0),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController", "CustomDetail"]
        )
        let returnClaimId = emitted.last?.1
        XCTAssertNotNil(returnClaimId)
        XCTAssertNotEqual(beforeNoTrackId, returnClaimId)
    }

    func testReturningFromSeparateSwiftUINoTrackScreenLogsFreshScreenViewId() {
        for setNoTrackBeforeAppear in [true, false] {
            let tracker = MPAutoScreenTracker()
            let home = SamplePresentingViewController()
            let window = makeTestWindow(rootViewController: home)
            defer { teardownWindow(window) }
            home.view.frame = window.bounds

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
            XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
            let firstId = emitted.first?.1
            XCTAssertNotNil(firstId)

            let excluded = SampleDismissableSheetController()
            excluded.modalPresentationStyle = .fullScreen
            excluded.view.frame = window.bounds
            window.addSubview(excluded.view)
            home.stubbedPresentedController = excluded
            excluded.stubbedPresenting = home

            if setNoTrackBeforeAppear {
                tracker.setNoTrack(true, for: excluded)
                tracker.handleViewDidAppear(excluded)
            } else {
                tracker.handleViewDidAppear(excluded)
                tracker.setNoTrack(true, for: excluded)
            }
            drainMainQueue(description: "swiftui noTrack modal appear")
            XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])

            home.stubbedPresentedController = nil
            excluded.stubbedPresenting = nil
            excluded.view.removeFromSuperview()
            excluded.stubbedIsBeingDismissed = true
            tracker.handleViewDidDisappear(excluded)
            tracker.setNoTrack(false, for: excluded)
            tracker.handleViewDidAppear(home)
            drainMainQueue(description: "return from swiftui noTrack modal")

            XCTAssertEqual(
                emitted.map(\.0),
                ["SamplePresentingViewController", "SamplePresentingViewController"]
            )
            let secondId = emitted.last?.1
            XCTAssertNotNil(secondId)
            XCTAssertNotEqual(firstId, secondId)
        }
    }

    func testSuperclassWalkSkipsWrapperSubclassesAndViewsAndCachesResult() {
        let tracker = MPAutoScreenTracker()
        let cordovaVC = ViewController()
        let capacitorVC = CustomCapacitorBridgeViewController()
        let flutterVC = CustomFlutterViewController()
        let rctVC = CustomRCTRootViewController()
        let mauiVC = Microsoft_Maui_Platform_PageViewController()
        let mauiChildVC = CustomMauiPageController()
        let xamarinVC = Xamarin_Forms_Platform_iOS_PageRenderer()
        let xamarinChildVC = CustomXamarinPageController()
        let wrapperViewHost = WrapperViewHostController()
        _ = wrapperViewHost.view

        let wrappers: [UIViewController] = [
            cordovaVC, capacitorVC, flutterVC, rctVC,
            mauiVC, mauiChildVC, xamarinVC, xamarinChildVC,
            wrapperViewHost
        ]
        for vc in wrappers {
            XCTAssertTrue(tracker.shouldSkipController(vc), "Expected wrapper \(type(of: vc)) to be skipped")
            XCTAssertTrue(tracker.shouldSkipController(vc), "Expected cached wrapper \(type(of: vc)) to stay skipped")
        }

        // Bare renderer class names without MAUI/Xamarin prefixes remain tracked.
        for partnerVC in [PageRenderer(), NavigationRenderer(), TabbedRenderer()] as [UIViewController] {
            XCTAssertFalse(tracker.shouldSkipController(partnerVC), "Expected \(type(of: partnerVC)) to remain tracked")
        }
    }

    func testRCTFabricModalHostViewControllerIsSkippedAsWrapper() {
        let tracker = MPAutoScreenTracker()
        let modalHost = RCTFabricModalHostViewController()
        let modalHostSubclass = CustomRCTFabricModalHostViewController()

        XCTAssertTrue(tracker.shouldSkipController(modalHost))
        XCTAssertTrue(tracker.shouldSkipController(modalHostSubclass))
        XCTAssertTrue(tracker.shouldSkipController(modalHostSubclass))
    }

    func testWrapperHostWithFullBoundsNativeChildDoesNotEmitScreen() {
        let hosts: [UIViewController] = [
            CustomRCTRootViewController(),
            CustomFlutterViewController(),
            ViewController(),
            Microsoft_Maui_Platform_PageViewController()
        ]
        for host in hosts {
            let tracker = MPAutoScreenTracker()
            var emitted: [String] = []
            tracker.configureCallbacks(emit: { name, _, completion in
                emitted.append(name)
                completion(true)
            })
            tracker.setEnabled(true, installSwizzles: false)

            let window = makeTestWindow(rootViewController: host)
            defer { teardownWindow(window) }
            host.view.frame = window.bounds

            let nativeChild = SamplePartnerHomeViewController()
            host.addChild(nativeChild)
            nativeChild.view.frame = host.view.bounds
            host.view.addSubview(nativeChild.view)
            nativeChild.didMove(toParent: host)

            tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
            XCTAssertEqual(
                emitted,
                [],
                "Wrapper host \(type(of: host)) must end resolution with nil instead of descending into child"
            )
        }
    }

    func testPartnerClassesWithShortSDKPrefixesRemainTracked() {
        let tracker = MPAutoScreenTracker()
        let partnerControllers: [UIViewController] = [
            SPCartViewController(),
            OTOrderSummaryViewController(),
            QCSettingsViewController(),
            BTCheckoutViewController(),
            A0ProfileViewController(),
            PayPalCheckoutViewController(),
            OrderPaymentSheetViewController(),
            STPPaymentStatusViewController()
        ]
        for vc in partnerControllers {
            XCTAssertFalse(
                tracker.shouldSkipController(vc),
                "Partner controller \(type(of: vc)) must not be skipped by short prefix or substring"
            )
            XCTAssertFalse(
                MPScreenViewIdManager.isOverlayViewController(vc),
                "Partner controller \(type(of: vc)) must not be classified as SDK overlay"
            )
        }
    }

    func testConsentSignInAndPaymentSDKInterstitialsPreservePriorScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let interstitials: [UIViewController] = [
            Stripe.STPPaymentOptionsViewController(),
            StripePayments.STPBankSelectionViewController(),
            StripePaymentsUI.STPAddCardViewController(),
            STDSChallengeResponseViewController(),
            STDSProgressViewController(),
            SFSafariViewController(),
            SFAuthenticationViewController(),
            PayPalCheckout.NativeCheckoutViewController(),
            PayPalWebPayments.PayPalWebCheckoutViewController(),
            PayPalNativePayments.PayPalNativeCheckoutViewController(),
            PayPalPayments.PayPalCheckoutViewController(),
            OTPublishersHeadlessSDK.BannerViewController(),
            UsercentricsUI.UsercentricsBannerViewController(),
            ConsentViewController.SPMessageViewController(),
            Didomi.ConsentNoticeViewController(),
            QuantcastChoice.QCCMPViewController(),
            Auth0.WebAuthViewController(),
            BraintreeDropIn.DropInSheetViewController(),
            BTDropInController(),
            CustomBTDropInChildController(),
            Adyen.DropInComponentViewController(),
            AdyenDropIn.DropInViewController(),
            AdyenComponents.CardComponentViewController(),
            KlarnaMobileSDK.KlarnaCheckoutViewController()
        ]
        for vc in interstitials {
            XCTAssertTrue(
                MPScreenViewIdManager.isOverlayViewController(vc),
                "Expected \(type(of: vc)) to be classified as SDK interstitial overlay"
            )
            XCTAssertTrue(
                tracker.shouldSkipController(vc),
                "Expected \(type(of: vc)) to be skipped"
            )
        }

        // Presenting and dismissing a consent SDK interstitial preserves the prior screen and its screen_view_id.
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.view.frame = window.bounds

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
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        let consentBanner = OTPublishersHeadlessSDK.BannerViewController()
        consentBanner.modalPresentationStyle = .fullScreen
        consentBanner.view.frame = window.bounds
        window.addSubview(consentBanner.view)
        home.stubbedPresentedController = consentBanner
        consentBanner.stubbedPresenting = home
        tracker.handleViewDidAppear(consentBanner)
        drainMainQueue(description: "consent interstitial appear")
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let liveDuringInterstitial = MPScreenViewIdManager.resolveFromRoot(
            home,
            scene: window.windowScene,
            autoTrackingEnabled: true
        )
        XCTAssertTrue(liveDuringInterstitial.isOverlay)
        XCTAssertTrue(liveDuringInterstitial.controller === home)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: liveDuringInterstitial), firstId)

        home.stubbedPresentedController = nil
        consentBanner.stubbedPresenting = nil
        consentBanner.view.removeFromSuperview()
        consentBanner.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(consentBanner)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "return after consent interstitial dismiss")

        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: homeSnapshot), firstId)
    }

    func testCordovaInAppBrowserIsSkippedAndPreservesPriorScreenOnDismiss() {
        let tracker = MPAutoScreenTracker()
        let browser = CDVWKInAppBrowserViewController()
        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(browser))
        XCTAssertTrue(
            MPScreenViewIdManager.isOverlayViewController(
                browser,
                includeExpandedSDKInterstitials: false
            )
        )
        XCTAssertTrue(tracker.shouldSkipController(browser))

        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer { teardownWindow(window) }
        home.view.frame = window.bounds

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
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let firstId = emitted.first?.1
        XCTAssertNotNil(firstId)

        browser.modalPresentationStyle = .fullScreen
        browser.view.frame = window.bounds
        window.addSubview(browser.view)
        home.stubbedPresentedController = browser
        browser.stubbedPresenting = home
        tracker.handleViewDidAppear(browser)
        drainMainQueue(description: "cordova in-app browser appear")
        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        let liveDuringBrowser = MPScreenViewIdManager.resolveFromRoot(
            home,
            scene: window.windowScene,
            autoTrackingEnabled: true
        )
        XCTAssertTrue(liveDuringBrowser.isOverlay)
        XCTAssertTrue(liveDuringBrowser.controller === home)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: liveDuringBrowser), firstId)
        let manualDuringBrowser = MPScreenViewIdManager.resolveFromRoot(
            home,
            scene: window.windowScene,
            autoTrackingEnabled: false
        )
        XCTAssertTrue(manualDuringBrowser.isOverlay)
        XCTAssertTrue(manualDuringBrowser.controller === home)
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: manualDuringBrowser), firstId)

        home.stubbedPresentedController = nil
        browser.stubbedPresenting = nil
        browser.view.removeFromSuperview()
        browser.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(browser)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "return after cordova in-app browser dismiss")

        let liveAfterDismiss = MPScreenViewIdManager.resolveFromRoot(
            home,
            scene: window.windowScene,
            autoTrackingEnabled: true
        )
        XCTAssertFalse(liveAfterDismiss.isOverlay)
        XCTAssertTrue(liveAfterDismiss.controller === home)
        XCTAssertEqual(emitted.map(\.0), ["SamplePresentingViewController"])
        XCTAssertEqual(idManager.currentScreenViewId(snapshot: liveAfterDismiss), firstId)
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

    @available(iOS 13.0, tvOS 13.0, *)
    func testResetWorkspaceStatePreservesSwiftUIClaimWhileClearingWrapperRoute() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: SampleSwiftUIRootView())
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emittedNames: [String] = []
        var emittedSections: [String?] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emittedNames.append(name)
            emittedSections.append(attrs["section"] as? String)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home",
            attributes: ["section": "main"],
            controller: host,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emittedNames, [])

        tracker.resetWorkspaceState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emittedNames, ["Home"])
        XCTAssertEqual(emittedSections, ["main"])

        // Wrapper routes stored before a workspace reset must still be cleared and not replayed.
        let wrapperHost = FlutterViewController()
        let wrapperWindow = makeTestWindow(rootViewController: wrapperHost)
        defer { teardownWindow(wrapperWindow) }

        var wrapperEmitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.reportWrapperRoute(
            name: "/workspace-a",
            routeKey: "/a/1",
            attributes: ["workspace": "A"],
            controller: wrapperHost,
            scene: wrapperWindow.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/workspace-a"])

        tracker.resetWorkspaceState()
        tracker.evaluateVisibleScreenNow(root: wrapperHost, scene: wrapperWindow.windowScene)
        XCTAssertEqual(wrapperEmitted, ["/workspace-a"])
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

    private struct EmittedAutoScreenRecord {
        let name: String
        let isAuto: Bool
        let mintedId: String?
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testClaimedHostWithTabViewDoesNotLogOnNoTrackTabAndRestoresOnSwitchAway() {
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

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    outerHost,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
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
        XCTAssertTrue(emitted.isEmpty)
        let beforeNoTrackId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        // Switch to tab 2 marked .mpNoTrack; nothing should log on that tab even across settles.
        tabBar.selectedIndex = 1
        tabBar.view.setNeedsLayout()
        tabBar.view.layoutIfNeeded()
        tab2.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.setNoTrack(true, for: tab2)
        tracker.handleViewDidAppear(tab2)
        drainMainQueue(description: "tab2 noTrack appear")
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activate on noTrack tab")
        }
        XCTAssertTrue(emitted.isEmpty)

        // Switching away from the .mpNoTrack tab restores the host's claimed name once with a fresh ID,
        // even while the inactive tab keeps its opt-out mark.
        tabBar.selectedIndex = 0
        tabBar.view.setNeedsLayout()
        tabBar.view.layoutIfNeeded()
        if tab1.view.window == nil {
            tab1.view.frame = tabBar.view.bounds
            tabBar.view.addSubview(tab1.view)
        }
        tab1.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(tab1)
        drainMainQueue(description: "switch back to tracked tab1")
        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        let restoredId = emitted.last?.mintedId
        XCTAssertNotNil(restoredId)
        XCTAssertNotEqual(restoredId, beforeNoTrackId)

        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["Main"])
        tracker.setNoTrack(false, for: tab2)
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testClaimedHostWithNavigationStackDoesNotLogOnNoTrackPageAndRestoresOnPop() {
        let tracker = MPAutoScreenTracker()
        let outerHost = UIHostingController(rootView: AnyView(Text("Main")))
        let rootPage = SamplePartnerHomeViewController()
        let noTrackPage = SamplePartnerDetailViewController()
        let nav = UINavigationController(rootViewController: rootPage)
        let window = makeTestWindow(rootViewController: outerHost)
        defer { teardownWindow(window) }

        outerHost.addChild(nav)
        nav.view.frame = outerHost.view.bounds
        outerHost.view.addSubview(nav.view)
        nav.didMove(toParent: outerHost)
        nav.view.layoutIfNeeded()
        rootPage.view.layoutIfNeeded()
        window.layoutIfNeeded()

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    outerHost,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-main-nav",
            controller: outerHost,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
        let beforeNoTrackId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        // Push a NavigationStack page already marked .mpNoTrack before it enters the window
        // (exercising appearance-time claim suspension); nothing should log while it is on top.
        tracker.setNoTrack(true, for: noTrackPage)
        nav.pushViewController(noTrackPage, animated: false)
        nav.view.layoutIfNeeded()
        noTrackPage.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(noTrackPage)
        drainMainQueue(description: "nav noTrack page push")
        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(
                Notification(name: UIScene.didActivateNotification, object: scene)
            )
            drainMainQueue(description: "scene activate on nav noTrack page")
        }
        XCTAssertTrue(emitted.isEmpty)

        // Popping the .mpNoTrack page restores the host's claimed name once with a fresh ID.
        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        rootPage.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.setNoTrack(false, for: noTrackPage)
        tracker.handleViewDidAppear(rootPage)
        drainMainQueue(description: "nav pop back to rootPage")
        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        let restoredId = emitted.last?.mintedId
        XCTAssertNotNil(restoredId)
        XCTAssertNotEqual(restoredId, beforeNoTrackId)

        tracker.evaluateVisibleScreenNow(root: outerHost, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["Main"])
    }

    func testSiblingNoTrackPageDoesNotSaveOrRestoreCoveredPageClaim() {
        let tracker = MPAutoScreenTracker()
        let pageA = SamplePartnerHomeViewController()
        let pageB = SamplePartnerDetailViewController()
        let nav = UINavigationController(rootViewController: pageA)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }

        nav.view.layoutIfNeeded()
        pageA.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [(name: String, isAuto: Bool)] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, (attrs["is_auto_page_view"] as? String) == "true"))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "PageA",
            claimId: "claim-page-a",
            controller: pageA,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        // Push a sibling page marked .mpNoTrack; it must clear active state without suspending PageA's claim.
        nav.pushViewController(pageB, animated: false)
        nav.view.layoutIfNeeded()
        pageB.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.setNoTrack(true, for: pageB)
        tracker.handleViewDidAppear(pageB)
        drainMainQueue(description: "sibling noTrack page push")
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        // Returning to pageA must not restore a saved "PageA" claim from the sibling push.
        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        pageA.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.setNoTrack(false, for: pageB)
        tracker.handleViewDidAppear(pageA)
        drainMainQueue(description: "pop sibling noTrack page back to pageA")
        XCTAssertEqual(emitted.map(\.name), ["SamplePartnerHomeViewController"])
        XCTAssertEqual(emitted.last?.isAuto, true)
    }

    func testSuspendedClaimUnderOpaqueFullScreenSDKOverlayWaitsForDismissAndLogsOnce() {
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
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Cart",
            claimId: "claim-cart-opaque",
            controller: home,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "cart claim commit")
        XCTAssertTrue(emitted.isEmpty)
        let beforeSuspendId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        // Suspend claim, then cover the host with an opaque .overFullScreen SDK overlay.
        tracker.setNoTrack(true, for: home)
        let overlay = OTPublishersHeadlessSDK.BannerViewController()
        overlay.modalPresentationStyle = .overFullScreen
        overlay.view.frame = window.bounds
        overlay.view.backgroundColor = .white
        window.addSubview(overlay.view)
        home.stubbedPresentedController = overlay
        overlay.stubbedPresenting = home

        // Removing .mpNoTrack while the opaque SDK overlay covers the host must not log anything.
        tracker.setNoTrack(false, for: home)
        drainMainQueue(description: "noTrack removed under opaque overlay")
        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        // Dismiss the opaque overlay: the claimed name restores once and subsequent settles dedupe.
        home.stubbedPresentedController = nil
        overlay.stubbedPresenting = nil
        overlay.view.removeFromSuperview()
        overlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(overlay)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "opaque overlay dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Cart"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        let restoredId = emitted.last?.mintedId
        XCTAssertNotNil(restoredId)
        XCTAssertNotEqual(restoredId, beforeSuspendId)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "post-dismiss follow-up settle")
        XCTAssertEqual(emitted.map(\.name), ["Cart"])
    }

    func testSuspendedClaimUnderTranslucentSDKOverlaySheetRestoresClaimedNameOnce() {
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
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Cart",
            claimId: "claim-cart-translucent",
            controller: home,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "cart claim commit")
        XCTAssertTrue(emitted.isEmpty)
        let beforeSuspendId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        // Suspend claim, then present a translucent SDK overlay sheet over the host.
        tracker.setNoTrack(true, for: home)
        let overlaySheet = OTPublishersHeadlessSDK.BannerViewController()
        #if !os(tvOS)
        overlaySheet.modalPresentationStyle = .pageSheet
        #else
        overlaySheet.modalPresentationStyle = .overFullScreen
        #endif
        overlaySheet.view.frame = window.bounds
        overlaySheet.view.backgroundColor = .clear
        window.addSubview(overlaySheet.view)
        home.stubbedPresentedController = overlaySheet
        overlaySheet.stubbedPresenting = home

        // Removing .mpNoTrack while the translucent overlay sheet is up restores the claimed name once.
        tracker.setNoTrack(false, for: home)
        drainMainQueue(description: "noTrack removed under translucent overlay sheet")
        XCTAssertEqual(emitted.map(\.name), ["Cart"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        let restoredId = emitted.last?.mintedId
        XCTAssertNotNil(restoredId)
        XCTAssertNotEqual(restoredId, beforeSuspendId)

        // Follow-up settle while open and after dismissal must not log a second time.
        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        home.stubbedPresentedController = nil
        overlaySheet.stubbedPresenting = nil
        overlaySheet.view.removeFromSuperview()
        overlaySheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(overlaySheet)
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "translucent overlay sheet dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Cart"])
    }

    func testNoTrackAddedAndRemovedOnClaimHostRestoresClaimedNameOnceWithFreshId() {
        let tracker = MPAutoScreenTracker()
        let detail = SamplePartnerDetailViewController()
        let window = makeTestWindow(rootViewController: detail)
        defer { teardownWindow(window) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    detail,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "CustomDetail",
            claimId: "claim-custom-detail",
            controller: detail,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: detail, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)
        let beforeNoTrackId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)

        tracker.setNoTrack(true, for: detail)
        tracker.handleViewDidAppear(detail)
        tracker.evaluateVisibleScreenNow(root: detail, scene: window.windowScene)
        drainMainQueue(description: "claim host opted out")
        XCTAssertTrue(emitted.isEmpty)

        tracker.setNoTrack(false, for: detail)
        drainMainQueue(description: "claim host opt-out removed")
        XCTAssertEqual(emitted.map(\.name), ["CustomDetail"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        let restoredId = emitted.last?.mintedId
        XCTAssertNotNil(restoredId)
        XCTAssertNotEqual(restoredId, beforeNoTrackId)

        tracker.evaluateVisibleScreenNow(root: detail, scene: window.windowScene)
        tracker.handleViewDidAppear(detail)
        drainMainQueue(description: "claim host follow-up settle")
        XCTAssertEqual(emitted.map(\.name), ["CustomDetail"])
    }

    func testSuspendedClaimRestoresWithNarrowOptedOutSplitColumn() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebar = SamplePartnerHomeViewController()
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        split.view.layoutIfNeeded()
        let splitSize = split.view.bounds.size
        if sidebar.parent == nil { split.addChild(sidebar) }
        if detail.parent == nil { split.addChild(detail) }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        if sidebar.view.window == nil { split.view.addSubview(sidebar.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.setNoTrack(true, for: sidebar)
        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-split-main",
            controller: host,
            scene: window.windowScene
        )

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-split-sheet",
            controller: sheet,
            scene: window.windowScene
        )

        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "split sheet dismissed")

        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        tracker.setNoTrack(false, for: sidebar)
    }

    #if !os(tvOS)
    func testSuspendedClaimRestoresWithSingleOptedOutPageInTwoPageSpread() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let pageVC = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: UIPageViewController.SpineLocation.mid.rawValue]
        )
        pageVC.isDoubleSided = true
        let leftPage = SamplePartnerHomeViewController()
        let rightPage = SamplePartnerDetailViewController()
        pageVC.setViewControllers([leftPage, rightPage], direction: .forward, animated: false)
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(pageVC)
        pageVC.view.frame = host.view.bounds
        host.view.addSubview(pageVC.view)
        pageVC.didMove(toParent: host)
        pageVC.view.layoutIfNeeded()
        let pageSize = pageVC.view.bounds.size
        leftPage.view.frame = CGRect(x: 0, y: 0, width: pageSize.width * 0.5, height: pageSize.height)
        rightPage.view.frame = CGRect(
            x: pageSize.width * 0.5,
            y: 0,
            width: pageSize.width * 0.5,
            height: pageSize.height
        )
        if leftPage.view.window == nil { pageVC.view.addSubview(leftPage.view) }
        if rightPage.view.window == nil { pageVC.view.addSubview(rightPage.view) }
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.setNoTrack(true, for: leftPage)
        tracker.claimSwiftUIScreen(
            name: "Reader",
            claimId: "claim-page-main",
            controller: host,
            scene: window.windowScene
        )

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-page-sheet",
            controller: sheet,
            scene: window.windowScene
        )

        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "page spread sheet dismissed")

        XCTAssertEqual(emitted.map(\.name), ["Reader"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        tracker.setNoTrack(false, for: leftPage)
    }
    #endif

    func testOptOutAddedAndRemovedOnNavigationHostLogsFreshVisitForLoggedChild() {
        let tracker = MPAutoScreenTracker()
        let rootPage = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: rootPage)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }

        nav.view.layoutIfNeeded()
        rootPage.view.layoutIfNeeded()
        window.layoutIfNeeded()

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    nav,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["SamplePartnerHomeViewController"])
        let firstId = emitted.last?.mintedId
        XCTAssertNotNil(firstId)

        // Opting out the navigation host clears its logged child so removing opt-out logs a fresh visit.
        tracker.setNoTrack(true, for: nav)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1)

        tracker.setNoTrack(false, for: nav)
        drainMainQueue(description: "nav host opt-out removed")
        XCTAssertEqual(
            emitted.map(\.name),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        let secondId = emitted.last?.mintedId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstId)
    }

    func testManualScreenEventOnExpandedSDKControllerMintsAndCorrelatesIdWhenAutoTrackingDisabled() {
        let didomiVC = Didomi.ConsentNoticeViewController()
        let window = makeTestWindow(rootViewController: didomiVC)
        defer { teardownWindow(window) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: false,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    didomiVC,
                    scene: window.windowScene,
                    autoTrackingEnabled: false
                )
            }
        )

        let manualSnapshot = MPScreenViewIdManager.snapshot(
            for: didomiVC,
            scene: window.windowScene,
            autoTrackingEnabled: false
        )
        XCTAssertFalse(manualSnapshot.isOverlay)

        let mintedId = idManager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: manualSnapshot
        )
        XCTAssertNotNil(mintedId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), mintedId)
    }

    func testSuspendedClaimDoesNotRestoreBehindWindowCoveringNoTrackModalFromNarrowSplitColumn() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebar = SamplePresentingViewController()
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        split.view.layoutIfNeeded()
        let splitSize = split.view.bounds.size
        if sidebar.parent == nil { split.addChild(sidebar) }
        if detail.parent == nil { split.addChild(detail) }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        if sidebar.view.window == nil { split.view.addSubview(sidebar.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        window.layoutIfNeeded()
        XCTAssertNotNil(sidebar.view.window)
        XCTAssertLessThan(sidebar.view.frame.width, split.view.bounds.width * 0.5)

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-split-modal-main",
            controller: host,
            scene: window.windowScene
        )

        func presentAndDismissSheet(claimId: String, description: String) {
            let sheet = SampleDismissableSheetController()
            sheet.view.frame = window.bounds
            window.addSubview(sheet.view)
            host.stubbedPresentedController = sheet
            sheet.stubbedPresenting = host
            tracker.claimSwiftUIScreen(
                name: "Sheet",
                claimId: claimId,
                controller: sheet,
                scene: window.windowScene
            )
            host.stubbedPresentedController = nil
            sheet.stubbedPresenting = nil
            sheet.view.removeFromSuperview()
            sheet.stubbedIsBeingDismissed = true
            tracker.handleViewDidDisappear(sheet)
            drainMainQueue(description: description)
        }

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        sidebar.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = sidebar

        // Same covering overlay without opt-out is nonblocking and allows restoration.
        presentAndDismissSheet(
            claimId: "claim-split-modal-sheet-1",
            description: "split sheet dismissed with non-opted-out covering overlay"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main"])

        // Same covering overlay with opt-out placed behind the host does not veto restoration.
        tracker.setNoTrack(true, for: coveringOverlay)
        window.sendSubviewToBack(coveringOverlay.view)
        presentAndDismissSheet(
            claimId: "claim-split-modal-sheet-2",
            description: "split sheet dismissed with opted-out overlay behind host"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])

        // Same covering overlay with opt-out brought in front vetoes restoration.
        window.bringSubviewToFront(coveringOverlay.view)
        presentAndDismissSheet(
            claimId: "claim-split-modal-sheet-3",
            description: "split sheet dismissed behind opted-out covering overlay"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])

        sidebar.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "narrow-column covering overlay dismissed")

        XCTAssertEqual(emitted.map(\.name), ["Main", "Main", "Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)
    }

    func testDetailColumnClaimDoesNotRestoreBehindSidebarCoveringNoTrackOverlay() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebar = SamplePresentingViewController()
        let detail = SamplePresentingViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        let splitSize = split.view.bounds.size
        if sidebar.parent == nil { split.addChild(sidebar) }
        if detail.parent == nil { split.addChild(detail) }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        if sidebar.view.window == nil { split.view.addSubview(sidebar.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Detail",
            claimId: "claim-detail-owner",
            controller: detail,
            scene: window.windowScene
        )

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        detail.stubbedPresentedController = sheet
        sheet.stubbedPresenting = detail
        tracker.claimSwiftUIScreen(
            name: "DetailSheet",
            claimId: "claim-detail-sheet",
            controller: sheet,
            scene: window.windowScene
        )

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        sidebar.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = sidebar
        tracker.setNoTrack(true, for: coveringOverlay)

        detail.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "detail sheet dismissed behind sidebar covering overlay")

        XCTAssertTrue(emitted.isEmpty)

        sidebar.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "sidebar covering overlay dismissed")

        XCTAssertEqual(emitted.map(\.name), ["Detail"])
    }

    func testNarrowColumnNonblockingOverlayChainToCoveringNoTrackOverlayBlocksRestoration() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebar = SamplePresentingViewController()
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        let splitSize = split.view.bounds.size
        if sidebar.parent == nil { split.addChild(sidebar) }
        if detail.parent == nil { split.addChild(detail) }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        if sidebar.view.window == nil { split.view.addSubview(sidebar.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-chain-main",
            controller: host,
            scene: window.windowScene
        )

        let firstOverlay = RoktOverlayDismissableController()
        firstOverlay.modalPresentationStyle = .custom
        firstOverlay.view.frame = window.bounds
        window.addSubview(firstOverlay.view)
        sidebar.stubbedPresentedController = firstOverlay
        firstOverlay.stubbedPresenting = sidebar

        let firstSheet = SampleDismissableSheetController()
        firstSheet.view.frame = window.bounds
        window.addSubview(firstSheet.view)
        host.stubbedPresentedController = firstSheet
        firstSheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet1",
            claimId: "claim-chain-sheet-1",
            controller: firstSheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        firstSheet.stubbedPresenting = nil
        firstSheet.view.removeFromSuperview()
        firstSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(firstSheet)
        drainMainQueue(description: "nonblocking overlay with no successor allows restoration")
        XCTAssertEqual(emitted.map(\.name), ["Main"])

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        firstOverlay.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = firstOverlay
        tracker.setNoTrack(true, for: coveringOverlay)

        let secondSheet = SampleDismissableSheetController()
        secondSheet.view.frame = window.bounds
        window.addSubview(secondSheet.view)
        host.stubbedPresentedController = secondSheet
        secondSheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet2",
            claimId: "claim-chain-sheet-2",
            controller: secondSheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        secondSheet.stubbedPresenting = nil
        secondSheet.view.removeFromSuperview()
        secondSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(secondSheet)
        drainMainQueue(description: "covering opted-out successor vetoes restoration")
        XCTAssertEqual(emitted.map(\.name), ["Main"])

        firstOverlay.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "covering opted-out successor dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])
    }

    func testOptedOutAndHiddenNarrowNavigationColumnTopChildCoveringModalBlocksRestoration() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebarRoot = SamplePresentingViewController()
        let sidebarNav = SampleDismissableNavController(rootViewController: sidebarRoot)
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebarNav, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        let splitSize = split.view.bounds.size
        if sidebarNav.parent == nil { split.addChild(sidebarNav) }
        if detail.parent == nil { split.addChild(detail) }
        sidebarNav.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        if sidebarNav.view.window == nil { split.view.addSubview(sidebarNav.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        sidebarNav.view.layoutIfNeeded()
        sidebarRoot.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-nav-col-main",
            controller: host,
            scene: window.windowScene
        )

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        sidebarRoot.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = sidebarRoot
        tracker.setNoTrack(true, for: coveringOverlay)

        // Opted-out narrow navigation column whose top child owns the covering overlay.
        tracker.setNoTrack(true, for: sidebarNav)
        let firstSheet = SampleDismissableSheetController()
        firstSheet.view.frame = window.bounds
        window.addSubview(firstSheet.view)
        host.stubbedPresentedController = firstSheet
        firstSheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet1",
            claimId: "claim-nav-col-sheet-1",
            controller: firstSheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        firstSheet.stubbedPresenting = nil
        firstSheet.view.removeFromSuperview()
        firstSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(firstSheet)
        drainMainQueue(description: "sheet dismissed behind opted-out nav column top-child overlay")
        XCTAssertTrue(emitted.isEmpty)

        // Hidden narrow navigation column whose top child owns the covering overlay.
        tracker.setNoTrack(false, for: sidebarNav)
        sidebarNav.view.isHidden = true
        let secondSheet = SampleDismissableSheetController()
        secondSheet.view.frame = window.bounds
        window.addSubview(secondSheet.view)
        host.stubbedPresentedController = secondSheet
        secondSheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet2",
            claimId: "claim-nav-col-sheet-2",
            controller: secondSheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        secondSheet.stubbedPresenting = nil
        secondSheet.view.removeFromSuperview()
        secondSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(secondSheet)
        drainMainQueue(description: "sheet dismissed behind hidden nav column top-child overlay")
        XCTAssertTrue(emitted.isEmpty)

        sidebarRoot.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        sidebarNav.view.isHidden = false
        drainMainQueue(description: "nav column top-child covering overlay dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Main"])
    }

    #if !os(tvOS)
    func testTwoPageSpreadBlocksCoveringNoTrackPresentationWhileAllowingBareHalfWidthOptOut() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let pageVC = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: UIPageViewController.SpineLocation.mid.rawValue]
        )
        pageVC.isDoubleSided = true
        let leftPage = SamplePresentingViewController()
        let rightPage = SamplePartnerDetailViewController()
        pageVC.setViewControllers([leftPage, rightPage], direction: .forward, animated: false)
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(pageVC)
        pageVC.view.frame = host.view.bounds
        host.view.addSubview(pageVC.view)
        pageVC.didMove(toParent: host)
        pageVC.view.layoutIfNeeded()
        let pageSize = pageVC.view.bounds.size
        leftPage.view.frame = CGRect(x: 0, y: 0, width: pageSize.width * 0.5, height: pageSize.height)
        rightPage.view.frame = CGRect(
            x: pageSize.width * 0.5,
            y: 0,
            width: pageSize.width * 0.5,
            height: pageSize.height
        )
        if leftPage.view.window == nil { pageVC.view.addSubview(leftPage.view) }
        if rightPage.view.window == nil { pageVC.view.addSubview(rightPage.view) }
        window.layoutIfNeeded()
        XCTAssertNotNil(leftPage.view.window)
        XCTAssertNotNil(rightPage.view.window)
        XCTAssertLessThanOrEqual(leftPage.view.frame.width, pageVC.view.bounds.width * 0.55)

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Reader",
            claimId: "claim-spread-modal-main",
            controller: host,
            scene: window.windowScene
        )

        func presentAndDismissSheet(claimId: String, description: String) {
            let sheet = SampleDismissableSheetController()
            sheet.view.frame = window.bounds
            window.addSubview(sheet.view)
            host.stubbedPresentedController = sheet
            sheet.stubbedPresenting = host
            tracker.claimSwiftUIScreen(
                name: "Sheet",
                claimId: claimId,
                controller: sheet,
                scene: window.windowScene
            )
            host.stubbedPresentedController = nil
            sheet.stubbedPresenting = nil
            sheet.view.removeFromSuperview()
            sheet.stubbedIsBeingDismissed = true
            tracker.handleViewDidDisappear(sheet)
            drainMainQueue(description: description)
        }

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        leftPage.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = leftPage

        // Same covering overlay without opt-out marker permits restoration.
        presentAndDismissSheet(
            claimId: "claim-spread-modal-sheet-0",
            description: "spread sheet dismissed with non-opted-out covering overlay"
        )
        XCTAssertEqual(emitted.map(\.name), ["Reader"])

        // Same covering overlay with opt-out marker vetoes restoration.
        tracker.setNoTrack(true, for: coveringOverlay)
        presentAndDismissSheet(
            claimId: "claim-spread-modal-sheet-1",
            description: "spread sheet dismissed behind opted-out covering overlay"
        )
        XCTAssertEqual(emitted.map(\.name), ["Reader"])

        leftPage.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "half-page covering overlay dismissed")

        XCTAssertEqual(emitted.map(\.name), ["Reader", "Reader"])
        XCTAssertEqual(emitted.last?.isAuto, false)

        tracker.setNoTrack(true, for: leftPage)
        presentAndDismissSheet(
            claimId: "claim-spread-modal-sheet-2",
            description: "spread sheet dismissed with bare opted-out half page"
        )

        XCTAssertEqual(emitted.map(\.name), ["Reader", "Reader", "Reader"])
        XCTAssertEqual(emitted.last?.isAuto, false)
        tracker.setNoTrack(false, for: leftPage)
    }

    func testTwoPageSpreadHiddenPageNavigationChildCoveringModalBlocksRestoration() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let pageVC = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: UIPageViewController.SpineLocation.mid.rawValue]
        )
        pageVC.isDoubleSided = true
        let leftRoot = SamplePresentingViewController()
        let leftNav = SampleDismissableNavController(rootViewController: leftRoot)
        let rightPage = SamplePartnerDetailViewController()
        pageVC.setViewControllers([leftNav, rightPage], direction: .forward, animated: false)
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(pageVC)
        pageVC.view.frame = host.view.bounds
        host.view.addSubview(pageVC.view)
        pageVC.didMove(toParent: host)
        pageVC.view.layoutIfNeeded()
        let pageSize = pageVC.view.bounds.size
        leftNav.view.frame = CGRect(x: 0, y: 0, width: pageSize.width * 0.5, height: pageSize.height)
        rightPage.view.frame = CGRect(
            x: pageSize.width * 0.5,
            y: 0,
            width: pageSize.width * 0.5,
            height: pageSize.height
        )
        if leftNav.view.window == nil { pageVC.view.addSubview(leftNav.view) }
        if rightPage.view.window == nil { pageVC.view.addSubview(rightPage.view) }
        leftNav.view.layoutIfNeeded()
        leftRoot.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Reader",
            claimId: "claim-hidden-page-main",
            controller: host,
            scene: window.windowScene
        )

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        leftRoot.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = leftRoot
        tracker.setNoTrack(true, for: coveringOverlay)
        leftNav.view.isHidden = true

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-hidden-page-sheet",
            controller: sheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "sheet dismissed behind hidden page nav-child covering overlay")
        XCTAssertTrue(emitted.isEmpty)

        leftRoot.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        leftNav.view.isHidden = false
        drainMainQueue(description: "hidden page nav-child covering overlay dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Reader"])
    }
    #endif

    func testDetachedNavigationHostOptOutToggleEmitsFreshVisitOnReattach() {
        let tracker = MPAutoScreenTracker()
        let rootPage = SamplePartnerHomeViewController()
        let nav = UINavigationController(rootViewController: rootPage)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        XCTAssertNotNil(window.windowScene)

        nav.view.layoutIfNeeded()
        rootPage.view.layoutIfNeeded()
        window.layoutIfNeeded()

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    nav,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        var emitted: [EmittedAutoScreenRecord] = []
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
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["SamplePartnerHomeViewController"])
        let firstId = emitted.last?.mintedId
        XCTAssertNotNil(firstId)

        window.rootViewController = nil
        nav.view.removeFromSuperview()
        XCTAssertNil(nav.viewIfLoaded?.window)

        tracker.setNoTrack(true, for: nav)
        tracker.setNoTrack(false, for: nav)

        window.rootViewController = nav
        nav.view.layoutIfNeeded()
        rootPage.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.handleViewDidAppear(rootPage)
        drainMainQueue(description: "reattached nav host emits fresh visit")

        XCTAssertEqual(
            emitted.map(\.name),
            ["SamplePartnerHomeViewController", "SamplePartnerHomeViewController"]
        )
        let secondId = emitted.last?.mintedId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstId)
    }

    func testSplitSubviewOptedOutModalBelowPanesAllowsRestoreAndAbovePanesVetoes() {
        final class UncollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { false }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = UncollapsedSplitViewController()
        let sidebar = SamplePresentingViewController()
        let detail = SamplePartnerDetailViewController()
        split.viewControllers = [sidebar, detail]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        let splitSize = split.view.bounds.size
        if sidebar.parent == nil { split.addChild(sidebar) }
        if detail.parent == nil { split.addChild(detail) }
        sidebar.view.frame = CGRect(x: 0, y: 0, width: splitSize.width * 0.3, height: splitSize.height)
        sidebar.view.backgroundColor = .white
        detail.view.frame = CGRect(
            x: splitSize.width * 0.3,
            y: 0,
            width: splitSize.width * 0.7,
            height: splitSize.height
        )
        detail.view.backgroundColor = .white
        if sidebar.view.window == nil { split.view.addSubview(sidebar.view) }
        if detail.view.window == nil { split.view.addSubview(detail.view) }
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-split-subview-main",
            controller: host,
            scene: window.windowScene
        )

        func presentAndDismissSheet(claimId: String, description: String) {
            let sheet = SampleDismissableSheetController()
            sheet.view.frame = window.bounds
            window.addSubview(sheet.view)
            host.stubbedPresentedController = sheet
            sheet.stubbedPresenting = host
            tracker.claimSwiftUIScreen(
                name: "Sheet",
                claimId: claimId,
                controller: sheet,
                scene: window.windowScene
            )
            host.stubbedPresentedController = nil
            sheet.stubbedPresenting = nil
            sheet.view.removeFromSuperview()
            sheet.stubbedIsBeingDismissed = true
            tracker.handleViewDidDisappear(sheet)
            drainMainQueue(description: description)
        }

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = split.view.bounds
        split.view.insertSubview(coveringOverlay.view, at: 0)
        sidebar.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = sidebar
        tracker.setNoTrack(true, for: coveringOverlay)

        // Modal inserted behind both opaque split panes must not veto restoration.
        presentAndDismissSheet(
            claimId: "claim-split-subview-sheet-1",
            description: "sheet dismissed with opted-out modal behind both split panes"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main"])

        // Intermediate stacking: modal above detail and below sidebar.
        // With the 30% sidebar onscreen in front, only 70% (< 80%) of the modal is visible,
        // so restoration is still allowed.
        split.view.insertSubview(coveringOverlay.view, aboveSubview: detail.view)
        split.view.bringSubviewToFront(sidebar.view)
        presentAndDismissSheet(
            claimId: "claim-split-subview-sheet-intermediate-full-sidebar",
            description: "sheet dismissed with opted-out modal above detail and below full sidebar"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])

        // Sliding the foreground sidebar until only 1 point remains onscreen leaves > 80%
        // of the modal visible, so restoration must be vetoed.
        let originalSidebarFrame = sidebar.view.frame
        sidebar.view.frame = CGRect(
            x: -originalSidebarFrame.width + 1,
            y: 0,
            width: originalSidebarFrame.width,
            height: originalSidebarFrame.height
        )
        window.layoutIfNeeded()
        presentAndDismissSheet(
            claimId: "claim-split-subview-sheet-intermediate-sliver-sidebar",
            description: "sheet dismissed with opted-out modal above detail and below 1pt sidebar sliver"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])
        sidebar.view.frame = originalSidebarFrame
        window.layoutIfNeeded()

        // Same modal brought above both split panes must veto restoration.
        split.view.bringSubviewToFront(coveringOverlay.view)
        presentAndDismissSheet(
            claimId: "claim-split-subview-sheet-2",
            description: "sheet dismissed with opted-out modal above both split panes"
        )
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main"])

        sidebar.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "split subview modal dismissed")
        XCTAssertEqual(emitted.map(\.name), ["Main", "Main", "Main"])
    }

    func testNavigationHostClaimRestoresWhenTopChildNonblockingOverlayPresentsSmallPopover() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let topChild = SamplePresentingViewController()
        let nav = UINavigationController(rootViewController: topChild)
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(nav)
        nav.view.frame = host.view.bounds
        host.view.addSubview(nav.view)
        nav.didMove(toParent: host)
        nav.view.layoutIfNeeded()
        topChild.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-nav-overlay-popover-main",
            controller: host,
            scene: window.windowScene
        )

        let nonblockingOverlay = RoktOverlayDismissableController()
        nonblockingOverlay.modalPresentationStyle = .custom
        nonblockingOverlay.view.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        window.addSubview(nonblockingOverlay.view)
        topChild.stubbedPresentedController = nonblockingOverlay
        nonblockingOverlay.stubbedPresenting = topChild

        let smallPopover = UIViewController()
        smallPopover.modalPresentationStyle = .custom
        smallPopover.view.frame = CGRect(x: 20, y: 20, width: 100, height: 80)
        window.addSubview(smallPopover.view)
        nonblockingOverlay.stubbedPresentedController = smallPopover

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-nav-overlay-popover-sheet",
            controller: sheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "nav host sheet dismissed with nonblocking overlay popover chain")

        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)

        nonblockingOverlay.stubbedPresentedController = nil
        smallPopover.view.removeFromSuperview()
        topChild.stubbedPresentedController = nil
        nonblockingOverlay.stubbedPresenting = nil
        nonblockingOverlay.view.removeFromSuperview()
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testCollapsedSplitSwiftUISheetReemitsOnNewSessionWhileCoveringHost() {
        final class CollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { true }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let split = CollapsedSplitViewController()
        let mainHost = SamplePresentingViewController()
        let nav = UINavigationController(rootViewController: mainHost)
        split.viewControllers = [nav]
        let window = makeTestWindow(rootViewController: split)
        defer { teardownWindow(window) }

        if nav.parent == nil {
            split.addChild(nav)
        }
        nav.view.frame = split.view.bounds
        if nav.view.superview == nil {
            split.view.addSubview(nav.view)
        }
        nav.didMove(toParent: split)
        split.view.layoutIfNeeded()
        nav.view.layoutIfNeeded()
        mainHost.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [(String, [String: Any])] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            emitted.append((name, attrs))
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-collapsed-split-main",
            controller: mainHost,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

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
        mainHost.stubbedPresentedController = sheet

        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-collapsed-split-sheet",
            attributes: ["sheet_id": "checkout-summary"],
            controller: sheet,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        XCTAssertTrue(emitted.isEmpty)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Sheet"])
        guard let sheetEvent = emitted.first else {
            return
        }
        XCTAssertEqual(sheetEvent.1["sheet_id"] as? String, "checkout-summary")
        XCTAssertNil(sheetEvent.1["is_auto_page_view"])

        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Sheet"])

        mainHost.stubbedPresentedController = nil
        sheet.view.removeFromSuperview()
        tracker.evaluateVisibleScreenNow(root: split, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.0), ["Sheet", "Main"])
        guard let hostEvent = emitted.dropFirst().first else {
            return
        }
        XCTAssertNil(hostEvent.1["is_auto_page_view"])
    }

    func testCollapsedSplitCoveredLeafSuppressesAutoEmissionBehindOptedOutModalChain() {
        final class CollapsedSplitViewController: UISplitViewController {
            var stubbedColumns: [UIViewController] = []
            override var isCollapsed: Bool { true }
            override var viewControllers: [UIViewController] {
                get { stubbedColumns }
                set { stubbedColumns = newValue }
            }
        }
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let split = CollapsedSplitViewController()
        let trackableLeaf = SamplePresentingViewController()
        let nav = UINavigationController(rootViewController: trackableLeaf)
        split.viewControllers = [nav]
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(split)
        split.view.frame = host.view.bounds
        host.view.addSubview(split.view)
        split.didMove(toParent: host)
        if nav.parent == nil {
            split.addChild(nav)
        }
        nav.view.frame = split.view.bounds
        if nav.view.superview == nil {
            split.view.addSubview(nav.view)
        }
        nav.didMove(toParent: split)
        split.view.layoutIfNeeded()
        nav.view.layoutIfNeeded()
        trackableLeaf.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-collapsed-split-covered-leaf-main",
            controller: host,
            scene: window.windowScene
        )

        let nonblockingOverlay = RoktOverlayDismissableController()
        nonblockingOverlay.modalPresentationStyle = .custom
        nonblockingOverlay.view.frame = window.bounds
        window.addSubview(nonblockingOverlay.view)
        trackableLeaf.stubbedPresentedController = nonblockingOverlay
        nonblockingOverlay.stubbedPresenting = trackableLeaf

        let coveringOverlay = RoktOverlayDismissableController()
        coveringOverlay.modalPresentationStyle = .custom
        coveringOverlay.view.frame = window.bounds
        window.addSubview(coveringOverlay.view)
        nonblockingOverlay.stubbedPresentedController = coveringOverlay
        coveringOverlay.stubbedPresenting = nonblockingOverlay
        tracker.setNoTrack(true, for: coveringOverlay)

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-collapsed-split-covered-leaf-sheet",
            controller: sheet,
            scene: window.windowScene
        )
        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "sheet dismissed while collapsed-split leaf is covered by opted-out modal")

        // While the opted-out modal covers the resolved leaf, neither "Main" nor an automatic
        // emission for the underlying trackable leaf may fire.
        XCTAssertTrue(emitted.isEmpty)

        nonblockingOverlay.stubbedPresentedController = nil
        coveringOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(coveringOverlay)
        coveringOverlay.stubbedPresenting = nil
        coveringOverlay.view.removeFromSuperview()
        tracker.setNoTrack(false, for: coveringOverlay)
        drainMainQueue(description: "opted-out modal dismissed above collapsed-split leaf")

        XCTAssertEqual(emitted.map(\.name), ["Main"])
        guard let restoredEvent = emitted.first else {
            return
        }
        XCTAssertFalse(restoredEvent.isAuto)

        trackableLeaf.stubbedPresentedController = nil
        nonblockingOverlay.stubbedPresenting = nil
        nonblockingOverlay.view.removeFromSuperview()
    }

    // MARK: - Wrapper Route SPI & Cordova Flag Observer

    func testWrapperRouteGatedWhenFlagDisabledAndReEmitsOnColdStartEnable() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        struct EmittedWrapperEvent {
            let name: String
            let isAutoPageView: Bool
            let customTab: String?
            let controller: UIViewController?
            let scene: UIWindowScene?
        }
        var emitted: [EmittedWrapperEvent] = []
        tracker.configureWrapperEmitCallback { name, attrs, controller, scene, completion in
            emitted.append(
                EmittedWrapperEvent(
                    name: name,
                    isAutoPageView: (attrs["is_auto_page_view"] as? String) == "true",
                    customTab: attrs["tab"] as? String,
                    controller: controller,
                    scene: scene
                )
            )
            completion(true)
        }

        // Flag is off: route is stored without emitting.
        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home",
            attributes: ["tab": "featured"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertTrue(emitted.isEmpty)

        // Cold-start config flip (false -> true) schedules automatic re-evaluation and emits stored route.
        tracker.setEnabled(true, installSwizzles: false)
        drainMainQueue(description: "cold-start enable schedules initial evaluation")
        drainMainQueue(description: "cold-start enable settle emits stored wrapper route")

        XCTAssertEqual(emitted.map(\.name), ["/home"])
        XCTAssertEqual(emitted.first?.isAutoPageView, true)
        XCTAssertEqual(emitted.first?.customTab, "featured")
        XCTAssertTrue(emitted.first?.controller === host)
        XCTAssertTrue(emitted.first?.scene === window.windowScene)
    }

    func testWrapperRouteRespectsNoTrackOptOutOnHostController() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emittedNames: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emittedNames.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)
        tracker.setNoTrack(true, for: host)

        tracker.reportWrapperRoute(
            name: "/private",
            routeKey: "/private/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertTrue(emittedNames.isEmpty)
    }

    func testWrapperRouteSuppressedWhenManualLatchActiveAndLogsSingleDebugWarning() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains("suppressed wrapper route") {
                debugWarnings.append(message)
            }
        }

        var emittedNames: [String] = []
        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { true })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emittedNames.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        tracker.reportWrapperRoute(
            name: "/product/:id",
            routeKey: "/product/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )

        XCTAssertTrue(emittedNames.isEmpty)
        XCTAssertEqual(debugWarnings.count, 1)
    }

    func testWrapperRouteDeduplicatesByRouteKeyAndScreenNameAndMintsNewScreenViewIdOnRouteKeyChange() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.snapshot(
                    for: host,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        struct EmittedDedupeEvent {
            let name: String
            let isAutoPageView: Bool
            let mintedId: String?
        }
        var emitted: [EmittedDedupeEvent] = []
        tracker.configureWrapperEmitCallback { name, attrs, controller, scene, completion in
            let snapshot = controller.map {
                MPScreenViewIdManager.snapshot(for: $0, scene: scene, autoTrackingEnabled: true)
            }
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append(
                EmittedDedupeEvent(
                    name: name,
                    isAutoPageView: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId
                )
            )
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/product/:id",
            routeKey: "/product/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        // Duplicate (routeKey, screenName) is a no-op and preserves screen_view_id.
        tracker.reportWrapperRoute(
            name: "/product/:id",
            routeKey: "/product/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)
        let firstId = emitted[0].mintedId
        XCTAssertNotNil(firstId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstId)

        // New routeKey with same masked screenName emits a new view and mints a new screen_view_id.
        tracker.reportWrapperRoute(
            name: "/product/:id",
            routeKey: "/product/2",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 2)
        XCTAssertEqual(emitted.map(\.name), ["/product/:id", "/product/:id"])
        XCTAssertEqual(emitted[1].isAutoPageView, true)
        let secondId = emitted[1].mintedId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondId)
    }

    func testWrapperRouteShortBackgroundIsNoOpAndNewSessionReEmitsWithNewScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.snapshot(
                    for: host,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        struct EmittedSessionEvent {
            let name: String
            let mintedId: String?
        }
        var emitted: [EmittedSessionEvent] = []
        tracker.configureWrapperEmitCallback { name, _, controller, scene, completion in
            let snapshot = controller.map {
                MPScreenViewIdManager.snapshot(for: $0, scene: scene, autoTrackingEnabled: true)
            }
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append(EmittedSessionEvent(name: name, mintedId: mintedId))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/checkout",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)
        let firstId = emitted[0].mintedId
        XCTAssertNotNil(firstId)

        // Short background / foreground return without session reset logs nothing and keeps bound id.
        if let scene = window.windowScene {
            tracker.handleSceneDidActivate(Notification(name: UIScene.didActivateNotification, object: scene))
            drainMainQueue(description: "short background scene activate")
        }
        tracker.handleWindowDidBecomeKey(Notification(name: UIWindow.didBecomeKeyNotification, object: window))
        drainMainQueue(description: "short background window key")
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)

        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), firstId)

        // New session resets state and re-emits the visible wrapper route with a new screen_view_id.
        idManager.clear()
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)

        XCTAssertEqual(emitted.map(\.name), ["/checkout", "/checkout"])
        let secondId = emitted[1].mintedId
        XCTAssertNotNil(secondId)
        XCTAssertNotEqual(secondId, firstId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), secondId)
    }

    func testWrapperRouteMovesToSecondVisibleControllerWithoutDuplicateAndReEmitsOnNewSession() {
        let tracker = MPAutoScreenTracker()
        let firstHost = CDVViewController()
        let window = makeTestWindow(rootViewController: firstHost)
        defer { teardownWindow(window) }

        struct EmittedControllerEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedControllerEvent] = []
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedControllerEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: firstHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(emitted.first?.name, "/modal")
        XCTAssertTrue(emitted.first?.controller === firstHost)

        let secondHost = RNSScreen()
        secondHost.view.frame = window.bounds
        window.addSubview(secondHost.view)
        firstHost.stubbedPresentedController = secondHost
        secondHost.stubbedPresentingController = firstHost
        defer {
            firstHost.stubbedPresentedController = nil
            secondHost.stubbedPresentingController = nil
            secondHost.view.removeFromSuperview()
        }

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: secondHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: window.windowScene)

        XCTAssertEqual(emitted.map(\.name), ["/modal", "/modal"])
        XCTAssertTrue(emitted.last?.controller === secondHost)
    }

    func testWrapperRouteMovesToCoveredSecondControllerWithoutDuplicateAndReEmitsOnNewSession() {
        let tracker = MPAutoScreenTracker()
        let firstHost = CDVViewController()
        let window = makeTestWindow(rootViewController: firstHost)
        defer { teardownWindow(window) }

        struct EmittedControllerEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedControllerEvent] = []
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedControllerEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: firstHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        let secondHost = RNSScreen()
        secondHost.view.frame = window.bounds
        window.addSubview(secondHost.view)
        firstHost.stubbedPresentedController = secondHost
        secondHost.stubbedPresentingController = firstHost

        let coveringModal = RNSScreen()
        coveringModal.view.frame = window.bounds
        window.addSubview(coveringModal.view)
        secondHost.stubbedPresentedController = coveringModal
        coveringModal.stubbedPresentingController = secondHost
        defer {
            secondHost.stubbedPresentedController = nil
            coveringModal.stubbedPresentingController = nil
            coveringModal.view.removeFromSuperview()
            firstHost.stubbedPresentedController = nil
            secondHost.stubbedPresentingController = nil
            secondHost.view.removeFromSuperview()
        }

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: secondHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        secondHost.stubbedPresentedController = nil
        coveringModal.stubbedPresentingController = nil
        coveringModal.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: firstHost, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 1, "Uncovering a moved route must not duplicate in the same session")

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["/modal", "/modal"])
        XCTAssertTrue(emitted.last?.controller === secondHost)
    }

    func testWrapperRouteMovesToSecondControllerWhileSceneIneligibleAndReEmitsOnNewSession() throws {
        let tracker = MPAutoScreenTracker()
        let firstHost = CDVViewController()
        let window = makeTestWindow(rootViewController: firstHost)
        defer {
            MPAutoScreenTracker.isWindowSceneEligibleOverride = nil
            teardownWindow(window)
        }
        guard let scene = window.windowScene else {
            throw XCTSkip("Requires a UIWindowScene-backed test host to exercise scene ineligibility transitions")
        }

        struct EmittedControllerEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedControllerEvent] = []
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedControllerEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: firstHost,
            scene: scene
        )
        XCTAssertEqual(emitted.count, 1)

        let secondHost = RNSScreen()
        secondHost.view.frame = window.bounds
        window.addSubview(secondHost.view)
        firstHost.stubbedPresentedController = secondHost
        secondHost.stubbedPresentingController = firstHost
        defer {
            firstHost.stubbedPresentedController = nil
            secondHost.stubbedPresentingController = nil
            secondHost.view.removeFromSuperview()
        }

        MPAutoScreenTracker.isWindowSceneEligibleOverride = { _ in false }
        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: secondHost,
            scene: scene
        )
        XCTAssertEqual(emitted.count, 1)

        MPAutoScreenTracker.isWindowSceneEligibleOverride = { _ in true }
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: scene)
        XCTAssertEqual(emitted.count, 1, "Moving a route while scene ineligible must not duplicate on reactivation")

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: scene)
        XCTAssertEqual(emitted.map(\.name), ["/modal", "/modal"])
        XCTAssertTrue(emitted.last?.controller === secondHost)
    }

    func testWrapperRouteDoesNotMoveFromVisibleHostToAttachedHiddenHost() {
        let tracker = MPAutoScreenTracker()
        let firstHost = CDVViewController()
        let window = makeTestWindow(rootViewController: firstHost)
        defer { teardownWindow(window) }

        struct EmittedControllerEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedControllerEvent] = []
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedControllerEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: firstHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        let hiddenHost = RNSScreen()
        hiddenHost.view.frame = window.bounds
        hiddenHost.view.isHidden = true
        firstHost.addChild(hiddenHost)
        firstHost.view.addSubview(hiddenHost.view)
        hiddenHost.didMove(toParent: firstHost)
        defer {
            hiddenHost.willMove(toParent: nil)
            hiddenHost.view.removeFromSuperview()
            hiddenHost.removeFromParent()
        }

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: hiddenHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        hiddenHost.view.isHidden = false
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: window.windowScene)
        XCTAssertEqual(emitted.map(\.name), ["/modal", "/modal"])
        XCTAssertTrue(emitted.last?.controller === firstHost)
    }

    func testWrapperRouteReEmitsWhenNativeModalPresentedOverWrapperHostDismisses() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        XCTAssertTrue(
            tracker.shouldSkipController(host),
            "CDVViewController fixture must be classified as a skipped wrapper host"
        )
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let idManager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: {
                MPScreenViewIdManager.resolveFromRoot(
                    host,
                    scene: window.windowScene,
                    autoTrackingEnabled: true
                )
            }
        )
        struct EmittedMixedEvent {
            let name: String
            let isAutoPageView: Bool
            let mintedId: String?
            let controller: UIViewController
        }
        var emitted: [EmittedMixedEvent] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, scene, completion in
            let snapshot = MPScreenViewIdManager.snapshot(
                for: controller,
                scene: scene,
                autoTrackingEnabled: true
            )
            let mintedId = idManager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
            emitted.append(
                EmittedMixedEvent(
                    name: name,
                    isAutoPageView: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: mintedId,
                    controller: controller
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/cart",
            routeKey: "/cart",
            attributes: ["items": 2],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["/cart"])
        let firstCartId = emitted[0].mintedId
        XCTAssertNotNil(firstCartId)

        let nativeModal = SampleDismissableSheetController()
        #if !os(tvOS)
        nativeModal.modalPresentationStyle = .pageSheet
        #else
        nativeModal.modalPresentationStyle = .overCurrentContext
        #endif
        nativeModal.view.frame = window.bounds
        window.addSubview(nativeModal.view)
        host.stubbedPresentedController = nativeModal
        nativeModal.stubbedPresenting = host
        tracker.handleViewDidAppear(nativeModal)
        drainMainQueue(description: "native modal presented over wrapper host")

        XCTAssertEqual(emitted.map(\.name), ["/cart", "SampleDismissableSheetController"])
        let modalId = emitted[1].mintedId
        XCTAssertNotNil(modalId)
        XCTAssertNotEqual(modalId, firstCartId)

        host.stubbedPresentedController = nil
        nativeModal.stubbedPresenting = nil
        nativeModal.view.removeFromSuperview()
        nativeModal.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(nativeModal)
        drainMainQueue(description: "native modal dismissed returning to wrapper host")

        XCTAssertEqual(emitted.map(\.name), ["/cart", "SampleDismissableSheetController", "/cart"])
        XCTAssertEqual(emitted[2].isAutoPageView, true)
        XCTAssertTrue(emitted[2].controller === host)
        let returnedCartId = emitted[2].mintedId
        XCTAssertNotNil(returnedCartId)
        XCTAssertNotEqual(returnedCartId, firstCartId)
        XCTAssertNotEqual(returnedCartId, modalId)
        XCTAssertEqual(idManager.resolvePlacementScreenViewId(optOut: false), returnedCartId)

        // Subsequent settle on the wrapper host does not duplicate.
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 3)
    }

    func testAutoScreenEnabledObserverNotifiesOnStateChangesAndSupportsRemovalInsideCallback() {
        let tracker = MPAutoScreenTracker()
        var isOptedOut = false
        tracker.configureCallbacks(isOptedOut: { isOptedOut }, isManualLatched: { false })

        XCTAssertFalse(tracker.isAutoScreenTrackingActive)

        var observedStates: [Bool] = []
        let observerHandle = tracker.addAutoScreenEnabledObserver { active in
            observedStates.append(active)
        }
        var oneShotStates: [Bool] = []
        var oneShotHandle: Any?
        oneShotHandle = tracker.addAutoScreenEnabledObserver { active in
            oneShotStates.append(active)
            tracker.removeAutoScreenEnabledObserver(oneShotHandle)
        }

        // Redundant disable emits nothing.
        tracker.setEnabled(false, installSwizzles: false)
        XCTAssertEqual(observedStates, [])

        // Enable notifies both observers; repeated enable does not duplicate.
        tracker.setEnabled(true, installSwizzles: false)
        XCTAssertTrue(tracker.isAutoScreenTrackingActive)
        tracker.setEnabled(true, installSwizzles: false)
        XCTAssertEqual(observedStates, [true])
        XCTAssertEqual(oneShotStates, [true])

        // Opt-out + resetAllState notifies active -> false; removed one-shot observer is silent.
        isOptedOut = true
        tracker.resetAllState()
        XCTAssertFalse(tracker.isAutoScreenTrackingActive)
        XCTAssertEqual(observedStates, [true, false])
        XCTAssertEqual(oneShotStates, [true])

        // Removing primary observer stops further notifications.
        tracker.removeAutoScreenEnabledObserver(observerHandle)
        isOptedOut = false
        tracker.setEnabled(false, installSwizzles: false)
        tracker.setEnabled(true, installSwizzles: false)
        XCTAssertEqual(observedStates, [true, false])
    }

    func testWrapperRouteRequiresMainThreadAndIgnoresBackgroundCall() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emittedNames: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emittedNames.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let windowScene = window.windowScene
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            tracker.reportWrapperRoute(
                name: "/checkout",
                routeKey: "/checkout/1",
                attributes: ["step": "shipping"],
                controller: host,
                scene: windowScene
            )
            done.signal()
        }

        XCTAssertEqual(done.wait(timeout: .now() + 2.0), .success)
        drainMainQueue(description: "verify background wrapper route is not hopped to main")
        XCTAssertTrue(emittedNames.isEmpty)

        // Main-thread call with explicit host emits synchronously.
        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/checkout/1",
            attributes: ["step": "shipping"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emittedNames, ["/checkout"])

        // Same (routeKey, name) deduplicates.
        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/checkout/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emittedNames.count, 1)

        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/mutated/2",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emittedNames.count, 2)
    }

    func testAutoScreenEnabledObserverNotifiesOnProductionOptOutAndOptIn() {
        let tracker = MPAutoScreenTracker.shared
        let instance = MParticle.sharedInstance()
        guard let stateMachine = instance.stateMachine as? MPStateMachinePRIVATE else {
            XCTFail("Expected concrete MPStateMachinePRIVATE on MParticle.sharedInstance()")
            return
        }
        let wasEnabled = tracker.isEnabled
        let wasOptOut = instance.optOut
        defer {
            instance.optOut = wasOptOut
            tracker.setEnabled(wasEnabled, installSwizzles: false)
            tracker.resetAllState()
        }

        instance.optOut = false
        tracker.resetAllState()
        tracker.attach(stateMachine: stateMachine)
        tracker.setEnabled(true, installSwizzles: false)
        XCTAssertTrue(tracker.isAutoScreenTrackingActive)

        var observed: [Bool] = []
        let token = tracker.addAutoScreenEnabledObserver { active in
            observed.append(active)
        }
        defer { tracker.removeAutoScreenEnabledObserver(token) }

        instance.optOut = true
        XCTAssertFalse(tracker.isAutoScreenTrackingActive)
        instance.optOut = false
        XCTAssertTrue(tracker.isAutoScreenTrackingActive)
        XCTAssertEqual(observed, [false, true])
    }

    func testQueuedBackgroundWrapperRouteRejectedAfterFullReset() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let windowScene = window.windowScene
        let queued = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            tracker.reportWrapperRoute(
                name: "/stale-pre-reset",
                routeKey: "/stale/1",
                attributes: ["workspace": "workspace-a"],
                controller: host,
                scene: windowScene
            )
            queued.signal()
        }
        XCTAssertEqual(queued.wait(timeout: .now() + 2.0), .success)

        // Full reset (e.g. opt-out or workspace switch) occurs before main queue drains.
        tracker.resetAllState()
        drainMainQueue(description: "drain stale pre-reset wrapper route")

        XCTAssertTrue(emitted.isEmpty)
    }

    func testQueuedBackgroundWrapperRouteDiscardedWhenExplicitHostDeallocates() {
        let tracker = MPAutoScreenTracker()
        let visibleHost = FlutterViewController()
        let window = makeTestWindow(rootViewController: visibleHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let windowScene = window.windowScene
        let queued = DispatchSemaphore(value: 0)
        autoreleasepool {
            let transientHost = FlutterViewController()
            weak var weakHost = transientHost
            DispatchQueue.global(qos: .userInitiated).async {
                guard let host = weakHost else {
                    XCTFail("Expected transientHost to remain alive until background call completes")
                    queued.signal()
                    return
                }
                tracker.reportWrapperRoute(
                    name: "/orphaned",
                    routeKey: "/orphaned/1",
                    attributes: nil,
                    controller: host,
                    scene: windowScene
                )
                queued.signal()
            }
            XCTAssertEqual(queued.wait(timeout: .now() + 2.0), .success)
        }
        drainMainQueue(description: "drain report whose explicit host deallocated")

        XCTAssertTrue(emitted.isEmpty)
    }

    func testWrapperRouteWithDetachedExplicitHostDoesNotEmitImmediately() {
        let tracker = MPAutoScreenTracker()
        let visibleHost = FlutterViewController()
        let detachedHost = FlutterViewController()
        _ = detachedHost.view
        let window = makeTestWindow(rootViewController: visibleHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/hidden",
            routeKey: "/hidden/1",
            attributes: nil,
            controller: detachedHost,
            scene: window.windowScene
        )
        XCTAssertTrue(emitted.isEmpty)
    }

    func testWrapperRouteNoTrackInvalidatesCachedRouteAcrossSessionReset() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(name: "/route-a", routeKey: "/a", attributes: nil, controller: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/route-a"])

        tracker.setNoTrack(true, for: host)
        tracker.reportWrapperRoute(name: "/route-b", routeKey: "/b", attributes: nil, controller: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/route-a"])

        tracker.resetSessionState()
        tracker.setNoTrack(false, for: host)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/route-a"], "Old route A must not replay after route B superseded it under no-track")
    }

    func testWrapperRouteDuplicateWhileSceneIneligibleDoesNotReEmitOnReactivation() throws {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer {
            MPAutoScreenTracker.isWindowSceneEligibleOverride = nil
            teardownWindow(window)
        }
        guard let scene = window.windowScene else {
            throw XCTSkip("Requires a UIWindowScene-backed test host to exercise scene ineligibility transitions")
        }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/feed",
            routeKey: "/feed/1",
            attributes: nil,
            controller: host,
            scene: scene
        )
        XCTAssertEqual(emitted, ["/feed"])

        MPAutoScreenTracker.isWindowSceneEligibleOverride = { _ in false }
        tracker.reportWrapperRoute(
            name: "/feed",
            routeKey: "/feed/1",
            attributes: nil,
            controller: host,
            scene: scene
        )
        MPAutoScreenTracker.isWindowSceneEligibleOverride = nil
        tracker.evaluateVisibleScreenNow(root: host, scene: scene)
        XCTAssertEqual(
            emitted,
            ["/feed"],
            "Duplicate report while scene ineligible must not re-emit on activation"
        )
    }

    func testWrapperRouteTakesPrecedenceOverCustomTrackableHostOnSessionReset() {
        let tracker = MPAutoScreenTracker()
        let host = SampleCustomWrapperHostViewController()
        XCTAssertFalse(tracker.shouldSkipController(host))
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/custom-home",
            routeKey: "/home",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/custom-home"])

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/custom-home", "/custom-home"])

        // Repeated evaluations of the unchanged custom host must keep the wrapper visit authoritative
        // and must not log the native class name or re-emit the wrapper route.
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted.count, 2)
        XCTAssertEqual(emitted, ["/custom-home", "/custom-home"])
    }

    func testWrapperRoutePendingUnderUntrackedSheetReEvaluatesOnDismissal() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(name: "/step-1", routeKey: "/1", attributes: nil, controller: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/step-1"])

        let untrackedSheet = SampleDismissableSheetController()
        tracker.setNoTrack(true, for: untrackedSheet)
        untrackedSheet.view.frame = window.bounds
        window.addSubview(untrackedSheet.view)
        host.stubbedPresentedController = untrackedSheet
        untrackedSheet.stubbedPresenting = host

        // Route changes beneath the untracked sheet: deferred because modal covers host.
        tracker.reportWrapperRoute(name: "/step-2", routeKey: "/2", attributes: nil, controller: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/step-1"])

        // Dismiss the untracked sheet without host appearing again.
        host.stubbedPresentedController = nil
        untrackedSheet.stubbedPresenting = nil
        untrackedSheet.view.removeFromSuperview()
        untrackedSheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(untrackedSheet)
        drainMainQueue(description: "untracked sheet dismissal reevaluates pending wrapper route")

        XCTAssertEqual(emitted, ["/step-1", "/step-2"])
    }

    func testWrapperRouteReplayStripsCallerScreenViewId() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emittedScreenViewIds: [String?] = []
        tracker.configureWrapperEmitCallback { _, attrs, _, _, completion in
            emittedScreenViewIds.append(attrs["screen_view_id"] as? String)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/item",
            routeKey: "/item/1",
            attributes: ["screen_view_id": "caller-id-123"],
            controller: host,
            scene: window.windowScene
        )
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)

        XCTAssertEqual(emittedScreenViewIds.count, 2)
        XCTAssertEqual(emittedScreenViewIds[0], "caller-id-123")
        XCTAssertNil(emittedScreenViewIds[1])
    }

    func testWrapperRouteSplitViewTwoVisibleColumnsRespectsSecondColumnExclusionAndAmbiguity() {
        let tracker = MPAutoScreenTracker()
        let split = UISplitViewController()
        let primary = SamplePartnerHomeViewController()
        let secondaryWrapper = FlutterViewController()
        split.viewControllers = [primary, secondaryWrapper]
        let window = makeTestWindow(rootViewController: split)
        defer { teardownWindow(window) }
        split.view.layoutIfNeeded()
        for (idx, child) in [primary, secondaryWrapper].enumerated() {
            if child.parent == nil {
                split.addChild(child)
            }
            let halfWidth = max(split.view.bounds.width/2.0, 100.0)
            child.view.frame = CGRect(
                x: CGFloat(idx) * halfWidth,
                y: 0,
                width: halfWidth,
                height: max(split.view.bounds.height, 100.0)
            )
            if child.view.window == nil {
                split.view.addSubview(child.view)
            }
        }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        // Opted-out wrapper in second column must suppress its route.
        tracker.setNoTrack(true, for: secondaryWrapper)
        tracker.reportWrapperRoute(
            name: "/split-opted-out",
            routeKey: "/s1",
            attributes: nil,
            controller: secondaryWrapper,
            scene: window.windowScene
        )
        XCTAssertTrue(emitted.isEmpty)
    }

    func testWrapperRouteTwoPageSpreadRespectsSecondPageExclusion() {
        let tracker = MPAutoScreenTracker()
        let pageVC = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.mid.rawValue)]
        )
        pageVC.isDoubleSided = true
        let page1 = SamplePartnerHomeViewController()
        let page2Wrapper = FlutterViewController()
        pageVC.setViewControllers([page1, page2Wrapper], direction: .forward, animated: false)
        let window = makeTestWindow(rootViewController: pageVC)
        defer { teardownWindow(window) }
        pageVC.view.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        // Excluded wrapper on the second page must suppress the report.
        tracker.setNoTrack(true, for: page2Wrapper)
        tracker.reportWrapperRoute(
            name: "/spread-excluded",
            routeKey: "/p1",
            attributes: nil,
            controller: page2Wrapper,
            scene: window.windowScene
        )
        XCTAssertTrue(emitted.isEmpty)
    }

    func testWrapperRouteSuppressedWhileNoTrackAlertPresentedOverWrapper() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let alert = UIAlertController(title: "Notice", message: "Sensitive", preferredStyle: .alert)
        tracker.setNoTrack(true, for: alert)
        host.stubbedPresentedController = alert

        tracker.reportWrapperRoute(
            name: "/under-alert",
            routeKey: "/a1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertTrue(
            emitted.isEmpty,
            "Route must not emit while a no-track alert is visible over the wrapper"
        )

        host.stubbedPresentedController = nil
    }

    func testWrapperRouteRetainsScreenViewIdUntilFirstSuccessfulEmission() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        // 1. Immediate emission fails first, then succeeds on reevaluation.
        var failNext = true
        var receivedIds: [String?] = []
        tracker.configureWrapperEmitCallback { _, attrs, _, _, completion in
            receivedIds.append(attrs["screen_view_id"] as? String)
            if failNext {
                failNext = false
                completion(false)
            } else {
                completion(true)
            }
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/c1",
            attributes: ["screen_view_id": "caller-visit-1"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(receivedIds, ["caller-visit-1"])

        // Retry after failed immediate emission must still carry the caller-supplied visit ID.
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(receivedIds, ["caller-visit-1", "caller-visit-1"])

        // Subsequent visit after successful emission must strip the visit ID.
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(receivedIds, ["caller-visit-1", "caller-visit-1", nil])

        // 2. Deferred emission path (covered by modal, then dismissed) fails first, then succeeds.
        receivedIds.removeAll()
        let sheet = SampleDismissableSheetController()
        host.stubbedPresentedController = sheet
        tracker.reportWrapperRoute(
            name: "/checkout-deferred",
            routeKey: "/c2",
            attributes: ["screen_view_id": "caller-visit-2"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertTrue(receivedIds.isEmpty)

        host.stubbedPresentedController = nil
        failNext = true
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(receivedIds, ["caller-visit-2"])

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(receivedIds, ["caller-visit-2", "caller-visit-2"])

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(receivedIds, ["caller-visit-2", "caller-visit-2", nil])
    }

    func testWrapperRouteResolvesTopmostOfThreeStackedWrapperModals() {
        let tracker = MPAutoScreenTracker()
        let root = RNSScreen()
        let modal1 = RNSScreen()
        let modal2 = RNSScreen()
        let modal3 = RNSScreen()
        let window = makeTestWindow(rootViewController: root)
        defer {
            root.stubbedPresentedController = nil
            modal1.stubbedPresentingController = nil
            modal1.stubbedPresentedController = nil
            modal2.stubbedPresentingController = nil
            modal2.stubbedPresentedController = nil
            modal3.stubbedPresentingController = nil
            teardownWindow(window)
        }

        for modal in [modal1, modal2, modal3] {
            modal.view.frame = window.bounds
            window.addSubview(modal.view)
        }
        root.stubbedPresentedController = modal1
        modal1.stubbedPresentingController = root
        modal1.stubbedPresentedController = modal2
        modal2.stubbedPresentingController = modal1
        modal2.stubbedPresentedController = modal3
        modal3.stubbedPresentingController = modal2

        var emittedNames: [String] = []
        var emittedControllers: [UIViewController?] = []
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emittedNames.append(name)
            emittedControllers.append(controller)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/modal-3",
            routeKey: "/m3",
            attributes: nil,
            controller: modal3,
            scene: window.windowScene
        )
        XCTAssertEqual(emittedNames, ["/modal-3"])
        XCTAssertTrue(emittedControllers.first ?? nil === modal3)
    }

    func testWrapperRouteFromSheetSuspendsAndRestoresSwiftUIClaimOnDismissalWithoutReappear() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer {
            home.stubbedPresentedController = nil
            teardownWindow(window)
        }

        var nativeEvents: [(name: String, section: String?)] = []
        tracker.configureCallbacks(emit: { name, attrs, completion in
            nativeEvents.append((name, attrs["section"] as? String))
            completion(true)
        })
        var wrapperNames: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperNames.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        // Settle a SwiftUI .mpScreen claim on the underlying controller.
        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-under-wrapper-sheet",
            attributes: ["section": "featured"],
            controller: home,
            scene: window.windowScene
        )
        tracker.handleViewDidAppear(home)
        drainMainQueue(description: "settle Home claim before wrapper sheet")
        XCTAssertTrue(nativeEvents.isEmpty)

        // Present a non-fullscreen wrapper sheet that leaves the underlying SwiftUI view appeared.
        let sheet = RNSScreen()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overFullScreen
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        home.stubbedPresentedController = sheet
        sheet.stubbedPresentingController = home

        tracker.reportWrapperRoute(
            name: "/wrapper-sheet",
            routeKey: "/sheet/1",
            attributes: nil,
            controller: sheet,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperNames, ["/wrapper-sheet"])

        // Dismiss the sheet without a second SwiftUI appearance callback; Home and its attributes must restore.
        home.stubbedPresentedController = nil
        sheet.stubbedPresentingController = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "restore Home claim after wrapper sheet dismissal")

        XCTAssertEqual(nativeEvents.map(\.name), ["Home"])
        XCTAssertEqual(nativeEvents.map(\.section), ["featured"])
    }

    func testWrapperRouteHeldFirstCompletionDoesNotReuseCallerScreenViewIdOnReturnFromNativeScreen() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer {
            host.stubbedPresentedController = nil
            teardownWindow(window)
        }

        var nativeNames: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            nativeNames.append(name)
            completion(true)
        })

        var wrapperIds: [String?] = []
        var heldFirstCompletion: ((Bool) -> Void)?
        tracker.configureWrapperEmitCallback { _, attrs, _, _, completion in
            wrapperIds.append(attrs["screen_view_id"] as? String)
            if heldFirstCompletion == nil {
                heldFirstCompletion = completion
            } else {
                completion(true)
            }
        }
        tracker.setEnabled(true, installSwizzles: false)

        // First visit supplies a caller screen_view_id, but its logging completion is held.
        tracker.reportWrapperRoute(
            name: "/checkout",
            routeKey: "/checkout/1",
            attributes: ["screen_view_id": "caller-visit-held"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperIds, ["caller-visit-held"])
        XCTAssertNotNil(heldFirstCompletion)

        // Visit a native screen while the first completion is still in flight.
        let nativeModal = SamplePartnerDetailViewController()
        nativeModal.view.frame = window.bounds
        window.addSubview(nativeModal.view)
        host.stubbedPresentedController = nativeModal
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(nativeNames, ["SamplePartnerDetailViewController"])

        // Return to the wrapper before the first completion fires; replay must NOT reuse the caller ID.
        host.stubbedPresentedController = nil
        nativeModal.view.removeFromSuperview()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(wrapperIds, ["caller-visit-held", nil])

        // Even if the held first completion later fails or succeeds, it must not restore the stale caller ID.
        heldFirstCompletion?(false)
        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(wrapperIds, ["caller-visit-held", nil, nil])
    }

    func testWrapperRouteFromUnattachedNewHostEmitsOnceHostEntersWindowWhileAttachedHiddenHostIsDropped() {
        let tracker = MPAutoScreenTracker()
        let firstHost = FlutterViewController()
        let window = makeTestWindow(rootViewController: firstHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/first",
            routeKey: "/first/1",
            attributes: nil,
            controller: firstHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/first"])

        // Attached-but-hidden host must not overwrite the live route on firstHost.
        let hiddenHost = FlutterViewController()
        hiddenHost.view.frame = window.bounds
        hiddenHost.view.isHidden = true
        firstHost.addChild(hiddenHost)
        firstHost.view.addSubview(hiddenHost.view)
        hiddenHost.didMove(toParent: firstHost)
        tracker.reportWrapperRoute(
            name: "/attached-hidden",
            routeKey: "/attached-hidden/1",
            attributes: nil,
            controller: hiddenHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/first"])
        hiddenHost.view.isHidden = false
        tracker.evaluateVisibleScreenNow(root: firstHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/first"])
        hiddenHost.willMove(toParent: nil)
        hiddenHost.view.removeFromSuperview()
        hiddenHost.removeFromParent()

        // Two unattached hosts (no window yet) each keep their own pending route until they enter the window.
        let nextHost = FlutterViewController()
        let thirdHost = FlutterViewController()
        _ = nextHost.view
        _ = thirdHost.view
        tracker.reportWrapperRoute(
            name: "/second",
            routeKey: "/second/1",
            attributes: nil,
            controller: nextHost,
            scene: window.windowScene
        )
        tracker.reportWrapperRoute(
            name: "/third",
            routeKey: "/third/1",
            attributes: nil,
            controller: thirdHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/first"])

        window.rootViewController = nextHost
        nextHost.view.frame = window.bounds
        nextHost.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: nextHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/first", "/second"])

        window.rootViewController = thirdHost
        thirdHost.view.frame = window.bounds
        thirdHost.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: thirdHost, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/first", "/second", "/third"])
    }

    func testWrapperRouteReportedWhileUnattachedWithoutEligibleSceneAdoptsWhenHostAttaches() throws {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        _ = host.view
        let window = makeTestWindow(rootViewController: nil)
        defer {
            MPAutoScreenTracker.connectedWindowScenesOverride = nil
            teardownWindow(window)
        }
        guard let scene = window.windowScene else {
            throw XCTSkip("Requires a UIWindowScene-backed test host to exercise key-0 scene adoption")
        }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        // With no eligible scene and an unattached host, the route is stored under scene key 0.
        MPAutoScreenTracker.connectedWindowScenesOverride = { _ in [] }
        tracker.reportWrapperRoute(
            name: "/deferred-unscoped",
            routeKey: "/deferred-unscoped/1",
            attributes: nil,
            controller: host,
            scene: nil
        )
        XCTAssertTrue(emitted.isEmpty)

        // Once a real scene is eligible and the host attaches, evaluation adopts and emits the key-0 route.
        MPAutoScreenTracker.connectedWindowScenesOverride = nil
        window.rootViewController = host
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: host, scene: scene)
        XCTAssertEqual(emitted, ["/deferred-unscoped"])
    }

    func testWrapperRouteUnchangedReReportWhileDetachedDoesNotDuplicateOnReattach() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/a",
            routeKey: "/a/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/a"])

        // Detach host (e.g. covered by an untracked full-screen overlay) and re-report the same route.
        window.rootViewController = nil
        host.view.removeFromSuperview()
        XCTAssertNil(host.viewIfLoaded?.window)

        tracker.reportWrapperRoute(
            name: "/a",
            routeKey: "/a/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )

        window.rootViewController = host
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/a"])

        // Detach again, store a pending different route, then revert to the already-emitted route while detached.
        window.rootViewController = nil
        host.view.removeFromSuperview()
        XCTAssertNil(host.viewIfLoaded?.window)

        tracker.reportWrapperRoute(
            name: "/b",
            routeKey: "/b/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        tracker.reportWrapperRoute(
            name: "/a",
            routeKey: "/a/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )

        window.rootViewController = host
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/a"])

        // If another wrapper host emits while host is detached, host's pending route still replays on return.
        window.rootViewController = nil
        host.view.removeFromSuperview()
        XCTAssertNil(host.viewIfLoaded?.window)

        tracker.reportWrapperRoute(
            name: "/a",
            routeKey: "/a/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )

        let modalHost = FlutterViewController()
        window.rootViewController = modalHost
        modalHost.view.frame = window.bounds
        modalHost.view.layoutIfNeeded()
        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/a", "/modal"])

        window.rootViewController = host
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/a", "/modal", "/a"])
    }

    func testWrapperRoutePendingUnderTwoLevelModalChainReEvaluatesOnTopDismissal() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/step-1",
            routeKey: "/step-1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/step-1"])

        let overlay = RoktOverlayDismissableController()
        overlay.modalPresentationStyle = .custom
        overlay.view.frame = window.bounds
        window.addSubview(overlay.view)
        host.stubbedPresentedController = overlay
        overlay.stubbedPresenting = host

        let blocker = RoktOverlayDismissableController()
        blocker.modalPresentationStyle = .custom
        blocker.view.frame = window.bounds
        window.addSubview(blocker.view)
        overlay.stubbedPresentedController = blocker
        blocker.stubbedPresenting = overlay
        tracker.setNoTrack(true, for: blocker)

        tracker.reportWrapperRoute(
            name: "/step-2",
            routeKey: "/step-2",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/step-1"])

        overlay.stubbedPresentedController = nil
        blocker.view.removeFromSuperview()
        blocker.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(blocker)
        drainMainQueue(description: "top blocker dismissed over intermediate overlay above wrapper host")
        blocker.stubbedPresenting = nil

        XCTAssertEqual(emitted, ["/step-1", "/step-2"])

        host.stubbedPresentedController = nil
        overlay.stubbedPresenting = nil
        overlay.view.removeFromSuperview()
    }

    func testWrapperRouteNewestReportWinsWhenPresentedControllerReportsUnderlyingRoute() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["modal"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["modal", "home"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal does not restore replaced lower route")
        modalHost.stubbedPresentingController = nil
        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle does not restore replaced lower route")

        XCTAssertEqual(emitted, ["modal", "home"])
    }

    func testWrapperRouteSameRouteAfterModalDismissalLogsOnce() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal", "home"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal holds route for re-report on lower host")
        modalHost.stubbedPresentingController = nil

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal", "home"])

        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "settle after moving dismissed route does not re-emit")
        XCTAssertEqual(emitted.map(\.name), ["modal", "home"])

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "session reset re-emits moved route on lower host")
        XCTAssertEqual(emitted.map(\.name), ["modal", "home", "home"])
        XCTAssertTrue(emitted.last?.controller === lowerHost)
    }

    func testWrapperRouteDifferentRouteAfterModalDismissalLogs() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal", "home"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal holds route until next report")
        modalHost.stubbedPresentingController = nil

        tracker.reportWrapperRoute(
            name: "details",
            routeKey: "/details/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["modal", "home", "details"])
        XCTAssertTrue(emitted.last?.controller === lowerHost)
    }

    func testWrapperRouteDifferentRouteKeySameNameAfterModalDismissalLogs() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let visit: String?
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, visit: attrs["visit"] as? String, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, visit: attrs["visit"] as? String, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: ["visit": "first"],
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home"])
        XCTAssertEqual(emitted.map(\.visit), ["first"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "modal dismissal settles")
        modalHost.stubbedPresentingController = nil

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/2",
            attributes: ["visit": "second"],
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home", "home"])
        XCTAssertEqual(emitted.map(\.visit), ["first", "second"])
        XCTAssertTrue(emitted.last?.controller === lowerHost)
    }

    func testWrapperRouteEmptyRouteKeyModalDismissalDoesNotRetainDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        for routeKey in ["", nil] as [String?] {
            emitted.removeAll()
            let modalHost = RNSScreen()
            modalHost.view.frame = window.bounds
            window.addSubview(modalHost.view)
            lowerHost.stubbedPresentedController = modalHost
            modalHost.stubbedPresentingController = lowerHost

            tracker.reportWrapperRoute(
                name: "home",
                routeKey: routeKey,
                attributes: nil,
                controller: modalHost,
                scene: window.windowScene
            )
            XCTAssertEqual(emitted.map(\.name), ["home"])

            lowerHost.stubbedPresentedController = nil
            modalHost.view.removeFromSuperview()
            modalHost.stubbedIsBeingDismissed = true
            tracker.handleViewDidDisappear(modalHost)
            drainMainQueue(description: "empty/nil routeKey modal dismissal settles")
            modalHost.stubbedPresentingController = nil

            tracker.reportWrapperRoute(
                name: "home",
                routeKey: routeKey,
                attributes: nil,
                controller: lowerHost,
                scene: window.windowScene
            )
            XCTAssertEqual(emitted.map(\.name), ["home", "home"])
            XCTAssertTrue(emitted.last?.controller === lowerHost)
        }
    }

    func testWrapperRouteDismissingPresenterClearsDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let rootHost = CDVViewController()
        let window = makeTestWindow(rootViewController: rootHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let presenterHost = RNSScreen()
        presenterHost.view.frame = window.bounds
        window.addSubview(presenterHost.view)
        rootHost.stubbedPresentedController = presenterHost
        presenterHost.stubbedPresentingController = rootHost
        defer {
            presenterHost.stubbedPresentedController = nil
            rootHost.stubbedPresentedController = nil
            presenterHost.stubbedPresentingController = nil
            presenterHost.view.removeFromSuperview()
        }

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        presenterHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = presenterHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home"])

        presenterHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "modal dismissal stores dismissed route for presenterHost")
        modalHost.stubbedPresentingController = nil

        rootHost.stubbedPresentedController = nil
        presenterHost.view.removeFromSuperview()
        presenterHost.stubbedIsBeingDismissed = true
        presenterHost.stubbedPresentingController = nil
        tracker.handleViewDidDisappear(presenterHost)
        drainMainQueue(description: "dismissing presenterHost itself clears dismissed route")

        presenterHost.stubbedIsBeingDismissed = false
        presenterHost.view.frame = window.bounds
        window.addSubview(presenterHost.view)
        rootHost.stubbedPresentedController = presenterHost
        presenterHost.stubbedPresentingController = rootHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: presenterHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home", "home"])
        XCTAssertTrue(emitted.last?.controller === presenterHost)
    }

    func testWrapperRouteSwiftUIClaimClearsDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "modal dismissal holds dismissed route")
        modalHost.stubbedPresentingController = nil

        tracker.claimSwiftUIScreen(
            name: "SwiftUIPage",
            claimId: "claim-clears-dismissed-route",
            controller: lowerHost,
            scene: window.windowScene
        )
        drainMainQueue(description: "SwiftUI claim clears dismissed route")

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home", "home"])
        XCTAssertTrue(emitted.last?.controller === lowerHost)
    }

    func testWrapperRouteReopeningNewModalAfterDismissalLogs() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "root",
            routeKey: "/root/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["root"])

        let firstModal = RNSScreen()
        firstModal.view.frame = window.bounds
        window.addSubview(firstModal.view)
        lowerHost.stubbedPresentedController = firstModal
        firstModal.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: firstModal,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["root", "modal"])

        lowerHost.stubbedPresentedController = nil
        firstModal.view.removeFromSuperview()
        firstModal.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(firstModal)
        drainMainQueue(description: "dismissing first modal records dismissed route")
        firstModal.stubbedPresentingController = nil

        let secondModal = RNSScreen()
        secondModal.view.frame = window.bounds
        window.addSubview(secondModal.view)
        lowerHost.stubbedPresentedController = secondModal
        secondModal.stubbedPresentingController = lowerHost
        defer {
            lowerHost.stubbedPresentedController = nil
            secondModal.stubbedPresentingController = nil
            secondModal.view.removeFromSuperview()
        }

        tracker.reportWrapperRoute(
            name: "modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: secondModal,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["root", "modal", "modal"])
        XCTAssertTrue(emitted.last?.controller === secondModal)
    }

    func testWrapperRouteSiblingTabDoesNotSuppressOrClearDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let tabBar = SampleStubTabBarController()
        let tab1 = CDVViewController()
        let tab2 = CDVViewController()
        tabBar.viewControllers = [tab1, tab2]
        let window = makeTestWindow(rootViewController: tabBar)
        defer { teardownWindow(window) }
        selectTab(0, in: tabBar, window: window)

        struct EmittedRouteEvent {
            let name: String
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let firstModal = RNSScreen()
        firstModal.view.frame = window.bounds
        window.addSubview(firstModal.view)
        tabBar.stubbedPresentedController = firstModal
        firstModal.stubbedPresentingController = tabBar

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: firstModal,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home"])

        tabBar.stubbedPresentedController = nil
        firstModal.view.removeFromSuperview()
        firstModal.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(firstModal)
        drainMainQueue(description: "dismissing modal pins dismissed presenter to active tab")
        firstModal.stubbedPresentingController = nil

        tracker.setNoTrack(true, for: tab2)
        selectTab(1, in: tabBar, window: window)
        tracker.reportWrapperRoute(
            name: "ignored",
            routeKey: "/ignored/1",
            attributes: nil,
            controller: tab2,
            scene: window.windowScene
        )
        selectTab(0, in: tabBar, window: window)
        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: tab1,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home"])

        tracker.setNoTrack(false, for: tab2)
        let secondModal = RNSScreen()
        secondModal.view.frame = window.bounds
        window.addSubview(secondModal.view)
        tabBar.stubbedPresentedController = secondModal
        secondModal.stubbedPresentingController = tabBar

        tracker.reportWrapperRoute(
            name: "tabRoute",
            routeKey: "/tab/1",
            attributes: nil,
            controller: secondModal,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home", "tabRoute"])

        tabBar.stubbedPresentedController = nil
        secondModal.view.removeFromSuperview()
        secondModal.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(secondModal)
        drainMainQueue(description: "dismissing second modal holds route for active tab only")
        secondModal.stubbedPresentingController = nil

        selectTab(1, in: tabBar, window: window)
        tracker.reportWrapperRoute(
            name: "tabRoute",
            routeKey: "/tab/1",
            attributes: nil,
            controller: tab2,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.map(\.name), ["home", "tabRoute", "tabRoute"])
        XCTAssertTrue(emitted.last?.controller === tab2)
    }

    func testWrapperRouteDismissedHandoffAdoptsUpdatedAttributes() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let source: String?
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, source: attrs["source"] as? String, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, source: attrs["source"] as? String, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: ["source": "modal"],
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)
        XCTAssertEqual(emitted.last?.source, "modal")

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal holds route for attribute handoff")
        modalHost.stubbedPresentingController = nil

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: ["source": "host"],
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "session reset re-emits adopted host attributes")
        XCTAssertEqual(emitted.count, 2)
        XCTAssertTrue(emitted.last?.controller === lowerHost)
        XCTAssertEqual(emitted.last?.source, "host")
    }

    func testWrapperRouteTemporarilyHiddenMatchingPresenterPreservesDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        struct EmittedRouteEvent {
            let name: String
            let source: String?
            let controller: UIViewController?
        }
        var emitted: [EmittedRouteEvent] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, source: attrs["source"] as? String, controller: controller))
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, attrs, controller, _, completion in
            emitted.append(EmittedRouteEvent(name: name, source: attrs["source"] as? String, controller: controller))
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: ["source": "modal"],
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal records dismissed route")
        modalHost.stubbedPresentingController = nil

        lowerHost.view.isHidden = true
        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: ["source": "hidden-host"],
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted.count, 1)

        lowerHost.view.isHidden = false
        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "revealing matching presenter adopts dismissed route without re-emitting")
        XCTAssertEqual(emitted.count, 1)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: lowerHost, scene: window.windowScene)
        drainMainQueue(description: "session reset re-emits hidden-host attributes")
        XCTAssertEqual(emitted.count, 2)
        XCTAssertTrue(emitted.last?.controller === lowerHost)
        XCTAssertEqual(emitted.last?.source, "hidden-host")
    }

    func testWrapperRouteLateFailureWithNoCachedIdDoesNotClearNewerDismissedRoute() {
        let tracker = MPAutoScreenTracker()
        let lowerHost = CDVViewController()
        let window = makeTestWindow(rootViewController: lowerHost)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        var staleFailureCompletion: ((Bool) -> Void)?
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            if emitted.count == 1 {
                staleFailureCompletion = completion
            } else {
                completion(true)
            }
        }
        tracker.setEnabled(true, installSwizzles: false)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        lowerHost.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = lowerHost

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        tracker.reportWrapperRoute(
            name: "other",
            routeKey: "/other/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["home", "other", "home"])

        lowerHost.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal records newer dismissed route")
        modalHost.stubbedPresentingController = nil

        XCTAssertNotNil(staleFailureCompletion)
        staleFailureCompletion?(false)
        drainMainQueue(description: "late failure of older emission leaves newer dismissed route intact")

        tracker.reportWrapperRoute(
            name: "home",
            routeKey: "/home/1",
            attributes: nil,
            controller: lowerHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["home", "other", "home"])
    }

    private func selectTab(_ index: Int, in tabBar: UITabBarController, window: UIWindow) {
        guard let controllers = tabBar.viewControllers, index < controllers.count else { return }
        tabBar.selectedIndex = index
        tabBar.view.setNeedsLayout()
        tabBar.view.layoutIfNeeded()
        let selected = controllers[index]
        if selected.view.window == nil {
            selected.view.frame = tabBar.view.bounds
            tabBar.view.addSubview(selected.view)
        }
        selected.view.isHidden = false
        selected.view.superview?.bringSubviewToFront(selected.view)
        selected.view.layoutIfNeeded()
        window.layoutIfNeeded()
    }

    func testWrapperRouteModalDismissalSuppressesCustomTrackableHostClassName() {
        let tracker = MPAutoScreenTracker()
        let host = SampleCustomWrapperHostViewController()
        XCTAssertFalse(tracker.shouldSkipController(host))
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        host.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = host

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/modal"])

        host.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal suppresses custom host class name")
        modalHost.stubbedPresentingController = nil

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        drainMainQueue(description: "repeated settles keep custom host class name suppressed")
        XCTAssertEqual(emitted, ["/home", "/modal"])

        tracker.reportWrapperRoute(
            name: "/home-2",
            routeKey: "/home/2",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/modal", "/home-2"])
    }

    func testWrapperRouteModalDismissalSuppressionIsOneShotAcrossTabSwitch() {
        let tracker = MPAutoScreenTracker()
        let tab1 = SampleCustomWrapperHostViewController()
        let tab2 = SamplePartnerDetailViewController()
        XCTAssertFalse(tracker.shouldSkipController(tab1))
        let tabBar = SampleStubTabBarController()
        tabBar.viewControllers = [tab1, tab2]
        let window = makeTestWindow(rootViewController: tabBar)
        defer { teardownWindow(window) }
        selectTab(0, in: tabBar, window: window)

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: tab1,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        tabBar.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = tabBar

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/modal"])

        tabBar.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal suppresses active custom host tab")
        modalHost.stubbedPresentingController = nil

        tracker.evaluateVisibleScreenNow(root: tabBar, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/home", "/modal"])

        selectTab(1, in: tabBar, window: window)
        tracker.evaluateVisibleScreenNow(root: tabBar, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/home", "/modal", "SamplePartnerDetailViewController"])

        selectTab(0, in: tabBar, window: window)
        tracker.evaluateVisibleScreenNow(root: tabBar, scene: window.windowScene)
        XCTAssertEqual(
            emitted,
            ["/home", "/modal", "SamplePartnerDetailViewController", "SampleCustomWrapperHostViewController"]
        )
    }

    func testWrapperRouteModalDismissalSuppressionIsOneShotAcrossNavigationPushPop() {
        let tracker = MPAutoScreenTracker()
        let host = SampleCustomWrapperHostViewController()
        XCTAssertFalse(tracker.shouldSkipController(host))
        let nav = UINavigationController(rootViewController: host)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()
        _ = host.view
        window.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home"])

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        host.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = host

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/modal"])

        host.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal suppresses custom host in nav stack")
        modalHost.stubbedPresentingController = nil

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/home", "/modal"])

        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        _ = detail.view
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/home", "/modal", "SamplePartnerDetailViewController"])

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(
            emitted,
            ["/home", "/modal", "SamplePartnerDetailViewController", "SampleCustomWrapperHostViewController"]
        )
    }

    func testWrapperRouteInactiveTabNotSuppressedWhenOtherTabPresentsModal() {
        let tracker = MPAutoScreenTracker()
        let tab1 = SampleCustomWrapperHostViewController()
        let tab2 = CDVViewController()
        XCTAssertFalse(tracker.shouldSkipController(tab1))
        XCTAssertTrue(tracker.shouldSkipController(tab2))
        let tabBar = SampleStubTabBarController()
        tabBar.viewControllers = [tab1, tab2]
        let window = makeTestWindow(rootViewController: tabBar)
        defer { teardownWindow(window) }
        selectTab(0, in: tabBar, window: window)
        XCTAssertNotNil(tab1.view.window)

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: tab1,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home"])

        selectTab(1, in: tabBar, window: window)
        XCTAssertTrue(tabBar.selectedViewController === tab2)
        XCTAssertTrue(tab1.parent === tabBar)
        XCTAssertNotNil(tab2.view.window)

        let modalHost = RNSScreen()
        modalHost.view.frame = window.bounds
        window.addSubview(modalHost.view)
        tabBar.stubbedPresentedController = modalHost
        modalHost.stubbedPresentingController = tabBar

        tracker.reportWrapperRoute(
            name: "/modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: modalHost,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/modal"])

        tabBar.stubbedPresentedController = nil
        modalHost.view.removeFromSuperview()
        modalHost.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modalHost)
        drainMainQueue(description: "dismissing modal presented from tabBar while tab2 is selected")
        modalHost.stubbedPresentingController = nil

        // Keep tab1 unselected during dismissal without adding a manual settle on skipped tab2.
        selectTab(0, in: tabBar, window: window)
        XCTAssertNotNil(tab1.view.window)
        XCTAssertFalse(tab1.view.isHidden)
        tracker.evaluateVisibleScreenNow(root: tabBar, scene: window.windowScene)
        drainMainQueue(description: "returning to inactive custom host tab still emits")
        XCTAssertEqual(emitted, ["/home", "/modal", "SampleCustomWrapperHostViewController"])
    }

    func testWrapperRouteOtherTabReportDoesNotSuppressCustomTrackableHost() {
        let tracker = MPAutoScreenTracker()
        let tab1 = SampleCustomWrapperHostViewController()
        let tab2 = CDVViewController()
        let tabBar = UITabBarController()
        tabBar.viewControllers = [tab1, tab2]
        let window = makeTestWindow(rootViewController: tabBar)
        defer { teardownWindow(window) }
        selectTab(0, in: tabBar, window: window)

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: tab1,
            scene: window.windowScene
        )
        selectTab(1, in: tabBar, window: window)
        tracker.reportWrapperRoute(
            name: "/settings",
            routeKey: "/settings/1",
            attributes: nil,
            controller: tab2,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/settings"])

        selectTab(0, in: tabBar, window: window)
        tracker.evaluateVisibleScreenNow(root: tabBar, scene: window.windowScene)
        XCTAssertEqual(emitted, ["/home", "/settings", "SampleCustomWrapperHostViewController"])
    }

    func testWrapperRouteAncestorNoTrackClearsDisplacementAndPreventsNewMarker() {
        let tracker = MPAutoScreenTracker()
        let host = SampleCustomWrapperHostViewController()
        let nav = UINavigationController(rootViewController: host)
        XCTAssertFalse(tracker.shouldSkipController(host))
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()
        _ = host.view
        window.layoutIfNeeded()

        var emitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            emitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home/1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home"])

        let modal1 = RNSScreen()
        modal1.view.frame = window.bounds
        window.addSubview(modal1.view)
        host.stubbedPresentedController = modal1
        modal1.stubbedPresentingController = host
        tracker.reportWrapperRoute(
            name: "/m1",
            routeKey: "/m1",
            attributes: nil,
            controller: modal1,
            scene: window.windowScene
        )
        XCTAssertEqual(emitted, ["/home", "/m1"])

        tracker.setNoTrack(true, for: nav)

        host.stubbedPresentedController = nil
        modal1.view.removeFromSuperview()
        modal1.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modal1)
        drainMainQueue(description: "modal dismissed while ancestor is opted out")
        modal1.stubbedPresentingController = nil

        tracker.setNoTrack(false, for: nav)
        drainMainQueue(description: "opting ancestor back in emits host page view")
        XCTAssertEqual(emitted, ["/home", "/m1", "SampleCustomWrapperHostViewController"])

        tracker.reportWrapperRoute(
            name: "/home-2",
            routeKey: "/home/2",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )
        tracker.setNoTrack(true, for: nav)

        let modal2 = RNSScreen()
        modal2.view.frame = window.bounds
        window.addSubview(modal2.view)
        host.stubbedPresentedController = modal2
        modal2.stubbedPresentingController = host
        tracker.reportWrapperRoute(
            name: "/m2",
            routeKey: "/m2",
            attributes: nil,
            controller: modal2,
            scene: window.windowScene
        )

        host.stubbedPresentedController = nil
        modal2.view.removeFromSuperview()
        modal2.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(modal2)
        drainMainQueue(description: "modal dismissed after reporting while ancestor opted out")
        modal2.stubbedPresentingController = nil

        tracker.setNoTrack(false, for: nav)
        drainMainQueue(description: "opting ancestor back in after second modal emits host page view")
        XCTAssertEqual(
            emitted,
            ["/home", "/m1", "SampleCustomWrapperHostViewController", "/home-2", "/m2", "SampleCustomWrapperHostViewController"]
        )
    }

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testWrapperRouteFromSheetSuspendsActiveClaimOnNonTrackableHostAndRestoresAfterReset() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        var wrapperNames: [String] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperNames.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-non-trackable-wrapper-sheet",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles")

        // resetSessionState moves _committedClaim to _activeClaim and clears _committedClaim.
        emitted.removeAll()
        tracker.resetSessionState()

        let sheet = RNSScreen()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresentingController = nav

        tracker.reportWrapperRoute(
            name: "/wrapper-sheet",
            routeKey: "/sheet/1",
            attributes: nil,
            controller: sheet,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperNames, ["/wrapper-sheet"])

        nav.stubbedPresentedController = nil
        sheet.stubbedPresentingController = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "wrapper sheet dismissed after reset restores active SwiftUI claim")

        XCTAssertEqual(emitted.map(\.name), ["Home"])
        XCTAssertEqual(emitted.first?.isAuto, false)

        // Re-presenting the same retained wrapper sheet with the same routeKey must emit again.
        sheet.stubbedIsBeingDismissed = false
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresentingController = nav

        tracker.reportWrapperRoute(
            name: "/wrapper-sheet",
            routeKey: "/sheet/1",
            attributes: nil,
            controller: sheet,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperNames, ["/wrapper-sheet", "/wrapper-sheet"])

        nav.stubbedPresentedController = nil
        sheet.stubbedPresentingController = nil
        sheet.view.removeFromSuperview()
    }
    #endif

    func testWrapperRouteFailedEmissionRetriesOnceAutomaticallyAndStopsOnPersistentFailure() {
        let tracker = MPAutoScreenTracker()
        let host = CDVViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        var failRemaining = 1
        var receivedIds: [String?] = []
        tracker.configureWrapperEmitCallback { _, attrs, _, _, completion in
            receivedIds.append(attrs["screen_view_id"] as? String)
            if failRemaining > 0 {
                failRemaining -= 1
                completion(false)
            } else {
                completion(true)
            }
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/retry-transient",
            routeKey: "/retry/1",
            attributes: ["screen_view_id": "caller-retry-1"],
            controller: host,
            scene: window.windowScene
        )
        XCTAssertEqual(receivedIds, ["caller-retry-1"])

        drainMainQueue(description: "failed wrapper emission schedules one automatic retry")
        drainMainQueue(description: "successful retry does not loop")
        XCTAssertEqual(receivedIds, ["caller-retry-1", "caller-retry-1"])

        // Persistent failure must stop after one retry (initial + 1 retry).
        receivedIds.removeAll()
        failRemaining = 100
        tracker.reportWrapperRoute(
            name: "/retry-persistent",
            routeKey: "/retry/2",
            attributes: ["screen_view_id": "caller-retry-2"],
            controller: host,
            scene: window.windowScene
        )
        drainMainQueue(description: "persistent failure retries once")
        drainMainQueue(description: "persistent failure does not spin indefinitely")
        XCTAssertEqual(receivedIds, ["caller-retry-2", "caller-retry-2"])
    }

    func testPlainNavigationSuspendedClaimDoesNotRestoreBehindOverlayChainOptedOutModal() {
        let tracker = MPAutoScreenTracker()
        let leaf = SamplePresentingViewController()
        let nav = UINavigationController(rootViewController: leaf)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if leaf.view.superview == nil {
            leaf.view.frame = nav.view.bounds
            nav.view.addSubview(leaf.view)
        }
        nav.view.layoutIfNeeded()
        leaf.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-plain-nav-opted-out-chain-main",
            controller: leaf,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Main claim settles")
        emitted.removeAll()

        let nonblockingOverlay = RoktOverlayDismissableController()
        nonblockingOverlay.modalPresentationStyle = .custom
        nonblockingOverlay.view.frame = window.bounds
        window.addSubview(nonblockingOverlay.view)
        leaf.stubbedPresentedController = nonblockingOverlay
        nonblockingOverlay.stubbedPresenting = leaf

        let optedOutOverlay = RoktOverlayDismissableController()
        optedOutOverlay.modalPresentationStyle = .custom
        optedOutOverlay.view.frame = window.bounds
        window.addSubview(optedOutOverlay.view)
        nonblockingOverlay.stubbedPresentedController = optedOutOverlay
        optedOutOverlay.stubbedPresenting = nonblockingOverlay
        tracker.setNoTrack(true, for: optedOutOverlay)

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        leaf.stubbedPresentedController = sheet
        sheet.stubbedPresenting = leaf
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-plain-nav-opted-out-chain-sheet",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim settles")
        emitted.removeAll()

        // Restore overlay chain and dismiss sheet while optedOutOverlay covers leaf.
        leaf.stubbedPresentedController = nonblockingOverlay
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "sheet dismissed while opted-out overlay covers plain nav leaf")

        XCTAssertTrue(emitted.isEmpty)

        // Dismiss opted-out overlay -> suspended Main claim restores (non-auto).
        nonblockingOverlay.stubbedPresentedController = nil
        optedOutOverlay.view.removeFromSuperview()
        optedOutOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(optedOutOverlay)
        drainMainQueue(description: "opted-out overlay dismissed restores suspended Main claim")
        optedOutOverlay.stubbedPresenting = nil
        tracker.setNoTrack(false, for: optedOutOverlay)

        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.first?.isAuto, false)

        leaf.stubbedPresentedController = nil
        nonblockingOverlay.stubbedPresenting = nil
        nonblockingOverlay.view.removeFromSuperview()
    }

    func testNavigationHostSuspendedClaimDoesNotRestoreBehindTopChildOverlayChainOptedOutModal() {
        let tracker = MPAutoScreenTracker()
        let host = SamplePresentingViewController()
        let topChild = SamplePresentingViewController()
        let nav = UINavigationController(rootViewController: topChild)
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        host.addChild(nav)
        nav.view.frame = host.view.bounds
        host.view.addSubview(nav.view)
        nav.didMove(toParent: host)
        nav.view.layoutIfNeeded()
        topChild.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var emitted: [EmittedAutoScreenRecord] = []
        tracker.configureCallbacks(emitResolved: { name, attrs, _, _, completion in
            emitted.append(
                EmittedAutoScreenRecord(
                    name: name,
                    isAuto: (attrs["is_auto_page_view"] as? String) == "true",
                    mintedId: nil
                )
            )
            completion(true)
        })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Main",
            claimId: "claim-nav-overlay-opted-out-main",
            controller: host,
            scene: window.windowScene
        )
        emitted.removeAll()

        let nonblockingOverlay = RoktOverlayDismissableController()
        nonblockingOverlay.modalPresentationStyle = .custom
        nonblockingOverlay.view.frame = window.bounds
        window.addSubview(nonblockingOverlay.view)
        topChild.stubbedPresentedController = nonblockingOverlay
        nonblockingOverlay.stubbedPresenting = topChild

        let optedOutOverlay = RoktOverlayDismissableController()
        optedOutOverlay.modalPresentationStyle = .custom
        optedOutOverlay.view.frame = window.bounds
        window.addSubview(optedOutOverlay.view)
        nonblockingOverlay.stubbedPresentedController = optedOutOverlay
        optedOutOverlay.stubbedPresenting = nonblockingOverlay
        tracker.setNoTrack(true, for: optedOutOverlay)

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        host.stubbedPresentedController = sheet
        sheet.stubbedPresenting = host
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-nav-overlay-opted-out-sheet",
            controller: sheet,
            scene: window.windowScene
        )
        emitted.removeAll()

        host.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()
        sheet.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(sheet)
        drainMainQueue(description: "nav host sheet dismissed with opted-out overlay on top child")

        XCTAssertTrue(emitted.isEmpty)

        nonblockingOverlay.stubbedPresentedController = nil
        optedOutOverlay.view.removeFromSuperview()
        optedOutOverlay.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(optedOutOverlay)
        drainMainQueue(description: "opted-out overlay dismissed on top child restores Main")
        optedOutOverlay.stubbedPresenting = nil
        tracker.setNoTrack(false, for: optedOutOverlay)

        XCTAssertEqual(emitted.map(\.name), ["Main"])
        XCTAssertEqual(emitted.last?.isAuto, false)

        topChild.stubbedPresentedController = nil
        nonblockingOverlay.stubbedPresenting = nil
        nonblockingOverlay.view.removeFromSuperview()
    }

    func testWrapperHostWithoutRouteLogsSingleDebugWarningAfterDelayAndResetsPerSession() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains("no wrapper route has been reported") {
                debugWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { false })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        XCTAssertTrue(debugWarnings.isEmpty)

        let firstWait = expectation(description: "wait for missing wrapper route debug warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            firstWait.fulfill()
        }
        wait(for: [firstWait], timeout: 2.0)

        XCTAssertEqual(debugWarnings.count, 1)
        XCTAssertTrue(debugWarnings.first?.contains("navigation tracking helper") == true)

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let secondWait = expectation(description: "verify no duplicate warning in same session")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            secondWait.fulfill()
        }
        wait(for: [secondWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 1)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let resetWait = expectation(description: "wait for warning in new session")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            resetWait.fulfill()
        }
        wait(for: [resetWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 2)
    }

    func testWrapperHostMissingRouteWarningSuppressedWhenRouteArrivesOrFlagOffOrExcluded() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains("no wrapper route has been reported") {
                debugWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { false })
        tracker.configureWrapperEmitCallback { _, _, _, _, completion in completion(true) }

        tracker.setEnabled(false, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let disabledWait = expectation(description: "verify disabled flag suppresses warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            disabledWait.fulfill()
        }
        wait(for: [disabledWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        tracker.reportWrapperRoute(
            name: "/home",
            routeKey: "/home-1",
            attributes: nil,
            controller: host,
            scene: window.windowScene
        )

        let routeWait = expectation(description: "verify route arrival suppresses warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            routeWait.fulfill()
        }
        wait(for: [routeWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.setNoTrack(true, for: host)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)

        let excludedWait = expectation(description: "verify excluded host suppresses warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            excludedWait.fulfill()
        }
        wait(for: [excludedWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)
    }

    func testWrapperSheetReappearanceDoesNotEmitUnderlyingNativeScreen() {
        let tracker = MPAutoScreenTracker()
        let home = SamplePresentingViewController()
        let window = makeTestWindow(rootViewController: home)
        defer {
            home.stubbedPresentedController = nil
            teardownWindow(window)
        }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains("no wrapper route has been reported") {
                debugWarnings.append(message)
            }
        }

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emit: { name, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: home, scene: window.windowScene)
        XCTAssertEqual(nativeEmitted, ["SamplePresentingViewController"])

        let sheet = RNSScreen()
        #if !os(tvOS)
        sheet.modalPresentationStyle = .pageSheet
        #else
        sheet.modalPresentationStyle = .overCurrentContext
        #endif
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        home.stubbedPresentedController = sheet
        sheet.stubbedPresentingController = home

        tracker.reportWrapperRoute(
            name: "/sheet",
            routeKey: "/sheet-1",
            attributes: nil,
            controller: sheet,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/sheet"])

        tracker.handleViewDidAppear(sheet)
        drainMainQueue(description: "wrapper sheet reappearance does not emit native presenter")
        XCTAssertEqual(nativeEmitted, ["SamplePresentingViewController"])
        XCTAssertEqual(wrapperEmitted, ["/sheet"])
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.handleViewDidAppear(sheet)
        let warnWait = expectation(description: "wrapper sheet without route warns without emitting native presenter")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            warnWait.fulfill()
        }
        wait(for: [warnWait], timeout: 2.0)
        XCTAssertEqual(nativeEmitted, ["SamplePresentingViewController"])
        XCTAssertEqual(debugWarnings.count, 1)
    }

    func testEarlyPlacementWaitForViewDidAppearAndTimeoutAndDisappear() {
        MPAutoScreenTracker.installAppearanceHooksIfNeeded()
        let vc = UIViewController()
        vc.viewDidDisappear(false)
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(vc))

        var appearResult: Bool?
        let appearExp = expectation(description: "waiter fires on viewDidAppear")
        MPAutoScreenTracker.wait(forViewDidAppear: vc, timeout: 1.0) { appeared in
            appearResult = appeared
            appearExp.fulfill()
        }
        DispatchQueue.main.async {
            vc.viewDidAppear(false)
        }
        wait(for: [appearExp], timeout: 2.0)
        XCTAssertEqual(appearResult, true)
        XCTAssertTrue(MPAutoScreenTracker.hasViewControllerAppeared(vc))

        vc.viewDidDisappear(false)
        XCTAssertFalse(MPAutoScreenTracker.hasViewControllerAppeared(vc))

        var timeoutResult: Bool?
        let timeoutExp = expectation(description: "waiter times out cleanly without appearing")
        MPAutoScreenTracker.wait(forViewDidAppear: vc, timeout: 0.05) { appeared in
            timeoutResult = appeared
            timeoutExp.fulfill()
        }
        wait(for: [timeoutExp], timeout: 2.0)
        XCTAssertEqual(timeoutResult, false)
    }

    func testEarlyPlacementResolveReturnsNilWhenAmbiguousOrOptedOutOrGenerationChanged() {
        let instance = MParticle.sharedInstance()
        guard let stateMachine = instance.stateMachine as? MPStateMachinePRIVATE else {
            XCTFail("Expected concrete MPStateMachinePRIVATE on MParticle.sharedInstance()")
            return
        }
        let wasOptOut = stateMachine.optOut
        defer { stateMachine.optOut = wasOptOut }

        stateMachine.optOut = true
        let optedOutExp = expectation(description: "opted-out placement returns nil")
        var optedOutId: String? = "sentinel"
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: stateMachine,
            capturedGeneration: stateMachine.screenViewIdGeneration()
        ) { resolved in
            optedOutId = resolved
            optedOutExp.fulfill()
        }
        wait(for: [optedOutExp], timeout: 2.0)
        XCTAssertNil(optedOutId)

        stateMachine.optOut = false
        let staleGen = stateMachine.screenViewIdGeneration()
        let staleExp = expectation(description: "stale generation returns nil")
        var staleId: String? = "sentinel"
        MPAutoScreenTracker.resolveEarlyPlacementScreenViewId(
            withStateMachine: stateMachine,
            capturedGeneration: staleGen
        ) { resolved in
            staleId = resolved
            staleExp.fulfill()
        }
        stateMachine.clearScreenViewIds()
        wait(for: [staleExp], timeout: 2.0)
        XCTAssertNil(staleId)
    }

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimDoesNotReemitUnrelatedWrapperRoute() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-unrelated-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles")

        let wrapperModal = RNSScreen()
        wrapperModal.view.frame = window.bounds
        window.addSubview(wrapperModal.view)
        nav.stubbedPresentedController = wrapperModal
        wrapperModal.stubbedPresentingController = nav

        tracker.reportWrapperRoute(
            name: "/wrapper-modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: wrapperModal,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])
        nativeEmitted.removeAll()

        nav.stubbedPresentedController = nil
        wrapperModal.stubbedPresentingController = nil
        wrapperModal.view.removeFromSuperview()
        hosting.addChild(wrapperModal)
        wrapperModal.view.frame = hosting.view.bounds
        hosting.view.addSubview(wrapperModal.view)
        wrapperModal.didMove(toParent: hosting)
        defer {
            wrapperModal.willMove(toParent: nil)
            wrapperModal.view.removeFromSuperview()
            wrapperModal.removeFromParent()
        }

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "Home claim restores without marking unrelated wrapper route pending")
        XCTAssertEqual(nativeEmitted, ["Home"])
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle does not re-emit unrelated wrapper route")
        XCTAssertEqual(nativeEmitted, ["Home"])
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimRollsBackWrapperReemitOnFailedClaimEmission() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var failHomeRestore = false
        var holdNextHomeRestore = false
        var heldHomeRestoreCompletion: ((Bool) -> Void)?
        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            if failHomeRestore && name == "Home" {
                completion(false)
            } else if holdNextHomeRestore && name == "Home" {
                holdNextHomeRestore = false
                heldHomeRestoreCompletion = completion
            } else {
                completion(true)
            }
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-rollback-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-rollback-wrapper",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends Home")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        tracker.reportWrapperRoute(
            name: "/host-wrapper",
            routeKey: "/host/1",
            attributes: nil,
            controller: hosting,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/host-wrapper"])
        nativeEmitted.removeAll()

        failHomeRestore = true
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "failed Home restore leaves wrapper route pending for explicit reports")
        XCTAssertEqual(nativeEmitted, ["Home"])

        tracker.reportWrapperRoute(
            name: "/host-wrapper",
            routeKey: "/host/1",
            attributes: nil,
            controller: hosting,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/host-wrapper", "/host-wrapper"])

        failHomeRestore = false
        holdNextHomeRestore = true
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        XCTAssertEqual(nativeEmitted, ["Home", "Home"])
        XCTAssertNotNil(heldHomeRestoreCompletion)

        tracker.reportWrapperRoute(
            name: "/host-wrapper",
            routeKey: "/host/1",
            attributes: nil,
            controller: hosting,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/host-wrapper", "/host-wrapper", "/host-wrapper"])

        heldHomeRestoreCompletion?(true)
        heldHomeRestoreCompletion = nil
        drainMainQueue(description: "in-flight Home restore completes after explicit wrapper report")

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle does not automatically re-emit owner wrapper route")
        XCTAssertEqual(wrapperEmitted, ["/host-wrapper", "/host-wrapper", "/host-wrapper"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimMarksContainingWrapperHostForReemit() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-container-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles inside container nav")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-container-wrapper",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends Home inside container nav")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        tracker.reportWrapperRoute(
            name: "/nav-wrapper",
            routeKey: "/nav/1",
            attributes: nil,
            controller: nav,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])
        nativeEmitted.removeAll()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "Home claim restore leaves containing nav wrapper route suppressed")
        XCTAssertEqual(nativeEmitted, ["Home"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle does not automatically re-emit containing nav wrapper route")
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.reportWrapperRoute(
            name: "/nav-wrapper",
            routeKey: "/nav/1",
            attributes: nil,
            controller: nav,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper", "/nav-wrapper"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimClearsInnerWrapperReemitWhenSheetHasClaim() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("MixedPage")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        let embeddedWrapper = RNSScreen()
        hosting.addChild(embeddedWrapper)
        embeddedWrapper.view.frame = hosting.view.bounds
        hosting.view.addSubview(embeddedWrapper.view)
        embeddedWrapper.didMove(toParent: hosting)
        defer {
            embeddedWrapper.willMove(toParent: nil)
            embeddedWrapper.view.removeFromSuperview()
            embeddedWrapper.removeFromParent()
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/embedded",
            routeKey: "/embedded/1",
            attributes: nil,
            controller: embeddedWrapper,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.claimSwiftUIScreen(
            name: "MixedPage",
            claimId: "claim-mixed-page",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "MixedPage claim settles over embedded wrapper")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-with-own-screen",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends MixedPage and marks wrapper pending")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "closing sheet restores MixedPage and clears inner wrapper reemit")
        XCTAssertEqual(nativeEmitted, ["MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle emits no new view")
        XCTAssertEqual(nativeEmitted, ["MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        let secondSheet = SampleDismissableSheetController()
        secondSheet.view.frame = window.bounds
        window.addSubview(secondSheet.view)
        nav.stubbedPresentedController = secondSheet
        secondSheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-with-own-screen-2",
            controller: secondSheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "second sheet claim suspends MixedPage again")

        nav.stubbedPresentedController = nil
        secondSheet.stubbedPresenting = nil
        secondSheet.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "closing second sheet restores MixedPage again")
        XCTAssertEqual(nativeEmitted, ["MixedPage", "MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle after second sheet still emits no wrapper view")
        XCTAssertEqual(nativeEmitted, ["MixedPage", "MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.reportWrapperRoute(
            name: "/embedded",
            routeKey: "/embedded/1",
            attributes: nil,
            controller: embeddedWrapper,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/embedded", "/embedded"])

        tracker.claimSwiftUIScreen(
            name: "MixedPage",
            claimId: "claim-mixed-page-2",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "MixedPage re-claims over explicitly re-emitted wrapper")

        let thirdSheet = SampleDismissableSheetController()
        thirdSheet.view.frame = window.bounds
        window.addSubview(thirdSheet.view)
        nav.stubbedPresentedController = thirdSheet
        thirdSheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-with-own-screen-3",
            controller: thirdSheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "third sheet claim suspends MixedPage")

        nav.stubbedPresentedController = nil
        thirdSheet.stubbedPresenting = nil
        thirdSheet.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "closing third sheet restores MixedPage and clears inner wrapper reemit")
        XCTAssertEqual(nativeEmitted, ["MixedPage", "MixedPage", "MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded", "/embedded"])

        tracker.releaseSwiftUIScreenClaim(
            name: "MixedPage",
            claimId: "claim-mixed-page-2",
            for: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "releasing restored MixedPage re-arms inner wrapper route")
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "inner wrapper re-emits after restored claim release")
        XCTAssertEqual(wrapperEmitted, ["/embedded", "/embedded", "/embedded"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimRollsBackInnerWrapperReemitOnFailure() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("MixedPage")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        let embeddedWrapper = RNSScreen()
        hosting.addChild(embeddedWrapper)
        embeddedWrapper.view.frame = hosting.view.bounds
        hosting.view.addSubview(embeddedWrapper.view)
        embeddedWrapper.didMove(toParent: hosting)
        defer {
            embeddedWrapper.willMove(toParent: nil)
            embeddedWrapper.view.removeFromSuperview()
            embeddedWrapper.removeFromParent()
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var failMixedPageRestore = false
        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            if failMixedPageRestore && name == "MixedPage" {
                completion(false)
            } else {
                completion(true)
            }
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/embedded",
            routeKey: "/embedded/1",
            attributes: nil,
            controller: embeddedWrapper,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.claimSwiftUIScreen(
            name: "MixedPage",
            claimId: "claim-mixed-page-rollback",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "MixedPage claim settles over embedded wrapper")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-rollback",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends MixedPage and marks wrapper pending")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        failMixedPageRestore = true
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "failed MixedPage restore keeps inner wrapper needsReemit pending")
        XCTAssertEqual(nativeEmitted, ["MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.releaseSwiftUIScreenClaim(
            name: "MixedPage",
            claimId: "claim-mixed-page-rollback",
            for: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "releasing failed claim preserves wrapper route with restored needsReemit")

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "wrapper route re-emits after rollback restored needsReemit")
        XCTAssertEqual(wrapperEmitted, ["/embedded", "/embedded"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimKeepsOuterWrapperReemitWhenSheetHasClaim() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/nav-wrapper",
            routeKey: "/nav/1",
            attributes: nil,
            controller: nav,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-outer-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "Home claim settles inside nav wrapper")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-outer-wrapper",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends Home and keeps outer wrapper pending")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "Home claim restores with outer wrapper suppressed while Home is current")
        XCTAssertEqual(nativeEmitted, ["Home"])
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "outer wrapper route does not replace current Home claim")
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.releaseSwiftUIScreenClaim(
            name: "Home",
            claimId: "claim-home-outer-wrapper",
            for: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "releasing Home claim allows outer wrapper route to re-emit")
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "outer wrapper route re-emits after Home claim is released")
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper", "/nav-wrapper"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testReleasingRestoredSwiftUIClaimRearmsContainingWrapperHost() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-release-container-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles inside container nav")

        let sheet = SampleDismissableSheetController()
        sheet.view.frame = window.bounds
        window.addSubview(sheet.view)
        nav.stubbedPresentedController = sheet
        sheet.stubbedPresenting = nav
        tracker.claimSwiftUIScreen(
            name: "Sheet",
            claimId: "claim-sheet-release-container-wrapper",
            controller: sheet,
            scene: window.windowScene
        )
        drainMainQueue(description: "Sheet claim suspends Home inside container nav")

        nav.stubbedPresentedController = nil
        sheet.stubbedPresenting = nil
        sheet.view.removeFromSuperview()

        tracker.reportWrapperRoute(
            name: "/nav-wrapper",
            routeKey: "/nav/1",
            attributes: nil,
            controller: nav,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])
        nativeEmitted.removeAll()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "Home claim restore leaves containing nav wrapper route suppressed")
        XCTAssertEqual(nativeEmitted, ["Home"])
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "subsequent settle does not auto re-emit while Home claim is active")
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper"])

        tracker.releaseSwiftUIScreenClaim(
            name: "Home",
            claimId: "claim-home-release-container-wrapper",
            for: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "releasing restored Home claim lets containing nav wrapper route re-emit")
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "containing nav wrapper route re-emits after restored claim release")
        XCTAssertEqual(wrapperEmitted, ["/nav-wrapper", "/nav-wrapper"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testRestoringSuspendedSwiftUIClaimDoesNotClearNativeLeafWrapperReemit() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("MixedPage")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        let embeddedWrapper = RNSScreen()
        hosting.addChild(embeddedWrapper)
        embeddedWrapper.view.frame = hosting.view.bounds
        hosting.view.addSubview(embeddedWrapper.view)
        embeddedWrapper.didMove(toParent: hosting)
        defer {
            embeddedWrapper.willMove(toParent: nil)
            embeddedWrapper.view.removeFromSuperview()
            embeddedWrapper.removeFromParent()
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.reportWrapperRoute(
            name: "/embedded",
            routeKey: "/embedded/1",
            attributes: nil,
            controller: embeddedWrapper,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.claimSwiftUIScreen(
            name: "MixedPage",
            claimId: "claim-mixed-page-native-leaf",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "MixedPage claim settles over embedded wrapper")

        let nativeModal = SampleDismissableSheetController()
        nativeModal.view.frame = window.bounds
        window.addSubview(nativeModal.view)
        nav.stubbedPresentedController = nativeModal
        nativeModal.stubbedPresenting = nav
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "native leaf modal suspends MixedPage and marks wrapper non-claim pending")
        XCTAssertEqual(nativeEmitted, ["SampleDismissableSheetController"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        nav.stubbedPresentedController = nil
        nativeModal.stubbedPresenting = nil
        nativeModal.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "MixedPage restore preserves embedded wrapper needsReemit")
        XCTAssertEqual(nativeEmitted, ["SampleDismissableSheetController", "MixedPage"])
        XCTAssertEqual(wrapperEmitted, ["/embedded"])

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "embedded wrapper does not replace current MixedPage claim")
        XCTAssertEqual(wrapperEmitted, ["/embedded"])
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testDismissingWrapperHostWithAllowExplicitReemitPreservesPendingReplay() {
        let tracker = MPAutoScreenTracker()
        let hosting = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = SampleDismissableNavController(rootViewController: hosting)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        if hosting.view.superview == nil {
            hosting.view.frame = nav.view.bounds
            nav.view.addSubview(hosting.view)
        }
        nav.view.layoutIfNeeded()
        hosting.view.layoutIfNeeded()
        window.layoutIfNeeded()

        var nativeEmitted: [String] = []
        var wrapperEmitted: [String] = []
        tracker.configureCallbacks(emitResolved: { name, _, _, _, completion in
            nativeEmitted.append(name)
            completion(true)
        })
        tracker.configureWrapperEmitCallback { name, _, _, _, completion in
            wrapperEmitted.append(name)
            completion(true)
        }
        tracker.setEnabled(true, installSwizzles: false)

        tracker.claimSwiftUIScreen(
            name: "Home",
            claimId: "claim-home-dismiss-wrapper",
            controller: hosting,
            scene: window.windowScene
        )
        drainMainQueue(description: "initial Home claim settles")

        let wrapperModal = RNSScreen()
        wrapperModal.view.frame = window.bounds
        window.addSubview(wrapperModal.view)
        nav.stubbedPresentedController = wrapperModal
        wrapperModal.stubbedPresentingController = nav
        tracker.reportWrapperRoute(
            name: "/wrapper-modal",
            routeKey: "/modal/1",
            attributes: nil,
            controller: wrapperModal,
            scene: window.windowScene
        )
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])
        nativeEmitted.removeAll()

        nav.stubbedPresentedController = nil
        wrapperModal.stubbedPresentingController = nil
        wrapperModal.view.removeFromSuperview()

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "Home claim restore marks wrapper modal pending replay")
        XCTAssertEqual(nativeEmitted, ["Home"])
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])

        wrapperModal.stubbedIsBeingDismissed = true
        tracker.handleViewDidDisappear(wrapperModal)
        drainMainQueue(description: "dismissing wrapper host preserves pending replay instead of dropping route")
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal"])

        wrapperModal.stubbedIsBeingDismissed = false
        wrapperModal.view.frame = window.bounds
        window.addSubview(wrapperModal.view)
        nav.stubbedPresentedController = wrapperModal
        wrapperModal.stubbedPresentingController = nav
        defer {
            nav.stubbedPresentedController = nil
            wrapperModal.stubbedPresentingController = nil
            wrapperModal.view.removeFromSuperview()
        }

        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        drainMainQueue(description: "re-presenting wrapper modal replays preserved wrapper route")
        XCTAssertEqual(wrapperEmitted, ["/wrapper-modal", "/wrapper-modal"])
    }
    #endif

    #if canImport(SwiftUI)
    @available(iOS 13.0, tvOS 13.0, *)
    func testSwiftUIHostingControllerWithoutClaimLogsSingleDebugWarningAfterDelayAndResetsPerSession() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: AnyView(Text("Home")))
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.08
        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .warning
        MParticle.sharedInstance().customLogger = { message in
            if message.contains(".mpScreen") {
                debugWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { false })
        tracker.setEnabled(true, installSwizzles: false)

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let warningLevelWait = expectation(description: "verify warning log level suppresses debug warning without latching")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            warningLevelWait.fulfill()
        }
        wait(for: [warningLevelWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        MParticle.sharedInstance().logLevel = .debug
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let earlyWait = expectation(description: "verify warning waits for grace period")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            earlyWait.fulfill()
        }
        wait(for: [earlyWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        let firstWait = expectation(description: "wait for missing mpScreen debug warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            firstWait.fulfill()
        }
        wait(for: [firstWait], timeout: 2.0)

        XCTAssertEqual(debugWarnings.count, 1)
        XCTAssertTrue(debugWarnings.first?.contains(".mpScreen") == true)

        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let secondWait = expectation(description: "verify no duplicate SwiftUI warning in same session")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            secondWait.fulfill()
        }
        wait(for: [secondWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 1)

        tracker.resetSessionState()
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)
        let resetWait = expectation(description: "wait for SwiftUI warning in new session")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            resetWait.fulfill()
        }
        wait(for: [resetWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 2)

        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        let namedHost = UIHostingController(rootView: SampleSwiftUIRootView())
        let namedWindow = makeTestWindow(rootViewController: namedHost)
        defer { teardownWindow(namedWindow) }
        tracker.evaluateVisibleScreenNow(root: namedHost, scene: namedWindow.windowScene)
        let namedWait = expectation(description: "verify named hosting controller without claim logs no SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            namedWait.fulfill()
        }
        wait(for: [namedWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 2)
    }

    @available(iOS 13.0, tvOS 13.0, *)
    func testSwiftUIHostingControllerMissingScreenWarningSuppressedByFlagClaimNoTrackManualLatchAndNavigation() {
        let tracker = MPAutoScreenTracker()
        let host = UIHostingController(rootView: AnyView(Text("Home")))
        let nav = UINavigationController(rootViewController: host)
        let window = makeTestWindow(rootViewController: nav)
        defer { teardownWindow(window) }
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var debugWarnings: [String] = []
        var manualLatched = false
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains(".mpScreen") {
                debugWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { manualLatched })

        tracker.setEnabled(false, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        let disabledWait = expectation(description: "verify disabled flag suppresses SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            disabledWait.fulfill()
        }
        wait(for: [disabledWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.setEnabled(true, installSwizzles: false)
        let committedToken = tracker.claimSwiftUIScreen(name: "Home", controller: host, scene: window.windowScene)
        tracker.commitSwiftUIScreenClaim(token: committedToken, controller: host, scene: window.windowScene)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        let activeClaimWait = expectation(description: "verify committed claim suppresses SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            activeClaimWait.fulfill()
        }
        wait(for: [activeClaimWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        tracker.claimSwiftUIScreen(name: "Home", controller: host, scene: window.windowScene)
        let lateClaimWait = expectation(description: "verify claim arriving before delay cancels SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            lateClaimWait.fulfill()
        }
        wait(for: [lateClaimWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        tracker.setNoTrack(true, for: host)
        let noTrackWait = expectation(description: "verify noTrack suppresses SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            noTrackWait.fulfill()
        }
        wait(for: [noTrackWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        tracker.setNoTrack(false, for: host)
        tracker.resetAllState()
        manualLatched = false
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        manualLatched = true
        let latchWait = expectation(description: "verify manual latch suppresses SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            latchWait.fulfill()
        }
        wait(for: [latchWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        manualLatched = false
        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        let detail = SamplePartnerDetailViewController()
        nav.pushViewController(detail, animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        let navWait = expectation(description: "verify navigating away before delay cancels SwiftUI warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            navWait.fulfill()
        }
        wait(for: [navWait], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)

        nav.popViewController(animated: false)
        nav.view.layoutIfNeeded()
        window.layoutIfNeeded()
        tracker.resetAllState()
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: nav, scene: window.windowScene)
        let controlWait = expectation(description: "verify unclaimed host in navigation controller logs warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            controlWait.fulfill()
        }
        wait(for: [controlWait], timeout: 2.0)
        XCTAssertEqual(debugWarnings.count, 1)
    }
    #endif

    func testNativeViewControllerDoesNotTriggerSwiftUIMissingScreenWarning() {
        let tracker = MPAutoScreenTracker()
        let native = SamplePartnerHomeViewController()
        let window = makeTestWindow(rootViewController: native)
        defer { teardownWindow(window) }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var debugWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains(".mpScreen") || message.contains("no wrapper route has been reported") {
                debugWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { false })
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: native, scene: window.windowScene)

        let waitExpectation = expectation(description: "verify native controller does not trigger missing helper warnings")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            waitExpectation.fulfill()
        }
        wait(for: [waitExpectation], timeout: 2.0)
        XCTAssertTrue(debugWarnings.isEmpty)
    }

    func testWrapperHostLogsWrapperWarningWithoutSwiftUIMissingScreenWarning() {
        let tracker = MPAutoScreenTracker()
        let host = FlutterViewController()
        let window = makeTestWindow(rootViewController: host)
        defer { teardownWindow(window) }

        let previousDelay = MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride
        let previousLevel = MParticle.sharedInstance().logLevel
        let previousLogger = MParticle.sharedInstance().customLogger
        defer {
            MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = previousDelay
            MParticle.sharedInstance().logLevel = previousLevel
            MParticle.sharedInstance().customLogger = previousLogger
        }

        MPAutoScreenTracker.wrapperMissingRouteWarningDelayOverride = 0.05
        var wrapperWarnings: [String] = []
        var swiftUIWarnings: [String] = []
        MParticle.sharedInstance().logLevel = .debug
        MParticle.sharedInstance().customLogger = { message in
            if message.contains("no wrapper route has been reported") {
                wrapperWarnings.append(message)
            }
            if message.contains(".mpScreen") {
                swiftUIWarnings.append(message)
            }
        }

        tracker.configureCallbacks(isOptedOut: { false }, isManualLatched: { false })
        tracker.setEnabled(true, installSwizzles: false)
        tracker.evaluateVisibleScreenNow(root: host, scene: window.windowScene)

        let waitExpectation = expectation(description: "verify wrapper host logs only wrapper warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            waitExpectation.fulfill()
        }
        wait(for: [waitExpectation], timeout: 2.0)
        XCTAssertEqual(wrapperWarnings.count, 1)
        XCTAssertTrue(swiftUIWarnings.isEmpty)
    }
}
