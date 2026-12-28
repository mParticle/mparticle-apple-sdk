import Foundation
import ObjectiveC
import UIKit

internal struct MPScreenSnapshot {
    weak var controller: UIViewController?
    weak var scene: UIScene?
    let isOverlay: Bool
    let isAmbiguous: Bool

    init(
        controller: UIViewController?,
        scene: UIScene?,
        isOverlay: Bool,
        isAmbiguous: Bool = false
    ) {
        self.controller = controller
        self.scene = scene
        self.isOverlay = isOverlay
        self.isAmbiguous = isAmbiguous
    }

    var isResolved: Bool {
        controller != nil
    }

    static let unresolved = MPScreenSnapshot(controller: nil, scene: nil, isOverlay: false)
    static let ambiguous = MPScreenSnapshot(controller: nil, scene: nil, isOverlay: false, isAmbiguous: true)

    func matches(controller otherController: UIViewController?, scene otherScene: UIScene?) -> Bool {
        guard let currentController = controller, let otherController else {
            return false
        }
        guard currentController === otherController else {
            return false
        }
        if scene != nil || otherScene != nil {
            return scene === otherScene
        }
        return true
    }
}

internal final class MPScreenViewIdManager {
    static let maxScreenViewIdLength = 4096
    static let pendingTTLSeconds: TimeInterval = 2.0
    private static let scopedPlacementStackKey = "com.mparticle.scopedPlacementScreenViewIdStack"

    private struct BoundRecord {
        let id: String
        weak var controller: UIViewController?
        weak var scene: UIScene?
    }

    private struct PendingRecord {
        let id: String
        weak var controller: UIViewController?
        weak var scene: UIScene?
        let mintedAt: TimeInterval
    }

    private let lock = NSLock()
    private let clock: () -> TimeInterval
    private let snapshotProvider: (() -> MPScreenSnapshot)?
    private var isAutoTrackingEnabledFlag: Bool
    private var isSkippedControllerPredicate: ((UIViewController) -> Bool)?
    private weak var skippedConnector: MPUserDefaultsConnectorProtocol?
    private var currentRecord: BoundRecord?
    private var pendingRecord: PendingRecord?
    private var suppressNextUnboundPlacement = false
    private weak var suppressedController: UIViewController?
    private weak var suppressedScene: UIScene?
    private var generation: UInt64 = 0

    init(
        clock: @escaping () -> TimeInterval = { Date().timeIntervalSinceReferenceDate },
        autoTrackingEnabled: Bool = false,
        snapshotProvider: (() -> MPScreenSnapshot)? = nil,
        isSkippedController: ((UIViewController) -> Bool)? = nil,
        skippedConnector: MPUserDefaultsConnectorProtocol? = nil
    ) {
        self.clock = clock
        isAutoTrackingEnabledFlag = autoTrackingEnabled
        self.snapshotProvider = snapshotProvider
        isSkippedControllerPredicate = isSkippedController
        self.skippedConnector = skippedConnector
    }

    func setAutoTrackingEnabled(_ enabled: Bool) {
        lock.lock()
        isAutoTrackingEnabledFlag = enabled
        lock.unlock()
    }

    func setSkippedControllerPredicate(_ predicate: ((UIViewController) -> Bool)?) {
        lock.lock()
        isSkippedControllerPredicate = predicate
        lock.unlock()
    }

    private func resolveSnapshot(_ explicit: MPScreenSnapshot?) -> MPScreenSnapshot {
        if let explicit {
            return explicit
        }
        if let snapshotProvider {
            return snapshotProvider()
        }
        lock.lock()
        let autoEnabled = isAutoTrackingEnabledFlag
        lock.unlock()
        return Self.resolveVisibleScreenSnapshot(autoTrackingEnabled: autoEnabled)
    }

    func currentGeneration() -> UInt64 {
        lock.lock()
        let g = generation
        lock.unlock()
        return g
    }

    func mintOrAdoptScreenViewId(callerId: String?, optOut: Bool, snapshot: MPScreenSnapshot? = nil) -> String? {
        if optOut {
            return nil
        }
        let startGeneration = currentGeneration()
        let validCallerId = Self.validatedCallerId(callerId)
        let resolvedSnapshot = resolveSnapshot(snapshot)
        if !resolvedSnapshot.isResolved {
            if !resolvedSnapshot.isAmbiguous {
                lock.lock()
                if generation == startGeneration {
                    suppressNextUnboundPlacement = true
                }
                lock.unlock()
            }
            return validCallerId
        }
        if resolvedSnapshot.isOverlay {
            return validCallerId
        }

        lock.lock()
        defer { lock.unlock() }

        guard generation == startGeneration else {
            return nil
        }

        suppressNextUnboundPlacement = false
        suppressedController = nil
        suppressedScene = nil

        let now = clock()
        let matchingPending: PendingRecord?
        if let pending = pendingRecord,
           isPendingValid(pending, snapshot: resolvedSnapshot, now: now) {
            matchingPending = pending
        } else {
            matchingPending = nil
        }
        pendingRecord = nil

        let resolved = validCallerId ?? matchingPending?.id ?? UUID().uuidString
        currentRecord = BoundRecord(
            id: resolved,
            controller: resolvedSnapshot.controller,
            scene: resolvedSnapshot.scene
        )
        return resolved
    }

    func clearForNonUploadedScreen(snapshot: MPScreenSnapshot? = nil) {
        let resolvedSnapshot = resolveSnapshot(snapshot)
        guard resolvedSnapshot.isResolved, !resolvedSnapshot.isOverlay else {
            return
        }
        lock.lock()
        defer { lock.unlock() }
        if let current = currentRecord,
           matchesRecordLocked(controller: current.controller, scene: current.scene, snapshot: resolvedSnapshot) {
            currentRecord = nil
        }
        if let pending = pendingRecord,
           matchesRecordLocked(controller: pending.controller, scene: pending.scene, snapshot: resolvedSnapshot) {
            pendingRecord = nil
        }
        if suppressedController != nil,
           matchesRecordLocked(controller: suppressedController, scene: suppressedScene, snapshot: resolvedSnapshot) {
            suppressedController = nil
            suppressedScene = nil
        }
    }

    func resolvePlacementScreenViewId(
        callerId: String? = nil,
        optOut: Bool,
        snapshot: MPScreenSnapshot? = nil
    ) -> String? {
        if optOut {
            return nil
        }
        let startGeneration = currentGeneration()
        let validCallerId = Self.validatedCallerId(callerId)
        let resolvedSnapshot = resolveSnapshot(snapshot)
        guard resolvedSnapshot.isResolved else {
            return validCallerId
        }

        lock.lock()
        defer { lock.unlock() }

        guard generation == startGeneration else {
            return nil
        }

        let now = clock()
        if resolvedSnapshot.isOverlay {
            if let validCallerId {
                return validCallerId
            }
            if let current = currentRecord,
               matchesRecordLocked(controller: current.controller, scene: current.scene, snapshot: resolvedSnapshot) {
                return current.id
            }
            if let pending = pendingRecord,
               isPendingValid(pending, snapshot: resolvedSnapshot, now: now) {
                return pending.id
            }
            return nil
        }

        if let validCallerId {
            if let current = currentRecord,
               resolvedSnapshot.matches(controller: current.controller, scene: current.scene) {
                return validCallerId
            }
            pendingRecord = PendingRecord(
                id: validCallerId,
                controller: resolvedSnapshot.controller,
                scene: resolvedSnapshot.scene,
                mintedAt: now
            )
            return validCallerId
        }

        if let pending = pendingRecord {
            if isPendingValid(pending, snapshot: resolvedSnapshot, now: now) {
                return pending.id
            }
            if isPendingExpired(pending, now: now) {
                pendingRecord = nil
            }
        }

        if let current = currentRecord,
           matchesRecordLocked(controller: current.controller, scene: current.scene, snapshot: resolvedSnapshot) {
            return current.id
        }

        if suppressedController != nil,
           resolvedSnapshot.matches(controller: suppressedController, scene: suppressedScene) {
            return nil
        }

        if suppressNextUnboundPlacement {
            suppressNextUnboundPlacement = false
            suppressedController = resolvedSnapshot.controller
            suppressedScene = resolvedSnapshot.scene
            return nil
        }

        suppressedController = nil
        suppressedScene = nil

        let minted = UUID().uuidString
        currentRecord = BoundRecord(
            id: minted,
            controller: resolvedSnapshot.controller,
            scene: resolvedSnapshot.scene
        )
        pendingRecord = PendingRecord(
            id: minted,
            controller: resolvedSnapshot.controller,
            scene: resolvedSnapshot.scene,
            mintedAt: now
        )
        return minted
    }

    func currentScreenViewId(snapshot: MPScreenSnapshot? = nil) -> String? {
        let resolvedSnapshot = resolveSnapshot(snapshot)
        guard resolvedSnapshot.isResolved else {
            return nil
        }
        lock.lock()
        defer { lock.unlock() }
        guard let current = currentRecord,
              matchesRecordLocked(controller: current.controller, scene: current.scene, snapshot: resolvedSnapshot) else {
            return nil
        }
        return current.id
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        currentRecord = nil
        pendingRecord = nil
        suppressNextUnboundPlacement = false
        suppressedController = nil
        suppressedScene = nil
        generation &+= 1
    }

    func reconcileOnSessionStart(snapshot: MPScreenSnapshot? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let now = clock()
        if let pending = pendingRecord,
           isPendingExpired(pending, now: now) || pending.controller == nil ||
           (snapshot != nil && !snapshot!.matches(controller: pending.controller, scene: pending.scene)) {
            pendingRecord = nil
        }
        if let current = currentRecord,
           current.controller == nil ||
           (snapshot != nil && !snapshot!.matches(controller: current.controller, scene: current.scene)) {
            currentRecord = nil
        }
        if suppressedController == nil ||
           (snapshot != nil && !snapshot!.matches(controller: suppressedController, scene: suppressedScene)) {
            suppressedController = nil
            suppressedScene = nil
        }
    }

    func withScopedPlacementScreenViewId(_ screenViewId: String?, perform block: () -> Void) {
        let dict = Thread.current.threadDictionary
        var stack = (dict[Self.scopedPlacementStackKey] as? [Any]) ?? []
        stack.append(screenViewId ?? NSNull())
        dict[Self.scopedPlacementStackKey] = stack
        defer {
            var currentStack = (dict[Self.scopedPlacementStackKey] as? [Any]) ?? []
            if !currentStack.isEmpty {
                currentStack.removeLast()
            }
            if currentStack.isEmpty {
                dict.removeObject(forKey: Self.scopedPlacementStackKey)
            } else {
                dict[Self.scopedPlacementStackKey] = currentStack
            }
        }
        block()
    }

    func currentScopedPlacementScreenViewId() -> String? {
        guard let stack = Thread.current.threadDictionary[Self.scopedPlacementStackKey] as? [Any],
              let top = stack.last else {
            return nil
        }
        return top as? String
    }

    private func isPendingExpired(_ pending: PendingRecord, now: TimeInterval) -> Bool {
        let elapsed = now - pending.mintedAt
        return elapsed < 0 || elapsed > Self.pendingTTLSeconds
    }

    private func isPendingValid(_ pending: PendingRecord, snapshot: MPScreenSnapshot, now: TimeInterval) -> Bool {
        guard !isPendingExpired(pending, now: now) else {
            return false
        }
        return matchesRecordLocked(controller: pending.controller, scene: pending.scene, snapshot: snapshot)
    }

    private func isControllerSkippedLocked(_ controller: UIViewController) -> Bool {
        if let predicate = isSkippedControllerPredicate {
            return predicate(controller)
        }
        return skippedConnector?.handleAutoScreenEvent(4, object: controller) ?? false
    }

    private func isSkippedSheet(_ candidate: UIViewController, presentedOver underlying: UIViewController) -> Bool {
        var current = candidate
        var depth = 0
        while let presenter = current.presentingViewController, depth < 16 {
            depth += 1
            if current.isBeingDismissed {
                return false
            }
            var presentedRoot = presenter.presentedViewController
            if presentedRoot == nil {
                var ancestor = current
                var ancDepth = 0
                while let parent = ancestor.parent, ancDepth < 32 {
                    ancDepth += 1
                    ancestor = parent
                }
                presentedRoot = ancestor
            }
            guard let root = presentedRoot,
                  !root.isBeingDismissed,
                  root.modalPresentationStyle != .fullScreen,
                  root.modalPresentationStyle != .overFullScreen,
                  root.modalPresentationStyle != .currentContext,
                  isControllerSkippedLocked(root) else {
                return false
            }
            if let presenterLeaf = Self.topVisibleLeaf(from: presenter, followPresented: false, skipAlerts: true),
               presenterLeaf === underlying || Self.isVisibleNonStandardDescendant(underlying, of: presenterLeaf) {
                return true
            }
            current = presenter
        }
        return false
    }

    private func matchesRecordLocked(
        controller recordController: UIViewController?,
        scene recordScene: UIScene?,
        snapshot: MPScreenSnapshot
    ) -> Bool {
        if snapshot.matches(controller: recordController, scene: recordScene) {
            return true
        }
        guard isAutoTrackingEnabledFlag,
              let currentController = snapshot.controller,
              let recordController else {
            return false
        }
        if snapshot.scene != nil || recordScene != nil, snapshot.scene !== recordScene {
            return false
        }
        let requireWindow = !snapshot.isOverlay
        if Self.isVisibleNonStandardDescendant(recordController, of: currentController, requireWindow: requireWindow) ||
            Self.isVisibleNonStandardDescendant(currentController, of: recordController, requireWindow: requireWindow) {
            return true
        }
        return isSkippedSheet(currentController, presentedOver: recordController) ||
            isSkippedSheet(recordController, presentedOver: currentController)
    }

    static func validatedCallerId(_ callerId: String?) -> String? {
        guard let callerId else { return nil }
        guard callerId.utf16.count <= maxScreenViewIdLength else { return nil }
        guard !callerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return callerId
    }

    static func isOverlayViewController(
        _ viewController: UIViewController,
        includeExpandedSDKInterstitials: Bool = true
    ) -> Bool {
        if !includeExpandedSDKInterstitials {
            let cls: AnyClass = type(of: viewController)
            let reflected = String(reflecting: cls)
            let dotted = "." + reflected
            for mod in [".Rokt_Widget.", ".RoktUXHelper.", ".StripePaymentSheet."] where dotted.contains(mod) {
                return true
            }
            for raw in [reflected, String(describing: cls), NSStringFromClass(cls)] {
                var slice = raw[...]
                if let lt = slice.firstIndex(of: "<") {
                    slice = slice[..<lt]
                }
                if let dot = slice.lastIndex(of: ".") {
                    slice = slice[slice.index(after: dot)...]
                }
                for prefix in ["RoktModal", "RoktUX", "RoktOverlay"] where slice.hasPrefix(prefix) {
                    return true
                }
                if slice == "CDVWKInAppBrowserViewController" {
                    return true
                }
                for key in [
                    "SFSafariViewController", "SFAuthenticationViewController",
                    "PayPal", "STPPayment", "PaymentSheet"
                ] where slice.contains(key) {
                    return true
                }
            }
            return false
        }
        let mods = [
            ".Rokt_Widget.", ".RoktUXHelper.",
            ".Stripe.", ".StripePayments.", ".StripePaymentsUI.", ".StripePaymentSheet.",
            ".PayPalCheckout.", ".PayPalWebPayments.", ".PayPalNativePayments.", ".PayPalPayments.",
            ".OTPublishersHeadlessSDK.", ".UsercentricsUI.", ".ConsentViewController.",
            ".Didomi.", ".QuantcastChoice.", ".Auth0.",
            ".BraintreeDropIn.", ".Adyen.", ".AdyenDropIn.", ".AdyenComponents.",
            ".KlarnaMobileSDK."
        ]
        let exactClasses: Set<String> = [
            "BTDropInController", "BTDropInBaseViewController",
            "SFSafariViewController", "SFAuthenticationViewController",
            "STDSChallengeResponseViewController", "STDSProgressViewController",
            "CDVWKInAppBrowserViewController"
        ]
        let leafCls: AnyClass = type(of: viewController)
        var cur: AnyClass? = leafCls
        while let cls = cur, cls != UIViewController.self, cls != NSObject.self {
            let reflected = String(reflecting: cls)
            let dotted = "." + reflected
            for mod in mods where dotted.contains(mod) {
                return true
            }
            for raw in [reflected, String(describing: cls), NSStringFromClass(cls)] {
                var slice = raw[...]
                if let lt = slice.firstIndex(of: "<") {
                    slice = slice[..<lt]
                }
                if let dot = slice.lastIndex(of: ".") {
                    slice = slice[slice.index(after: dot)...]
                }
                if exactClasses.contains(String(slice)) {
                    return true
                }
                if cls == leafCls {
                    for prefix in ["RoktModal", "RoktUX", "RoktOverlay"] where slice.hasPrefix(prefix) {
                        return true
                    }
                }
            }
            cur = class_getSuperclass(cls)
        }
        return false
    }

    static func primaryWindow(in windows: [UIWindow], allowNonNormalFallback: Bool = false) -> UIWindow? {
        var bestFull: UIWindow?
        var bestFullArea: CGFloat = -1
        var bestAny: UIWindow?
        var bestAnyArea: CGFloat = -1
        var fallbackKey: UIWindow?
        var fallbackLast: UIWindow?
        for window in windows where !window.isHidden && window.rootViewController != nil {
            let size = window.bounds.size
            let refSize = window.windowScene?.coordinateSpace.bounds.size ?? window.screen.bounds.size
            let covers = refSize.width <= 0 || refSize.height <= 0 ||
                (size.width >= refSize.width * 0.6 && size.height >= refSize.height * 0.6)
            if window.isKeyWindow &&
                window.windowLevel.rawValue >= UIWindow.Level.normal.rawValue &&
                covers {
                return (allowNonNormalFallback || window.windowLevel == .normal) ? window : nil
            }
            if window.isKeyWindow && fallbackKey == nil {
                fallbackKey = window
            }
            fallbackLast = window
            if window.windowLevel != .normal {
                continue
            }
            let area = size.width * size.height
            if covers && area >= bestFullArea {
                bestFull = window
                bestFullArea = area
            }
            let bestIsKey = bestAny?.isKeyWindow ?? false
            if bestAny == nil ||
                (window.isKeyWindow && !bestIsKey) ||
                (!bestIsKey && area >= bestAnyArea) {
                bestAny = window
                bestAnyArea = area
            }
        }
        if let resolved = bestFull ?? bestAny {
            return resolved
        }
        return allowNonNormalFallback ? (fallbackKey ?? fallbackLast) : nil
    }

    private struct ActiveTargetWindow {
        let scene: UIWindowScene?
        let window: UIWindow?
        let isAmbiguous: Bool
        let hasActiveWindow: Bool
    }

    struct TopControllerCandidate {
        let controller: UIViewController?
        let isOverlay: Bool
        let isAmbiguous: Bool
    }

    private static func activeTargetWindow(autoTrackingEnabled: Bool) -> ActiveTargetWindow {
        guard Thread.isMainThread, !MPStateMachinePRIVATE.isAppExtension() else {
            return ActiveTargetWindow(scene: nil, window: nil, isAmbiguous: false, hasActiveWindow: false)
        }
        guard let application = UIApplication.value(forKey: "sharedApplication") as? UIApplication else {
            return ActiveTargetWindow(scene: nil, window: nil, isAmbiguous: false, hasActiveWindow: false)
        }
        var hasWindowScene = false
        var activeScene: UIWindowScene?
        var activeCount = 0
        var inactiveScene: UIWindowScene?
        var inactiveCount = 0
        for raw in application.connectedScenes {
            guard let ws = raw as? UIWindowScene else { continue }
            hasWindowScene = true
            if ws.activationState == .foregroundActive {
                activeScene = ws
                activeCount += 1
            } else if ws.activationState == .foregroundInactive {
                inactiveScene = ws
                inactiveCount += 1
            }
        }
        let scene: UIWindowScene?
        let windows: [UIWindow]
        if hasWindowScene {
            let count = activeCount > 0 ? activeCount : inactiveCount
            guard count == 1, let chosen = activeCount > 0 ? activeScene : inactiveScene else {
                return ActiveTargetWindow(scene: nil, window: nil, isAmbiguous: count > 1, hasActiveWindow: count > 0)
            }
            scene = chosen
            windows = chosen.windows
        } else {
            scene = nil
            windows = (application.value(forKey: "windows") as? [UIWindow]) ?? []
        }
        var targetWindow: UIWindow?
        if autoTrackingEnabled {
            targetWindow = Self.primaryWindow(in: windows, allowNonNormalFallback: true)
        } else {
            for window in windows where !window.isHidden && window.rootViewController != nil {
                targetWindow = window
                if window.isKeyWindow {
                    break
                }
            }
        }
        guard let resolvedWindow = targetWindow, resolvedWindow.rootViewController != nil else {
            return ActiveTargetWindow(scene: scene, window: nil, isAmbiguous: false, hasActiveWindow: false)
        }
        return ActiveTargetWindow(scene: scene, window: resolvedWindow, isAmbiguous: false, hasActiveWindow: true)
    }

    static func hasActivePlacementWindow(autoTrackingEnabled: Bool = false) -> Bool {
        let target = activeTargetWindow(autoTrackingEnabled: autoTrackingEnabled)
        return target.hasActiveWindow && !target.isAmbiguous
    }

    static func resolveTopVisibleControllerCandidate(autoTrackingEnabled: Bool = false) -> TopControllerCandidate {
        let target = activeTargetWindow(autoTrackingEnabled: autoTrackingEnabled)
        if target.isAmbiguous {
            return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: true)
        }
        guard let root = target.window?.rootViewController else {
            return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: false)
        }
        guard let leaf = topVisibleLeaf(from: root, skipAlerts: autoTrackingEnabled) else {
            return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: true)
        }
        if autoTrackingEnabled, leaf is UIAlertController {
            return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: false)
        }
        if isOverlayViewController(leaf, includeExpandedSDKInterstitials: autoTrackingEnabled) {
            var presenter = leaf.presentingViewController
            var depth = 0
            while let candidate = presenter, depth < 16 {
                depth += 1
                if isOverlayViewController(candidate, includeExpandedSDKInterstitials: autoTrackingEnabled) {
                    presenter = candidate.presentingViewController
                    continue
                }
                guard let partnerLeaf = topVisibleLeaf(from: candidate, followPresented: false) else {
                    return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: true)
                }
                if isOverlayViewController(partnerLeaf, includeExpandedSDKInterstitials: autoTrackingEnabled) {
                    presenter = candidate.presentingViewController
                    continue
                }
                return (partnerLeaf.isViewLoaded && !partnerLeaf.isBeingDismissed)
                    ? TopControllerCandidate(controller: partnerLeaf, isOverlay: true, isAmbiguous: false)
                    : TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: false)
            }
            return TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: false)
        }
        return leaf.isBeingDismissed
            ? TopControllerCandidate(controller: nil, isOverlay: false, isAmbiguous: false)
            : TopControllerCandidate(controller: leaf, isOverlay: false, isAmbiguous: false)
    }

    static func resolveVisibleScreenSnapshot(autoTrackingEnabled: Bool = false) -> MPScreenSnapshot {
        let target = activeTargetWindow(autoTrackingEnabled: autoTrackingEnabled)
        if target.isAmbiguous {
            return .ambiguous
        }
        guard let root = target.window?.rootViewController else {
            return .unresolved
        }
        return resolveFromRoot(root, scene: target.scene, autoTrackingEnabled: autoTrackingEnabled)
    }

    static func resolveFromRoot(
        _ root: UIViewController,
        scene: UIScene?,
        autoTrackingEnabled: Bool = false
    ) -> MPScreenSnapshot {
        let resolvedScene: UIScene? = scene ?? root.viewIfLoaded?.window?.windowScene
        guard let leaf = topVisibleLeaf(from: root, skipAlerts: autoTrackingEnabled) else {
            return .ambiguous
        }
        if autoTrackingEnabled, leaf is UIAlertController {
            return .unresolved
        }
        if isOverlayViewController(leaf, includeExpandedSDKInterstitials: autoTrackingEnabled) {
            var presenter = leaf.presentingViewController
            var depth = 0
            while let candidate = presenter, depth < 16 {
                depth += 1
                if isOverlayViewController(candidate, includeExpandedSDKInterstitials: autoTrackingEnabled) {
                    presenter = candidate.presentingViewController
                    continue
                }
                guard let partnerLeaf = topVisibleLeaf(from: candidate, followPresented: false) else {
                    return .ambiguous
                }
                if isOverlayViewController(partnerLeaf, includeExpandedSDKInterstitials: autoTrackingEnabled) {
                    presenter = candidate.presentingViewController
                    continue
                }
                if partnerLeaf.isViewLoaded, !partnerLeaf.isBeingDismissed {
                    return MPScreenSnapshot(controller: partnerLeaf, scene: resolvedScene, isOverlay: true)
                }
                return .unresolved
            }
            return .unresolved
        }
        guard isActivePartnerController(leaf) else {
            return .unresolved
        }
        return MPScreenSnapshot(controller: leaf, scene: resolvedScene, isOverlay: false)
    }

    static func snapshot(
        for controller: UIViewController,
        scene: UIScene?,
        autoTrackingEnabled: Bool = false
    ) -> MPScreenSnapshot {
        let resolvedScene: UIScene? = scene ?? controller.viewIfLoaded?.window?.windowScene
        let isOverlay = isOverlayViewController(
            controller,
            includeExpandedSDKInterstitials: autoTrackingEnabled
        )
        if isOverlay {
            return MPScreenSnapshot(controller: controller, scene: resolvedScene, isOverlay: true)
        }
        if let root = controller.viewIfLoaded?.window?.rootViewController {
            let visibleSnapshot = resolveFromRoot(
                root,
                scene: resolvedScene,
                autoTrackingEnabled: autoTrackingEnabled
            )
            if let visibleController = visibleSnapshot.controller,
               isController(controller, sameOrDescendantOf: visibleController) ||
               isController(visibleController, sameOrDescendantOf: controller) {
                return MPScreenSnapshot(
                    controller: visibleController,
                    scene: visibleSnapshot.scene,
                    isOverlay: false
                )
            }
        }
        return MPScreenSnapshot(controller: controller, scene: resolvedScene, isOverlay: false)
    }

    private static func isController(
        _ candidate: UIViewController,
        sameOrDescendantOf ancestor: UIViewController
    ) -> Bool {
        var current: UIViewController? = candidate
        var depth = 0
        while let node = current, depth < 64 {
            if node === ancestor {
                return true
            }
            depth += 1
            current = node.parent
        }
        if candidate.isViewLoaded, ancestor.isViewLoaded, candidate.view.isDescendant(of: ancestor.view) {
            return true
        }
        return false
    }

    private static func isActivePartnerController(_ controller: UIViewController) -> Bool {
        controller.isViewLoaded &&
            controller.view.window != nil &&
            !controller.isBeingDismissed
    }

    private static func isControllerVisible(_ controller: UIViewController, requireWindow: Bool = true) -> Bool {
        guard controller.isViewLoaded,
              !controller.isBeingDismissed,
              let view = controller.view else {
            return false
        }
        if !requireWindow {
            return !view.isHidden && view.alpha > 0.01
        }
        guard let window = view.window, !window.isHidden else {
            return false
        }
        var current: UIView? = view
        while let candidate = current {
            if candidate.isHidden || candidate.alpha <= 0.01 {
                return false
            }
            if candidate === window {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    private static func isStandardContainer(_ controller: UIViewController) -> Bool {
#if !os(tvOS)
        if controller is UIPageViewController {
            return true
        }
#endif
        return controller is UINavigationController ||
            controller is UITabBarController ||
            controller is UISplitViewController
    }

    private static func isVisibleNonStandardDescendant(
        _ child: UIViewController,
        of ancestor: UIViewController,
        requireWindow: Bool = true
    ) -> Bool {
        guard !isStandardContainer(ancestor),
              isControllerVisible(child, requireWindow: requireWindow) else {
            return false
        }
        var current = child.parent
        var depth = 0
        while let candidate = current, depth < 32 {
            depth += 1
            if candidate === ancestor {
                return true
            }
            if isStandardContainer(candidate) {
                return false
            }
            current = candidate.parent
        }
        return false
    }

    private static func topVisibleLeaf(
        from root: UIViewController,
        followPresented: Bool = true,
        skipAlerts: Bool = false,
        depth: Int = 0
    ) -> UIViewController? {
        var current: UIViewController = root
        var currentDepth = depth
        while currentDepth < 32 {
            currentDepth += 1
            if followPresented,
               let presented = current.presentedViewController,
               !presented.isBeingDismissed,
               !skipAlerts || !(presented is UIAlertController) {
                current = presented
                continue
            }
            if let nav = current as? UINavigationController {
                let visible: UIViewController?
                if followPresented,
                   let candidate = nav.visibleViewController,
                   !candidate.isBeingDismissed,
                   !skipAlerts || !(candidate is UIAlertController) {
                    visible = candidate
                } else {
                    visible = nav.topViewController
                }
                if let visible, visible !== current {
                    current = visible
                    continue
                }
            }
            if let tab = current as? UITabBarController,
               let selected = tab.selectedViewController {
                if selected === current { break }
                current = selected
                continue
            }
            if let split = current as? UISplitViewController {
                let children = split.viewControllers
                if children.count > 1 && !split.isCollapsed {
                    return nil
                }
                var visibleChild: UIViewController?
                var idx = children.count - 1
                while idx >= 0 {
                    let candidate = children[idx]
                    if candidate !== current && isControllerVisible(candidate) {
                        visibleChild = candidate
                        break
                    }
                    idx -= 1
                }
                if let visibleChild {
                    current = visibleChild
                    continue
                }
                if let last = children.last, last !== current {
                    current = last
                    continue
                }
            }
            if let page = current as? UIPageViewController {
                let pages = page.viewControllers ?? []
                if pages.count > 1 {
                    return nil
                }
                if let first = pages.first {
                    if first === current { break }
                    current = first
                    continue
                }
            }
            if currentDepth < 32,
               let childContainer = hostingChildContainer(of: current),
               childContainer !== current {
                if let resolvedChild = topVisibleLeaf(
                    from: childContainer,
                    followPresented: followPresented,
                    skipAlerts: skipAlerts,
                    depth: currentDepth
                ) {
                    return resolvedChild
                }
                break
            }
            break
        }
        return current
    }

    private static func hostingChildContainer(of controller: UIViewController) -> UIViewController? {
        let reflected = String(reflecting: type(of: controller))
        guard reflected.contains("UIHostingController<") ||
            reflected.contains("SwiftUI.UIHostingController"),
            controller.isViewLoaded, let hostView = controller.view else {
            return nil
        }
        let hostSize = hostView.bounds.size
        guard hostSize.width > 0, hostSize.height > 0 else {
            return nil
        }
        var match: UIViewController?
        for child in controller.children {
            guard isStandardContainer(child),
                  isActivePartnerController(child),
                  let childView = child.view else {
                continue
            }
            var rect = childView.convert(childView.bounds, to: hostView).intersection(hostView.bounds)
            var cur: UIView? = childView
            var visibleInHost = false
            while let candidate = cur {
                if candidate.isHidden || candidate.alpha <= 0.01 {
                    break
                }
                if candidate === hostView {
                    visibleInHost = true
                    break
                }
                if candidate !== childView, candidate.clipsToBounds {
                    rect = rect.intersection(candidate.convert(candidate.bounds, to: hostView))
                    if rect.isNull || rect.isEmpty {
                        break
                    }
                }
                cur = candidate.superview
            }
            guard visibleInHost, !rect.isNull,
                  rect.size.width >= hostSize.width * 0.8,
                  rect.size.height >= hostSize.height * 0.8 else {
                continue
            }
            if match != nil {
                return nil
            }
            match = child
        }
        return match
    }
}
