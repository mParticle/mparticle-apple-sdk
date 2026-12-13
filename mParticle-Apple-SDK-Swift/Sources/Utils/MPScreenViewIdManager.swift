import Foundation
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
    private let snapshotProvider: () -> MPScreenSnapshot
    private var currentRecord: BoundRecord?
    private var pendingRecord: PendingRecord?
    private var suppressNextUnboundPlacement = false
    private weak var suppressedController: UIViewController?
    private weak var suppressedScene: UIScene?
    private var generation: UInt64 = 0

    init(
        clock: @escaping () -> TimeInterval = { Date().timeIntervalSinceReferenceDate },
        snapshotProvider: @escaping () -> MPScreenSnapshot = { MPScreenViewIdManager.resolveVisibleScreenSnapshot() }
    ) {
        self.clock = clock
        self.snapshotProvider = snapshotProvider
    }

    func currentGeneration() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return generation
    }

    func mintOrAdoptScreenViewId(callerId: String?, optOut: Bool, snapshot: MPScreenSnapshot? = nil) -> String? {
        if optOut {
            return nil
        }
        let startGeneration = currentGeneration()
        let validCallerId = Self.validatedCallerId(callerId)
        let resolvedSnapshot = snapshot ?? snapshotProvider()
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
        let resolvedSnapshot = snapshot ?? snapshotProvider()
        guard resolvedSnapshot.isResolved, !resolvedSnapshot.isOverlay else {
            return
        }
        lock.lock()
        defer { lock.unlock() }
        if let current = currentRecord,
           resolvedSnapshot.matches(controller: current.controller, scene: current.scene) {
            currentRecord = nil
        }
        if let pending = pendingRecord,
           resolvedSnapshot.matches(controller: pending.controller, scene: pending.scene) {
            pendingRecord = nil
        }
        if suppressedController != nil,
           resolvedSnapshot.matches(controller: suppressedController, scene: suppressedScene) {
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
        let resolvedSnapshot = snapshot ?? snapshotProvider()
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
               resolvedSnapshot.matches(controller: current.controller, scene: current.scene) {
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
           resolvedSnapshot.matches(controller: current.controller, scene: current.scene) {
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
        let resolvedSnapshot = snapshot ?? snapshotProvider()
        guard resolvedSnapshot.isResolved else {
            return nil
        }
        lock.lock()
        defer { lock.unlock() }
        guard let current = currentRecord,
              resolvedSnapshot.matches(controller: current.controller, scene: current.scene) else {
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
        return snapshot.matches(controller: pending.controller, scene: pending.scene)
    }

    static func validatedCallerId(_ callerId: String?) -> String? {
        guard let callerId else { return nil }
        guard callerId.utf16.count <= maxScreenViewIdLength else { return nil }
        guard !callerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return callerId
    }

    static func isOverlayViewController(_ viewController: UIViewController) -> Bool {
        let fullName = NSStringFromClass(type(of: viewController))
        let className = String(fullName.split(separator: ".").last ?? Substring(fullName))
        return className.hasPrefix("RoktModal") ||
            className.hasPrefix("RoktUX") ||
            className.hasPrefix("RoktOverlay") ||
            className.contains("SFSafariViewController") ||
            className.contains("SFAuthenticationViewController") ||
            className.contains("PayPal") ||
            className.contains("STPPayment") ||
            className.contains("PaymentSheet")
    }

    static func resolveVisibleScreenSnapshot() -> MPScreenSnapshot {
        guard Thread.isMainThread, !MPStateMachinePRIVATE.isAppExtension() else {
            return .unresolved
        }
        guard let application = UIApplication.value(forKey: "sharedApplication") as? UIApplication else {
            return .unresolved
        }
        let windowScenes = application.connectedScenes.compactMap { $0 as? UIWindowScene }
        if !windowScenes.isEmpty {
            let activeScenes = windowScenes.filter { $0.activationState == .foregroundActive }
            let candidateScenes = activeScenes.isEmpty
                ? windowScenes.filter { $0.activationState == .foregroundInactive }
                : activeScenes
            guard candidateScenes.count == 1 else {
                return candidateScenes.count > 1 ? .ambiguous : .unresolved
            }
            let scene = candidateScenes[0]
            let keyWindow =
                scene.windows.first(where: { $0.isKeyWindow && !$0.isHidden && $0.rootViewController != nil }) ??
                scene.windows.last(where: { !$0.isHidden && $0.rootViewController != nil })
            guard let root = keyWindow?.rootViewController else {
                return .unresolved
            }
            return resolveFromRoot(root, scene: scene)
        }

        // Legacy AppDelegate window lifecycle without UIScene.
        let legacyWindows = (application.value(forKey: "windows") as? [UIWindow]) ?? []
        let keyWindow =
            legacyWindows.first(where: { $0.isKeyWindow && !$0.isHidden && $0.rootViewController != nil }) ??
            legacyWindows.last(where: { !$0.isHidden && $0.rootViewController != nil })
        guard let root = keyWindow?.rootViewController else {
            return .unresolved
        }
        return resolveFromRoot(root, scene: nil)
    }

    static func resolveFromRoot(_ root: UIViewController, scene: UIScene?) -> MPScreenSnapshot {
        guard let leaf = topVisibleLeaf(from: root) else {
            return .ambiguous
        }
        if isOverlayViewController(leaf) {
            var presenter = leaf.presentingViewController
            var depth = 0
            while let candidate = presenter, depth < 16 {
                depth += 1
                if isOverlayViewController(candidate) {
                    presenter = candidate.presentingViewController
                    continue
                }
                guard let partnerLeaf = topVisibleLeaf(from: candidate, followPresented: false) else {
                    return .ambiguous
                }
                if isOverlayViewController(partnerLeaf) {
                    presenter = candidate.presentingViewController
                    continue
                }
                if partnerLeaf.isViewLoaded, !partnerLeaf.isBeingDismissed {
                    return MPScreenSnapshot(controller: partnerLeaf, scene: scene, isOverlay: true)
                }
                return .unresolved
            }
            return .unresolved
        }
        guard isActivePartnerController(leaf) else {
            return .unresolved
        }
        return MPScreenSnapshot(controller: leaf, scene: scene, isOverlay: false)
    }

    private static func isActivePartnerController(_ controller: UIViewController) -> Bool {
        controller.isViewLoaded &&
            controller.view.window != nil &&
            !controller.isBeingDismissed
    }

    private static func topVisibleLeaf(
        from root: UIViewController,
        followPresented: Bool = true
    ) -> UIViewController? {
        var current: UIViewController = root
        var depth = 0
        while depth < 32 {
            depth += 1
            if followPresented,
               let presented = current.presentedViewController,
               !presented.isBeingDismissed {
                current = presented
                continue
            }
            if let nav = current as? UINavigationController,
               let visible = followPresented ? (nav.visibleViewController ?? nav.topViewController) : nav.topViewController {
                if visible === current { break }
                current = visible
                continue
            }
            if let tab = current as? UITabBarController,
               let selected = tab.selectedViewController {
                if selected === current { break }
                current = selected
                continue
            }
            if let split = current as? UISplitViewController {
                if split.viewControllers.count > 1 && !split.isCollapsed {
                    return nil
                }
                if let last = split.viewControllers.last {
                    if last === current { break }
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
            break
        }
        return current
    }
}
