import UIKit
import XCTest
@testable import mParticle_Apple_SDK_Swift

@objc(RoktOverlayTestViewController)
private final class RoktOverlayTestViewController: UIViewController {
    weak var stubPresenting: UIViewController?

    override var presentingViewController: UIViewController? {
        stubPresenting ?? super.presentingViewController
    }
}

final class MPScreenViewIdTests: XCTestCase {
    private var now: TimeInterval = 100.0

    override func setUp() {
        super.setUp()
        now = 100.0
    }

    func testExactControllerIdentityAndPendingAdoptionBoundary() {
        let vcA = UIViewController()
        let vcB = UIViewController()
        var currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { currentSnapshot }
        )

        let reservedA = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(reservedA)

        // Adopted at exact 2,000 ms boundary on the same controller.
        now += 2.0
        let adoptedA = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertEqual(reservedA, adoptedA)
        XCTAssertEqual(reservedA, manager.currentScreenViewId())

        // Different controller never reuses vcA's ID.
        currentSnapshot = MPScreenSnapshot(controller: vcB, scene: nil, isOverlay: false)
        let reservedB = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(reservedB)
        XCTAssertNotEqual(reservedA, reservedB)

        // Expires at 2,001 ms.
        now += 2.001
        let mintedAfterExpiry = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(mintedAfterExpiry)
        XCTAssertNotEqual(reservedB, mintedAfterExpiry)
    }

    func testUnresolvedEarlyCallOmitsInferredIdAndPreservesValidCallerId() {
        let vcA = UIViewController()
        var currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { currentSnapshot }
        )

        let boundA = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(boundA)

        // Early logScreenEvent: in viewDidLoad (unresolved snapshot).
        currentSnapshot = .unresolved
        XCTAssertNil(manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: false))
        XCTAssertEqual("caller-early-1", manager.mintOrAdoptScreenViewId(callerId: "caller-early-1", optOut: false))

        // Previous controller's state was not contaminated by the unbound call.
        currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        XCTAssertEqual(boundA, manager.currentScreenViewId())
    }

    func testOverlayReusesUnderlyingPartnerVisitAndOmitsWhenUnknown() {
        let partnerVC = UIViewController()
        var currentSnapshot = MPScreenSnapshot(controller: partnerVC, scene: nil, isOverlay: true)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { currentSnapshot }
        )

        // Overlay before any established partner visit omits inferred ID.
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: false))

        // Establish partner visit, then query during overlay.
        currentSnapshot = MPScreenSnapshot(controller: partnerVC, scene: nil, isOverlay: false)
        let partnerId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(partnerId)

        currentSnapshot = MPScreenSnapshot(controller: partnerVC, scene: nil, isOverlay: true)
        XCTAssertEqual(partnerId, manager.resolvePlacementScreenViewId(optOut: false))
    }

    func testSessionStartRetainsValidPendingAndClearDropsState() {
        let vcA = UIViewController()
        let snapshotA = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { snapshotA }
        )

        let reserved = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(reserved)

        now += 0.5
        manager.reconcileOnSessionStart(snapshot: snapshotA)
        let adopted = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertEqual(reserved, adopted)

        manager.clear()
        XCTAssertNil(manager.currentScreenViewId())
    }

    func testOptOutAndCallerIdValidation() {
        let vcA = UIViewController()
        let snapshotA = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { snapshotA }
        )

        XCTAssertNil(manager.mintOrAdoptScreenViewId(callerId: "caller-1", optOut: true))
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: true))

        XCTAssertNil(MPScreenViewIdManager.validatedCallerId("   "))
        XCTAssertNil(MPScreenViewIdManager.validatedCallerId(String(repeating: "a", count: 4097)))
        XCTAssertNotNil(MPScreenViewIdManager.validatedCallerId(String(repeating: "😀", count: 2048)))
        XCTAssertNil(MPScreenViewIdManager.validatedCallerId(String(repeating: "😀", count: 2049)))
        XCTAssertEqual("valid-id", MPScreenViewIdManager.validatedCallerId("valid-id"))
    }

    func testPlacementMintedIdStaysStablePastPendingWindowAndAcrossOverlay() {
        let vcA = UIViewController()
        var currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { currentSnapshot }
        )

        let firstPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(firstPlacementId)

        // Past the 2,000 ms pending window, another placement on the same visit keeps the same ID.
        now += 5.0
        XCTAssertEqual(firstPlacementId, manager.resolvePlacementScreenViewId(optOut: false))

        // An overlay over the same visit also reuses the bound ID after pending expiry.
        currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: true)
        XCTAssertEqual(firstPlacementId, manager.resolvePlacementScreenViewId(optOut: false))

        // A screen view after pending expiry still mints a fresh ID.
        currentSnapshot = MPScreenSnapshot(controller: vcA, scene: nil, isOverlay: false)
        let screenIdAfterExpiry = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(screenIdAfterExpiry)
        XCTAssertNotEqual(firstPlacementId, screenIdAfterExpiry)
    }

    func testUnresolvedLogScreenSuppressesNextUnboundPlacementOnly() {
        let vcEarly = UIViewController()
        let vcNext = UIViewController()
        var currentSnapshot: MPScreenSnapshot = .unresolved
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { currentSnapshot }
        )

        // Uploaded logScreen while unresolved suppresses inference for the next unbound controller.
        XCTAssertNil(manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))

        currentSnapshot = MPScreenSnapshot(controller: vcEarly, scene: nil, isOverlay: false)
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: false))
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: false))
        XCTAssertEqual("caller-explicit", manager.resolvePlacementScreenViewId(callerId: "caller-explicit", optOut: false))

        // A subsequent different controller is not suppressed.
        currentSnapshot = MPScreenSnapshot(controller: vcNext, scene: nil, isOverlay: false)
        XCTAssertNotNil(manager.resolvePlacementScreenViewId(optOut: false))

        // A resolved logScreen clears suppression for the controller it binds.
        currentSnapshot = .unresolved
        XCTAssertNil(manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))
        currentSnapshot = MPScreenSnapshot(controller: vcEarly, scene: nil, isOverlay: false)
        let boundEarly = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(boundEarly)
        XCTAssertEqual(boundEarly, manager.resolvePlacementScreenViewId(optOut: false))
    }

    func testUnresolvedNonUploadedScreenPreservesVisibleVisit() {
        let vcHome = UIViewController()
        let snapshotHome = MPScreenSnapshot(controller: vcHome, scene: nil, isOverlay: false)
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { snapshotHome }
        )

        let boundHome = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(boundHome)

        manager.clearForNonUploadedScreen(snapshot: .unresolved)
        XCTAssertEqual(boundHome, manager.currentScreenViewId(snapshot: snapshotHome))
        XCTAssertEqual(boundHome, manager.resolvePlacementScreenViewId(optOut: false, snapshot: snapshotHome))

        manager.clearForNonUploadedScreen(snapshot: snapshotHome)
        XCTAssertNil(manager.currentScreenViewId(snapshot: snapshotHome))
    }

    func testResolveFromRootSucceedsInViewDidAppearForPushedAndPresentedControllers() {
        final class TrackingViewController: UIViewController {
            var simulatedIsBeingPresented = false
            var simulatedIsBeingDismissed = false
            var onDidAppear: ((UIViewController) -> Void)?

            override var isBeingPresented: Bool {
                simulatedIsBeingPresented || super.isBeingPresented
            }

            override var isBeingDismissed: Bool {
                simulatedIsBeingDismissed || super.isBeingDismissed
            }

            override func viewDidAppear(_ animated: Bool) {
                super.viewDidAppear(animated)
                onDidAppear?(self)
            }
        }

        let navWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let rootVC = UIViewController()
        let nav = UINavigationController(rootViewController: rootVC)
        navWindow.rootViewController = nav
        navWindow.makeKeyAndVisible()
        navWindow.layoutIfNeeded()
        defer {
            navWindow.isHidden = true
            navWindow.rootViewController = nil
        }

        let pushExpectation = expectation(description: "pushed controller viewDidAppear resolves")
        var resolvedPushedController: UIViewController?
        let pushedVC = TrackingViewController()
        pushedVC.onDidAppear = { controller in
            resolvedPushedController = MPScreenViewIdManager.resolveFromRoot(nav, scene: nil).controller
            XCTAssertTrue(resolvedPushedController === controller)
            pushExpectation.fulfill()
        }
        nav.pushViewController(pushedVC, animated: false)
        wait(for: [pushExpectation], timeout: 5.0)
        XCTAssertTrue(resolvedPushedController === pushedVC)

        pushedVC.simulatedIsBeingDismissed = true
        XCTAssertNil(MPScreenViewIdManager.resolveFromRoot(nav, scene: nil).controller)
        pushedVC.simulatedIsBeingDismissed = false

        final class PresentingViewController: UIViewController {
            var stubPresentedViewController: UIViewController?

            override var presentedViewController: UIViewController? {
                stubPresentedViewController ?? super.presentedViewController
            }
        }

        let presentWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let presenter = PresentingViewController()
        presentWindow.rootViewController = presenter
        presentWindow.makeKeyAndVisible()
        presentWindow.layoutIfNeeded()
        defer {
            presenter.stubPresentedViewController = nil
            presentWindow.isHidden = true
            presentWindow.rootViewController = nil
        }

        var resolvedPresentedController: UIViewController?
        let presentedVC = TrackingViewController()
        presentedVC.simulatedIsBeingPresented = true
        #if os(iOS)
        presentedVC.modalPresentationStyle = .pageSheet
        #else
        presentedVC.modalPresentationStyle = .fullScreen
        #endif
        presentedVC.loadViewIfNeeded()
        presentWindow.addSubview(presentedVC.view)
        presenter.stubPresentedViewController = presentedVC
        presentedVC.onDidAppear = { controller in
            resolvedPresentedController = MPScreenViewIdManager.resolveFromRoot(presenter, scene: nil).controller
            XCTAssertTrue(resolvedPresentedController === controller)
        }
        presentedVC.beginAppearanceTransition(true, animated: false)
        presentedVC.endAppearanceTransition()
        XCTAssertTrue(resolvedPresentedController === presentedVC)

        presentedVC.simulatedIsBeingDismissed = true
        XCTAssertTrue(MPScreenViewIdManager.resolveFromRoot(presenter, scene: nil).controller === presenter)
        presentedVC.view.removeFromSuperview()
    }

    func testResolveFromRootTreatsTwoPageLayoutAsAmbiguous() {
        final class StubPageViewController: UIPageViewController {
            var stubViewControllers: [UIViewController]?

            override var viewControllers: [UIViewController]? {
                stubViewControllers ?? super.viewControllers
            }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let pageVC = StubPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        let firstPage = UIViewController()
        let secondPage = UIViewController()
        window.rootViewController = pageVC
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        defer {
            pageVC.stubViewControllers = nil
            firstPage.view.removeFromSuperview()
            secondPage.view.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
        }

        firstPage.loadViewIfNeeded()
        secondPage.loadViewIfNeeded()
        window.addSubview(firstPage.view)
        window.addSubview(secondPage.view)

        pageVC.stubViewControllers = [firstPage]
        XCTAssertTrue(MPScreenViewIdManager.resolveFromRoot(pageVC, scene: nil).controller === firstPage)

        pageVC.stubViewControllers = [firstPage, secondPage]
        let ambiguousSnapshot = MPScreenViewIdManager.resolveFromRoot(pageVC, scene: nil)
        XCTAssertFalse(ambiguousSnapshot.isResolved)
        XCTAssertTrue(ambiguousSnapshot.isAmbiguous)
        XCTAssertNil(ambiguousSnapshot.controller)

        // Logging on an ambiguous spread does not suppress an unrelated next screen's placement.
        var activeSnapshot = ambiguousSnapshot
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { activeSnapshot }
        )
        XCTAssertNil(manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false))
        XCTAssertNil(manager.resolvePlacementScreenViewId(optOut: false))

        let unrelatedVC = UIViewController()
        activeSnapshot = MPScreenSnapshot(controller: unrelatedVC, scene: nil, isOverlay: false)
        XCTAssertNotNil(manager.resolvePlacementScreenViewId(optOut: false))

        // An overlay over a two-page modal does not fall through to the underlying screen behind the modal.
        final class StubRootViewController: UIViewController {
            var stubPresented: UIViewController?

            override var presentedViewController: UIViewController? {
                stubPresented ?? super.presentedViewController
            }
        }
        final class StubModalPageViewController: UIPageViewController {
            var stubViewControllers: [UIViewController]?
            var stubPresented: UIViewController?
            weak var stubPresenting: UIViewController?

            override var viewControllers: [UIViewController]? {
                stubViewControllers ?? super.viewControllers
            }

            override var presentedViewController: UIViewController? {
                stubPresented ?? super.presentedViewController
            }

            override var presentingViewController: UIViewController? {
                stubPresenting ?? super.presentingViewController
            }
        }
        let baseScreen = StubRootViewController()
        let modalPageVC = StubModalPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        let overlayVC = RoktOverlayTestViewController()
        XCTAssertTrue(MPScreenViewIdManager.isOverlayViewController(overlayVC))
        baseScreen.loadViewIfNeeded()
        modalPageVC.stubViewControllers = [firstPage, secondPage]
        modalPageVC.stubPresenting = baseScreen
        modalPageVC.stubPresented = overlayVC
        overlayVC.stubPresenting = modalPageVC
        baseScreen.stubPresented = modalPageVC
        defer {
            baseScreen.stubPresented = nil
            modalPageVC.stubPresented = nil
            modalPageVC.stubPresenting = nil
            modalPageVC.stubViewControllers = nil
            overlayVC.stubPresenting = nil
        }

        let overlaySnapshot = MPScreenViewIdManager.resolveFromRoot(baseScreen, scene: nil)
        XCTAssertFalse(overlaySnapshot.isResolved)
        XCTAssertTrue(overlaySnapshot.isAmbiguous)
        XCTAssertNil(overlaySnapshot.controller)
    }

    func testScopedPlacementScreenViewIdNesting() {
        let manager = MPScreenViewIdManager()
        XCTAssertNil(manager.currentScopedPlacementScreenViewId())
        manager.withScopedPlacementScreenViewId("outer-id") {
            XCTAssertEqual("outer-id", manager.currentScopedPlacementScreenViewId())
            manager.withScopedPlacementScreenViewId("inner-id") {
                XCTAssertEqual("inner-id", manager.currentScopedPlacementScreenViewId())
            }
            XCTAssertEqual("outer-id", manager.currentScopedPlacementScreenViewId())
        }
        XCTAssertNil(manager.currentScopedPlacementScreenViewId())
    }
}
