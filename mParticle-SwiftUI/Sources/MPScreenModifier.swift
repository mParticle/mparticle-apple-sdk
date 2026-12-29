import mParticle_Apple_SDK
import SwiftUI
import UIKit

public extension View {
    /// Marks this SwiftUI view as a named mParticle screen visit.
    ///
    /// When the view appears, or when `id` or `name` changes while the view is visible,
    /// the modifier claims the current hosting controller and scene cycle through mParticle's
    /// core screen pipeline. It emits a single screen view event with the standard screen ID
    /// pipeline, suppresses any duplicate automatic UIKit screen view for that cycle, and does
    /// not trip the app-version native manual latch.
    ///
    /// Recomposition with the same `name` and `id` and foreground reactivation alone do not
    /// emit additional visits.
    ///
    /// - Parameters:
    ///   - name: The screen name to log. Empty strings are ignored.
    ///   - id: An optional hashable identifier distinguishing logical visits within the same
    ///     view instance (for example, a product or route identifier). Changing `id` while the
    ///     view is visible emits a new screen visit.
    ///   - attributes: Optional custom attributes to attach to the screen view event.
    func mpScreen(
        _ name: String,
        id: AnyHashable? = nil,
        attributes: [String: Any]? = nil
    ) -> some View {
        modifier(MPScreenModifier(name: name, id: id, attributes: attributes))
    }

    /// Opts this SwiftUI view's hosting controller out of automatic UIKit screen tracking.
    ///
    /// Manual `MParticle.sharedInstance().logScreenEvent(_:)` calls continue to upload
    /// normally while automatic tracking is suppressed for the hosting controller.
    ///
    /// - Parameter disabled: Pass `true` (default) to suppress automatic tracking for this
    ///   view's hosting controller, or `false` to re-enable it.
    func mpNoTrack(_ disabled: Bool = true) -> some View {
        modifier(MPNoTrackModifier(disabled: disabled))
    }
}

internal enum MPSwiftUIClaimBridge {
    internal static let claimSelector = NSSelectorFromString("mp_claimSwiftUIScreen:attributes:")
    internal static let controllerKey = "__mp_swiftui_controller"
    internal static let sceneKey = "__mp_swiftui_scene"
    internal static let noTrackKey = "__mp_swiftui_no_track"
    internal static let releaseClaimKey = "__mp_swiftui_release_claim"
    internal static let claimNameKey = "__mp_swiftui_claim_name"
    internal static let claimIdKey = "__mp_swiftui_claim_id"
    internal static let openingKey = "__mp_swiftui_opening"

    private typealias ClaimIMP = @convention(c) (AnyObject, Selector, NSString, NSDictionary?) -> Void

    /// Test-only hook for observing or intercepting hidden-selector invocations.
    internal static var claimHandler: ((String, [String: Any]?) -> Void)?

    internal static func claimScreen(
        name: String,
        attributes: [String: Any]?,
        controller: UIViewController?,
        scene: UIWindowScene?,
        claimId: String? = nil
    ) {
        guard !name.isEmpty else {
            return
        }
        var payload = attributes ?? [:]
        payload.removeValue(forKey: controllerKey)
        payload.removeValue(forKey: sceneKey)
        payload.removeValue(forKey: noTrackKey)
        payload.removeValue(forKey: releaseClaimKey)
        payload.removeValue(forKey: claimNameKey)
        payload.removeValue(forKey: claimIdKey)
        if let controller {
            payload[controllerKey] = controller
        }
        if let resolvedScene = scene ?? controller?.viewIfLoaded?.window?.windowScene {
            payload[sceneKey] = resolvedScene
        }
        if let claimId, !claimId.isEmpty {
            payload[claimIdKey] = claimId
        }
        invoke(screenName: name, payload: payload.isEmpty ? nil : payload)
    }

    internal enum Opening: Int {
        case stopped, built, appeared
    }

    /// Tells core how far a screen is that will be claimed under `claimId` as soon as SwiftUI attaches its view.
    internal static func reportOpening(_ opening: Opening, claimId: String) {
        invoke(screenName: "", payload: [openingKey: NSNumber(value: opening.rawValue), claimIdKey: claimId])
    }

    internal static func setNoTrack(_ disabled: Bool, controller: UIViewController?) {
        guard let controller else {
            return
        }
        let payload: [String: Any] = [
            controllerKey: controller,
            noTrackKey: NSNumber(value: disabled)
        ]
        invoke(screenName: "", payload: payload)
    }

    internal static func releaseClaim(
        name: String?,
        claimId: String? = nil,
        controller: UIViewController?,
        scene: UIWindowScene?
    ) {
        guard let controller else {
            return
        }
        var payload: [String: Any] = [
            controllerKey: controller,
            releaseClaimKey: NSNumber(value: true)
        ]
        if let name, !name.isEmpty {
            payload[claimNameKey] = name
        }
        if let claimId, !claimId.isEmpty {
            payload[claimIdKey] = claimId
        }
        if let resolvedScene = scene ?? controller.viewIfLoaded?.window?.windowScene {
            payload[sceneKey] = resolvedScene
        }
        invoke(screenName: "", payload: payload)
    }

    @discardableResult
    internal static func invoke(
        screenName: String,
        payload: [String: Any]?,
        on instance: MParticle = MParticle.sharedInstance()
    ) -> Bool {
        if let claimHandler {
            claimHandler(screenName, payload)
            return true
        }
        guard instance.responds(to: claimSelector),
              let imp = instance.method(for: claimSelector) else {
            return false
        }
        let function = unsafeBitCast(imp, to: ClaimIMP.self)
        function(instance, claimSelector, screenName as NSString, payload as NSDictionary?)
        return true
    }
}

internal struct MPScreenClaimKey: Equatable {
    let name: String
    let id: AnyHashable?
}

internal final class MPHostContextBox {
    weak var controller: UIViewController?
    weak var scene: UIWindowScene?
    weak var noTrackController: UIViewController?
    var isAppeared = false
    var activeClaimId: String?
    /// Claim ID of a named visit that SwiftUI has built and that is not claimed yet.
    private(set) var pendingClaimId: String?
    var lastClaimedKey: MPScreenClaimKey?
    var appliedNoTrack = false

    func announcePendingClaim(_ opening: MPSwiftUIClaimBridge.Opening) {
        let claimId = pendingClaimId ?? UUID().uuidString
        pendingClaimId = claimId
        MPSwiftUIClaimBridge.reportOpening(opening, claimId: claimId)
    }

    func withdrawPendingClaim() {
        guard let claimId = pendingClaimId else { return }
        pendingClaimId = nil
        MPSwiftUIClaimBridge.reportOpening(.stopped, claimId: claimId)
    }

    func takeClaimId() -> String {
        let claimId = pendingClaimId ?? UUID().uuidString
        pendingClaimId = nil
        return claimId
    }

    deinit {
        if appliedNoTrack, let target = noTrackController {
            if Thread.isMainThread {
                MPSwiftUIClaimBridge.setNoTrack(false, controller: target)
            } else {
                DispatchQueue.main.async {
                    MPSwiftUIClaimBridge.setNoTrack(false, controller: target)
                }
            }
        }
    }
}

internal struct MPScreenModifier: ViewModifier {
    let name: String
    let id: AnyHashable?
    let attributes: [String: Any]?

    @State private var hostBox = MPHostContextBox()

    private var claimKey: MPScreenClaimKey {
        MPScreenClaimKey(name: name, id: id)
    }

    func body(content: Content) -> some View {
        content
            .background(
                MPHostAnchorRepresentable(
                    onMake: {
                        // Runs before any `onAppear` on the page, so an offer from there already finds this visit.
                        if !hostBox.isAppeared && !name.isEmpty {
                            hostBox.announcePendingClaim(.built)
                        }
                    },
                    onResolve: { controller, scene in
                        if let controller {
                            hostBox.controller = controller
                        }
                        if let scene {
                            hostBox.scene = scene
                        }
                        flushPendingClaimIfNeeded()
                    },
                    onDismantle: {
                        hostBox.withdrawPendingClaim()
                    }
                )
                .allowsHitTesting(false)
            )
            .onAppear {
                handleAppear()
            }
            .onDisappear {
                hostBox.withdrawPendingClaim()
                if let claimId = hostBox.activeClaimId {
                    MPSwiftUIClaimBridge.releaseClaim(
                        name: hostBox.lastClaimedKey?.name,
                        claimId: claimId,
                        controller: hostBox.controller,
                        scene: hostBox.scene
                    )
                    hostBox.activeClaimId = nil
                }
                hostBox.isAppeared = false
                hostBox.lastClaimedKey = nil
            }
            .mpOnChange(of: claimKey) { newKey in
                handleClaimKeyChange(newKey)
            }
    }

    private func handleAppear() {
        let key = claimKey
        if hostBox.isAppeared && hostBox.lastClaimedKey == key {
            return
        }
        hostBox.isAppeared = true
        hostBox.lastClaimedKey = key
        guard !key.name.isEmpty else {
            hostBox.withdrawPendingClaim()
            return
        }
        if hostBox.controller == nil {
            hostBox.announcePendingClaim(.appeared)
            return
        }
        let claimId = hostBox.takeClaimId()
        hostBox.activeClaimId = claimId
        MPSwiftUIClaimBridge.claimScreen(
            name: key.name,
            attributes: attributes,
            controller: hostBox.controller,
            scene: hostBox.scene,
            claimId: claimId
        )
    }

    private func flushPendingClaimIfNeeded() {
        guard hostBox.pendingClaimId != nil,
              hostBox.isAppeared,
              hostBox.controller != nil,
              let key = hostBox.lastClaimedKey,
              !key.name.isEmpty else {
            return
        }
        let claimId = hostBox.takeClaimId()
        hostBox.activeClaimId = claimId
        MPSwiftUIClaimBridge.claimScreen(
            name: key.name,
            attributes: attributes,
            controller: hostBox.controller,
            scene: hostBox.scene,
            claimId: claimId
        )
    }

    private func handleClaimKeyChange(_ newKey: MPScreenClaimKey) {
        guard hostBox.isAppeared, hostBox.lastClaimedKey != newKey else {
            return
        }
        let previousName = hostBox.lastClaimedKey?.name
        hostBox.lastClaimedKey = newKey
        // An offer that waits for the previous visit must not get the ID of this one.
        hostBox.withdrawPendingClaim()
        guard !newKey.name.isEmpty else {
            if let claimId = hostBox.activeClaimId {
                MPSwiftUIClaimBridge.releaseClaim(
                    name: previousName,
                    claimId: claimId,
                    controller: hostBox.controller,
                    scene: hostBox.scene
                )
                hostBox.activeClaimId = nil
            }
            return
        }
        if hostBox.controller == nil {
            hostBox.announcePendingClaim(.appeared)
            return
        }
        let claimId = hostBox.takeClaimId()
        hostBox.activeClaimId = claimId
        MPSwiftUIClaimBridge.claimScreen(
            name: newKey.name,
            attributes: attributes,
            controller: hostBox.controller,
            scene: hostBox.scene,
            claimId: claimId
        )
    }
}

internal struct MPNoTrackModifier: ViewModifier {
    let disabled: Bool

    @State private var hostBox = MPHostContextBox()

    func body(content: Content) -> some View {
        content
            .background(
                MPHostAnchorRepresentable(
                    onResolve: { controller, scene in
                        if let controller {
                            hostBox.controller = controller
                        }
                        if let scene {
                            hostBox.scene = scene
                        }
                        applyNoTrack(disabled, to: hostBox.controller)
                    },
                    onDismantle: {
                        releaseNoTrack()
                    }
                )
                .allowsHitTesting(false)
            )
            .onAppear {
                applyNoTrack(disabled, to: hostBox.controller)
            }
            .mpOnChange(of: disabled) { newValue in
                applyNoTrack(newValue, to: hostBox.controller)
            }
    }

    private func releaseNoTrack() {
        if hostBox.appliedNoTrack {
            if let target = hostBox.noTrackController {
                MPSwiftUIClaimBridge.setNoTrack(false, controller: target)
            }
            hostBox.appliedNoTrack = false
            hostBox.noTrackController = nil
        }
    }

    private func applyNoTrack(_ value: Bool, to controller: UIViewController?) {
        if value {
            guard let controller else {
                return
            }
            if hostBox.appliedNoTrack {
                if hostBox.noTrackController === controller {
                    return
                }
                if let previous = hostBox.noTrackController {
                    MPSwiftUIClaimBridge.setNoTrack(false, controller: previous)
                }
            }
            MPSwiftUIClaimBridge.setNoTrack(true, controller: controller)
            hostBox.appliedNoTrack = true
            hostBox.noTrackController = controller
        } else {
            releaseNoTrack()
        }
    }
}

internal final class MPHostAnchorView: UIView {
    var onResolve: ((UIViewController?, UIWindowScene?) -> Void)?
    var onDismantle: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        resolveHost()
    }

    func resolveHost() {
        let controller = enclosingViewController()
        let scene = window?.windowScene ?? controller?.viewIfLoaded?.window?.windowScene
        onResolve?(controller, scene)
    }

    private func enclosingViewController() -> UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let viewController = current as? UIViewController {
                return viewController
            }
            responder = current.next
        }
        return nil
    }
}

internal struct MPHostAnchorRepresentable: UIViewRepresentable {
    let onMake: (() -> Void)?
    let onResolve: (UIViewController?, UIWindowScene?) -> Void
    let onDismantle: (() -> Void)?

    init(
        onMake: (() -> Void)? = nil,
        onResolve: @escaping (UIViewController?, UIWindowScene?) -> Void,
        onDismantle: (() -> Void)? = nil
    ) {
        self.onMake = onMake
        self.onResolve = onResolve
        self.onDismantle = onDismantle
    }

    func makeUIView(context: Context) -> MPHostAnchorView {
        let view = MPHostAnchorView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onResolve = onResolve
        view.onDismantle = onDismantle
        onMake?()
        return view
    }

    func updateUIView(_ uiView: MPHostAnchorView, context: Context) {
        uiView.onResolve = onResolve
        uiView.onDismantle = onDismantle
        if uiView.window != nil {
            uiView.resolveHost()
        }
    }

    static func dismantleUIView(_ uiView: MPHostAnchorView, coordinator: ()) {
        uiView.onDismantle?()
        uiView.onResolve = nil
        uiView.onDismantle = nil
    }
}

private extension View {
    @ViewBuilder
    func mpOnChange<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, tvOS 17.0, *) {
            onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            onChange(of: value, perform: action)
        }
    }
}
