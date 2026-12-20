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
}
