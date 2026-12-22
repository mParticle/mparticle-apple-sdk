#if canImport(SwiftUI)
import SwiftUI
#endif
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

    func testChildControllerSnapshotMatchesRootPlacementSnapshotInBothDirections() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let rootHost = UIViewController()
        let childNav = UINavigationController()
        let childHost = UIViewController()
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(childNav)
        childNav.view.frame = rootHost.view.bounds
        rootHost.view.addSubview(childNav.view)
        childNav.didMove(toParent: rootHost)
        childNav.setViewControllers([childHost], animated: false)
        childHost.loadViewIfNeeded()
        window.layoutIfNeeded()
        defer {
            childNav.willMove(toParent: nil)
            childNav.view.removeFromSuperview()
            childNav.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil) }
        )

        // Claim first, then placement resolves via root visible snapshot.
        let claimSnapshot = MPScreenViewIdManager.snapshot(for: childHost, scene: nil)
        let rootSnapshot = MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil)
        XCTAssertTrue(claimSnapshot.controller === rootHost)
        XCTAssertTrue(claimSnapshot.scene === rootSnapshot.scene)
        let claimedId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: claimSnapshot)
        XCTAssertNotNil(claimedId)
        let placementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertEqual(claimedId, placementId)

        // Placement first, then child-host claim adopts the pending placement ID.
        manager.clear()
        let pendingPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(pendingPlacementId)
        let adoptedId = manager.mintOrAdoptScreenViewId(
            callerId: nil,
            optOut: false,
            snapshot: MPScreenViewIdManager.snapshot(for: childHost, scene: nil)
        )
        XCTAssertEqual(pendingPlacementId, adoptedId)
    }

    func testChildControllerBehindUnrelatedPresentedModalDoesNotBindToModal() {
        final class StubPresentingRootViewController: UIViewController {
            var stubPresented: UIViewController?

            override var presentedViewController: UIViewController? {
                stubPresented ?? super.presentedViewController
            }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let rootHost = StubPresentingRootViewController()
        let childHost = UIViewController()
        let modalVC = UIViewController()
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(childHost)
        childHost.view.frame = rootHost.view.bounds
        rootHost.view.addSubview(childHost.view)
        childHost.didMove(toParent: rootHost)

        modalVC.loadViewIfNeeded()
        window.addSubview(modalVC.view)
        rootHost.stubPresented = modalVC
        defer {
            rootHost.stubPresented = nil
            modalVC.view.removeFromSuperview()
            childHost.willMove(toParent: nil)
            childHost.view.removeFromSuperview()
            childHost.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let snapshot = MPScreenViewIdManager.snapshot(for: childHost, scene: nil)
        XCTAssertTrue(snapshot.controller === childHost)
    }

    func testPartnerChildClaimWhileOverlayPresentedStillMintsId() {
        final class StubPresentingRootViewController: UIViewController {
            var stubPresented: UIViewController?

            override var presentedViewController: UIViewController? {
                stubPresented ?? super.presentedViewController
            }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let rootHost = StubPresentingRootViewController()
        let childHost = UIViewController()
        let overlayVC = RoktOverlayTestViewController()
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(childHost)
        childHost.view.frame = rootHost.view.bounds
        rootHost.view.addSubview(childHost.view)
        childHost.didMove(toParent: rootHost)

        overlayVC.loadViewIfNeeded()
        window.addSubview(overlayVC.view)
        overlayVC.stubPresenting = rootHost
        rootHost.stubPresented = overlayVC
        defer {
            rootHost.stubPresented = nil
            overlayVC.stubPresenting = nil
            overlayVC.view.removeFromSuperview()
            childHost.willMove(toParent: nil)
            childHost.view.removeFromSuperview()
            childHost.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let snapshot = MPScreenViewIdManager.snapshot(for: childHost, scene: nil)
        XCTAssertTrue(snapshot.controller === rootHost)
        XCTAssertFalse(snapshot.isOverlay)

        let manager = MPScreenViewIdManager(clock: { self.now })
        let mintedId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: snapshot)
        XCTAssertNotNil(mintedId)
    }

    #if canImport(SwiftUI)
    func testOuterHostingControllerClaimMatchesNestedContainerPlacementScreenViewId() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let rootHost = UIHostingController(rootView: Text("Root"))
        let childNav = UINavigationController()
        let childHost = UIHostingController(rootView: Text("Child"))
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(childNav)
        childNav.view.frame = rootHost.view.bounds
        rootHost.view.addSubview(childNav.view)
        childNav.didMove(toParent: rootHost)
        childNav.setViewControllers([childHost], animated: false)
        childHost.loadViewIfNeeded()
        window.layoutIfNeeded()
        defer {
            childNav.willMove(toParent: nil)
            childNav.view.removeFromSuperview()
            childNav.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil) }
        )

        // Outer .mpScreen claim on rootHost adopts nested childHost so placement shares the same ID.
        let claimSnapshot = MPScreenViewIdManager.snapshot(for: rootHost, scene: nil)
        XCTAssertTrue(claimSnapshot.controller === childHost)
        let claimedId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: claimSnapshot)
        XCTAssertNotNil(claimedId)
        let placementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertEqual(claimedId, placementId)
    }

    func testHostingControllerWithExpandedSplitViewFallsBackToHostSnapshot() {
        final class ExpandedSplitViewController: UISplitViewController {
            override var isCollapsed: Bool { false }
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 768))
        let rootHost = UIHostingController(rootView: Text("SplitRoot"))
        let split = ExpandedSplitViewController()
        let sidebar = UIViewController()
        let detail = UIViewController()
        split.viewControllers = [sidebar, detail]
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(split)
        split.view.frame = rootHost.view.bounds
        rootHost.view.addSubview(split.view)
        split.didMove(toParent: rootHost)
        window.layoutIfNeeded()
        defer {
            split.willMove(toParent: nil)
            split.view.removeFromSuperview()
            split.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let snapshot = MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil)
        XCTAssertTrue(snapshot.controller === rootHost)
        XCTAssertFalse(snapshot.isAmbiguous)

        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil) }
        )
        let placementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(placementId)
    }

    #if !os(tvOS)
    func testHostingControllerIgnoresSmallEmbeddedPageViewControllerAcrossPageChanges() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let rootHost = UIHostingController(rootView: Text("Product"))
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        let page1 = UIHostingController(rootView: Text("Slide 1"))
        let page2 = UIHostingController(rootView: Text("Slide 2"))
        window.rootViewController = rootHost
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        rootHost.addChild(pager)
        pager.view.frame = CGRect(x: 0, y: 100, width: 390, height: 220)
        rootHost.view.addSubview(pager.view)
        pager.didMove(toParent: rootHost)
        pager.setViewControllers([page1], direction: .forward, animated: false)
        page1.loadViewIfNeeded()
        window.layoutIfNeeded()
        defer {
            pager.willMove(toParent: nil)
            pager.view.removeFromSuperview()
            pager.removeFromParent()
            window.isHidden = true
            window.rootViewController = nil
        }

        let manager = MPScreenViewIdManager(
            clock: { self.now },
            snapshotProvider: { MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil) }
        )

        let firstSnapshot = MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil)
        XCTAssertTrue(firstSnapshot.controller === rootHost)
        let screenId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: firstSnapshot)
        XCTAssertNotNil(screenId)
        XCTAssertEqual(screenId, manager.resolvePlacementScreenViewId(optOut: false))

        pager.setViewControllers([page2], direction: .forward, animated: false)
        page2.loadViewIfNeeded()
        window.layoutIfNeeded()

        let secondSnapshot = MPScreenViewIdManager.resolveFromRoot(rootHost, scene: nil)
        XCTAssertTrue(secondSnapshot.controller === rootHost)
        XCTAssertEqual(screenId, manager.resolvePlacementScreenViewId(optOut: false))
    }
    #endif
    #endif

    func testPrimaryWindowPrefersFullSizeAppWindowOverKeyBannerWindow() {
        let fullBounds = UIScreen.main.bounds
        let mainWindow = UIWindow(frame: fullBounds)
        mainWindow.rootViewController = UIViewController()
        mainWindow.makeKeyAndVisible()
        let bannerWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: fullBounds.width, height: 80))
        bannerWindow.rootViewController = UIViewController()
        bannerWindow.makeKeyAndVisible()
        defer {
            bannerWindow.isHidden = true
            bannerWindow.rootViewController = nil
            mainWindow.isHidden = true
            mainWindow.rootViewController = nil
        }

        let resolved = MPScreenViewIdManager.primaryWindow(in: [mainWindow, bannerWindow])
        XCTAssertTrue(resolved === mainWindow)
    }

    func testPrimaryWindowPreservesFullScreenNonNormalKeyWindowForManualAndPlacementAttribution() {
        let fullBounds = UIScreen.main.bounds
        let backgroundVC = UIViewController()
        let mainWindow = UIWindow(frame: fullBounds)
        mainWindow.rootViewController = backgroundVC
        mainWindow.makeKeyAndVisible()
        mainWindow.layoutIfNeeded()

        let foregroundVC = UIViewController()
        let alertWindow = UIWindow(frame: fullBounds)
        alertWindow.windowLevel = .alert
        alertWindow.rootViewController = foregroundVC
        alertWindow.makeKeyAndVisible()
        alertWindow.layoutIfNeeded()

        let smallAlertBanner = UIWindow(frame: CGRect(x: 0, y: 0, width: fullBounds.width, height: 80))
        smallAlertBanner.windowLevel = .alert
        smallAlertBanner.rootViewController = UIViewController()
        defer {
            smallAlertBanner.isHidden = true
            smallAlertBanner.rootViewController = nil
            alertWindow.isHidden = true
            alertWindow.rootViewController = nil
            mainWindow.isHidden = true
            mainWindow.rootViewController = nil
        }

        XCTAssertTrue(
            MPScreenViewIdManager.primaryWindow(
                in: [mainWindow, alertWindow],
                allowNonNormalFallback: true
            ) === alertWindow
        )
        XCTAssertNil(
            MPScreenViewIdManager.primaryWindow(in: [mainWindow, alertWindow])
        )

        let manager = MPScreenViewIdManager(snapshotProvider: {
            guard let primary = MPScreenViewIdManager.primaryWindow(
                in: [mainWindow, alertWindow],
                allowNonNormalFallback: true
            ), let root = primary.rootViewController else {
                return .unresolved
            }
            return MPScreenViewIdManager.resolveFromRoot(root, scene: primary.windowScene)
        })

        let foregroundId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(foregroundId)
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), foregroundId)

        alertWindow.isHidden = true
        mainWindow.makeKeyAndVisible()

        let backgroundPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(backgroundPlacementId)
        XCTAssertNotEqual(backgroundPlacementId, foregroundId)

        smallAlertBanner.makeKeyAndVisible()
        XCTAssertTrue(
            MPScreenViewIdManager.primaryWindow(
                in: [mainWindow, smallAlertBanner],
                allowNonNormalFallback: true
            ) === mainWindow
        )
    }

    func testFullScreenPresentedNavChildDoesNotInheritPresenterScreenViewId() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class PresentedNav: UINavigationController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }
        final class PresentedLeaf: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

        for style in [UIModalPresentationStyle.fullScreen, .overFullScreen, .currentContext] {
            let home = PresentingVC()
            let child = PresentedLeaf()
            let nav = PresentedNav(rootViewController: child)
            nav.modalPresentationStyle = style
            nav.stubbedPresenting = home
            child.stubbedPresenting = home
            home.stubbedPresented = nav

            var activeController: UIViewController = home
            let manager = MPScreenViewIdManager(
                autoTrackingEnabled: true,
                snapshotProvider: { MPScreenSnapshot(controller: activeController, scene: nil, isOverlay: false) },
                isSkippedController: { _ in true }
            )

            let homeId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            XCTAssertNotNil(homeId)

            activeController = child
            let childPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
            XCTAssertNotNil(childPlacementId)
            XCTAssertNotEqual(childPlacementId, homeId)

            let childScreenId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
            XCTAssertEqual(childScreenId, childPlacementId)
        }
    }

    func testTrackablePresentedSheetDoesNotInheritPresenterIdWhileSkippedSheetDoes() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class PresentedSheetVC: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

#if !os(tvOS)
        let sheetStyle: UIModalPresentationStyle = .pageSheet
#else
        let sheetStyle: UIModalPresentationStyle = .overCurrentContext
#endif
        let home = PresentingVC()
        let trackableSheet = PresentedSheetVC()
        trackableSheet.modalPresentationStyle = sheetStyle
        trackableSheet.stubbedPresenting = home
        let skippedSheet = PresentedSheetVC()
        skippedSheet.modalPresentationStyle = sheetStyle
        skippedSheet.stubbedPresenting = home

        var activeController: UIViewController = home
        let manager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: { MPScreenSnapshot(controller: activeController, scene: nil, isOverlay: false) },
            isSkippedController: { $0 === skippedSheet }
        )

        let homeId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeId)

        home.stubbedPresented = trackableSheet
        activeController = trackableSheet
        let trackablePlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(trackablePlacementId)
        XCTAssertNotEqual(trackablePlacementId, homeId)
        XCTAssertEqual(manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false), trackablePlacementId)

        activeController = home
        home.stubbedPresented = nil
        let homeIdAgain = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(homeIdAgain)

        home.stubbedPresented = skippedSheet
        activeController = skippedSheet
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), homeIdAgain)

        manager.setAutoTrackingEnabled(false)
        let baseMatchingId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(baseMatchingId)
        XCTAssertNotEqual(baseMatchingId, homeIdAgain)
    }

    func testCustomContainerPendingPlacementIdAdoptedByFullBoundsChild() {
        let container = UIViewController()
        let child = UIViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = container
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        container.view.frame = window.bounds
        container.addChild(child)
        child.view.frame = container.view.bounds
        container.view.addSubview(child.view)
        child.didMove(toParent: container)

        let manager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            snapshotProvider: { MPScreenSnapshot(controller: container, scene: window.windowScene, isOverlay: false) }
        )

        let placementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(placementId)

        let childSnapshot = MPScreenSnapshot(controller: child, scene: window.windowScene, isOverlay: false)
        let adoptedId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: childSnapshot)
        XCTAssertEqual(adoptedId, placementId)

        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), placementId)
    }

    func testChildBoundAutomaticEventFollowedByOverlayPlacementRetainsScreenViewId() {
        final class OverlayPresenterContainer: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class RoktOverlayTestController: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

        let container = OverlayPresenterContainer()
        let child = UIViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = container
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        container.view.frame = window.bounds
        container.addChild(child)
        child.view.frame = container.view.bounds
        container.view.addSubview(child.view)
        child.didMove(toParent: container)

        let manager = MPScreenViewIdManager(autoTrackingEnabled: true)
        let childSnapshot = MPScreenSnapshot(controller: child, scene: window.windowScene, isOverlay: false)
        let autoId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: childSnapshot)
        XCTAssertNotNil(autoId)

        let overlay = RoktOverlayTestController()
        overlay.stubbedPresenting = container
        container.stubbedPresented = overlay
        let overlaySnapshot = MPScreenViewIdManager.resolveFromRoot(
            container,
            scene: window.windowScene,
            autoTrackingEnabled: true
        )
        XCTAssertTrue(overlaySnapshot.isOverlay)
        XCTAssertTrue(overlaySnapshot.controller === container)

        let placementId = manager.resolvePlacementScreenViewId(optOut: false, snapshot: overlaySnapshot)
        XCTAssertEqual(placementId, autoId)
    }

    func testPlacementUnderSkippedSheetBeforeAutomaticEventIsAdoptedByPresenter() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class PresentedSheetVC: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

#if !os(tvOS)
        let sheetStyle: UIModalPresentationStyle = .pageSheet
#else
        let sheetStyle: UIModalPresentationStyle = .overCurrentContext
#endif
        let home = PresentingVC()
        let skippedSheet = PresentedSheetVC()
        skippedSheet.modalPresentationStyle = sheetStyle
        skippedSheet.stubbedPresenting = home
        home.stubbedPresented = skippedSheet

        let trackableSheet = PresentedSheetVC()
        trackableSheet.modalPresentationStyle = sheetStyle
        trackableSheet.stubbedPresenting = home

        let manager = MPScreenViewIdManager(
            autoTrackingEnabled: true,
            isSkippedController: { $0 === skippedSheet }
        )

        let sheetSnapshot = MPScreenSnapshot(controller: skippedSheet, scene: nil, isOverlay: false)
        let placementId = manager.resolvePlacementScreenViewId(optOut: false, snapshot: sheetSnapshot)
        XCTAssertNotNil(placementId)

        let homeSnapshot = MPScreenSnapshot(controller: home, scene: nil, isOverlay: false)
        let adoptedId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: homeSnapshot)
        XCTAssertEqual(adoptedId, placementId)
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false, snapshot: sheetSnapshot), placementId)

        // Negative case: placement under a trackable (non-skipped) sheet is not adopted by presenter.
        manager.clear()
        home.stubbedPresented = trackableSheet
        let trackableSnapshot = MPScreenSnapshot(controller: trackableSheet, scene: nil, isOverlay: false)
        let trackablePlacementId = manager.resolvePlacementScreenViewId(optOut: false, snapshot: trackableSnapshot)
        XCTAssertNotNil(trackablePlacementId)
        let presenterId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false, snapshot: homeSnapshot)
        XCTAssertNotNil(presenterId)
        XCTAssertNotEqual(presenterId, trackablePlacementId)
    }

    func testExcludedScreenPlacementIdIsNotAdoptedByNextScreen() {
        final class PresentingVC: UIViewController {
            var stubbedPresented: UIViewController?
            override var presentedViewController: UIViewController? { stubbedPresented }
        }
        final class ExcludedFullScreenVC: UIViewController {
            weak var stubbedPresenting: UIViewController?
            override var presentingViewController: UIViewController? { stubbedPresenting }
        }

        let excludedVC = UIViewController()
        let nextVC = PresentingVC()
        let excludedModal = ExcludedFullScreenVC()
        excludedModal.modalPresentationStyle = .fullScreen
        excludedModal.stubbedPresenting = nextVC

        var activeController: UIViewController = excludedVC
        let manager = MPScreenViewIdManager(
            clock: { self.now },
            autoTrackingEnabled: true,
            snapshotProvider: { MPScreenSnapshot(controller: activeController, scene: nil, isOverlay: false) },
            isSkippedController: { $0 === excludedVC || $0 === excludedModal }
        )

        let excludedPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(excludedPlacementId)
        XCTAssertEqual(manager.currentScreenViewId(), excludedPlacementId)
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), excludedPlacementId)

        now += 0.5
        activeController = nextVC
        let nextScreenId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(nextScreenId)
        XCTAssertNotEqual(nextScreenId, excludedPlacementId)
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), nextScreenId)

        nextVC.stubbedPresented = excludedModal
        activeController = excludedModal
        let excludedModalPlacementId = manager.resolvePlacementScreenViewId(optOut: false)
        XCTAssertNotNil(excludedModalPlacementId)
        XCTAssertNotEqual(excludedModalPlacementId, nextScreenId)
        XCTAssertEqual(manager.currentScreenViewId(), excludedModalPlacementId)

        now += 0.5
        nextVC.stubbedPresented = nil
        activeController = nextVC
        let returnedScreenId = manager.mintOrAdoptScreenViewId(callerId: nil, optOut: false)
        XCTAssertNotNil(returnedScreenId)
        XCTAssertNotEqual(returnedScreenId, excludedModalPlacementId)
        XCTAssertNotEqual(returnedScreenId, nextScreenId)
        XCTAssertEqual(manager.resolvePlacementScreenViewId(optOut: false), returnedScreenId)
    }
}
