import Foundation
import mParticle_Apple_SDK
import RoktContracts
import Rokt_Widget

/// Test seam around the static Rokt SDK API.
///
/// Production uses `DefaultMPRoktSDKClient`; tests inject a recorder so the Swift implementation
/// can be verified without starting the Rokt SDK or relying on Objective-C runtime mocks.
protocol MPRoktSDKClient {
    func initialize(tagID: String, sdkVersion: String, kitVersion: String, wrapperSdkVersion: String?)
    func setCustomBaseURL(_ url: URL)
    func setLogLevel(_ level: RoktLogLevel)
    func setFrameworkType(_ type: RoktFrameworkType)
    func setFrameworkType(_ type: RoktFrameworkType, wrapperSdkVersion: String)
    func selectPlacements(
        identifier: String,
        attributes: [String: String],
        placements: [String: RoktEmbeddedView]?,
        config: RoktConfig?,
        options: RoktPlacementOptions?,
        onEvent: ((RoktEvent) -> Void)?
    )
    func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?
    )
    func registerPaymentExtension(_ paymentExtension: PaymentExtension, config: [String: String])
    func purchaseFinalized(identifier: String, catalogItemID: String, success: Bool)
    func events(identifier: String, onEvent: ((RoktEvent) -> Void)?)
    func globalEvents(onEvent: @escaping (RoktEvent) -> Void)
    func close()
    func setSession(_ session: RoktSession)
    func getSession() -> RoktSession?
    func setSessionID(_ sessionID: String)
    func getSessionID() -> String?
    func clearSession()
    func handleURLCallback(_ url: URL) -> Bool
    func logMParticleAPICall(_ code: String)
}

/// Test seam around mParticle identity state and identify requests.
protocol MPRoktIdentityClient: AnyObject {
    var currentUser: MParticleUser? { get }
    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    )
}

/// Production adapter that forwards the identity operations used during placement preparation.
private final class DefaultMPRoktIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser? {
        MParticle.sharedInstance().identity.currentUser
    }

    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {
        MParticle.sharedInstance().identity.identify(request, completion: completion)
    }
}

/// Production adapter for the Rokt static API.
private final class DefaultMPRoktSDKClient: MPRoktSDKClient {
    func initialize(tagID: String, sdkVersion: String, kitVersion: String, wrapperSdkVersion: String?) {
        Rokt.initWith(
            roktTagId: tagID,
            mParticleSdkVersion: sdkVersion,
            mParticleKitVersion: kitVersion,
            mParticleWrapperSdkVersion: wrapperSdkVersion
        )
    }

    func setCustomBaseURL(_ url: URL) { Rokt.setCustomBaseURL(url) }
    func setLogLevel(_ level: RoktLogLevel) { Rokt.setLogLevel(level) }
    func setFrameworkType(_ type: RoktFrameworkType) { Rokt.setFrameworkType(frameworkType: type) }
    func setFrameworkType(_ type: RoktFrameworkType, wrapperSdkVersion: String) {
        Rokt.setFrameworkType(frameworkType: type, wrapperSdkVersion: wrapperSdkVersion)
    }

    func selectPlacements(
        identifier: String,
        attributes: [String: String],
        placements: [String: RoktEmbeddedView]?,
        config: RoktConfig?,
        options: RoktPlacementOptions?,
        onEvent: ((RoktEvent) -> Void)?
    ) {
        Rokt.selectPlacements(
            identifier: identifier,
            attributes: attributes,
            placements: placements,
            config: config,
            placementOptions: options,
            onEvent: onEvent
        )
    }

    func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?
    ) {
        Rokt.selectShoppableAds(
            identifier: identifier,
            attributes: attributes,
            config: config,
            onEvent: onEvent
        )
    }

    func registerPaymentExtension(_ paymentExtension: PaymentExtension, config: [String: String]) {
        Rokt.registerPaymentExtension(paymentExtension, config: config)
    }

    func purchaseFinalized(identifier: String, catalogItemID: String, success: Bool) {
        Rokt.purchaseFinalized(identifier: identifier, catalogItemId: catalogItemID, success: success)
    }

    func events(identifier: String, onEvent: ((RoktEvent) -> Void)?) {
        Rokt.events(identifier: identifier, onEvent: onEvent)
    }

    func globalEvents(onEvent: @escaping (RoktEvent) -> Void) { Rokt.globalEvents(onEvent: onEvent) }
    func close() { Rokt.close() }
    func setSession(_ session: RoktSession) { Rokt.setSession(session) }
    func getSession() -> RoktSession? { Rokt.getSession() }
    @available(*, deprecated)
    func setSessionID(_ sessionID: String) { Rokt.setSessionId(sessionId: sessionID) }
    @available(*, deprecated)
    func getSessionID() -> String? { Rokt.getSessionId() }
    func clearSession() { Rokt.clearSession() }
    func handleURLCallback(_ url: URL) -> Bool { Rokt.handleURLCallback(with: url) }
    func logMParticleAPICall(_ code: String) { Rokt.logMParticleApiCall(code) }
}

/// Owns Rokt kit behavior while `MPKitRokt` retains the stable Objective-C runtime boundary.
///
/// `MPKitRokt.m` creates this object and forwards `MPKitProtocol` and
/// `MPRoktKitDispatchTarget` selectors to it. Keeping registration and selector declarations in
/// Objective-C preserves existing package and runtime behavior while the implementation lives here.
@objc(MPRoktKitImplementation)
public final class MPRoktKitImplementation: NSObject {
    private enum Constants {
        static let kitCode = 181
        static let kitVersion = "9.11.0"
        static let sandbox = "sandbox"
        static let noFunctional = "noFunctional"
        static let noTargeting = "noTargeting"
        static let doNotShareOrSell = "doNotShareOrSell"
        static let gpcEnabled = "gpcEnabled"
        static let noTargetingUserAttribute = "$NoTargeting"
        static let mapping = "placementAttributesMapping"
        static let mappingSource = "map"
        static let mappingDestination = "value"
        static let consentMapping = "consentMappingSDK"
        static let hashedEmailIdentity = "hashedEmailUserIdentityType"
        static let stripePublishableKey = "stripePublishableKey"
        static let emailSHA256 = "emailsha256"
        static let mpid = "mpid"
        static let screenViewId = "screen_view_id"
        static let maxScreenViewIdLength = 4096
    }

    /// Payment and order attributes that describe one placement call only. Rokt receives them only
    /// on the call that passes them with a non-empty value and never from a stored value, so a later
    /// call that omits one cannot carry an earlier order's value. With core 9.6.0+ the kit does not
    /// save them to the profile; earlier cores save placement attributes themselves, and there the
    /// kit also writes the mapped names so the connection filters apply. The kit removes nothing.
    ///
    /// Keys match after `normalizedAttributeKey`, so `paymentType`, `payment_type` and
    /// `Payment-Type` are all `paymenttype`. Any key starting with `paymentserviceprovider` also
    /// matches. The list is shared with the Android and web kits.
    static let perCallAttributes: Set<String> = [
        "paymenttype", "rawpaymenttype", "paymentmethod", "ccbin", "rawccbin", "paymentbinfirst6",
        "cardtype", "last4", "paypalpayerid", "confirmationref", "confirmationnum",
        "confirmationnumber", "orderid", "ordernumber", "transactionid", "amount", "totalprice",
        "subtotal", "tax", "shipping", "discount", "currency", "cartitems", "quantity",
        "conversiontype"
    ]
    static let perCallAttributePrefix = "paymentserviceprovider"

    /// Lowercases `key` and keeps only `a-z`, `0-9` and `.`.
    static func normalizedAttributeKey(_ key: String) -> String {
        String(String.UnicodeScalarView(key.lowercased().unicodeScalars.filter { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "."
        }))
    }

    static func validatedScreenViewId(_ value: String?) -> String? {
        guard let value else { return nil }
        guard value.utf16.count <= Constants.maxScreenViewIdLength else { return nil }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }

    static func isPerCallAttribute(_ key: String) -> Bool {
        let normalized = normalizedAttributeKey(key)
        return perCallAttributes.contains(normalized) || normalized.hasPrefix(perCallAttributePrefix)
    }

    // SwiftUI layout construction does not have an MPKitRokt instance, so it resolves the current
    // workspace through this weak reference. It is cleared during a workspace switch.
    private static weak var activeInstance: MPRoktKitImplementation?
    private static let activeInstanceLock = NSLock()
    private static var workspaceEpoch: UInt64 = 0
    private static var attributeEpoch: UInt64 = 0
    private static var layoutSessionInvalidationHandler: (() -> Void)?
    private static var layoutWorkspaceStopHandler: ((ClosedRange<UInt64>) -> Void)?
    private static var didRegisterGlobalEvents = false
    private var ownedWorkspaceEpochRange: ClosedRange<UInt64>?
    // The session id the app last handed to the kit. A refreshed token for the same id is not a new
    // session, so it must not invalidate layouts that are already on screen.
    private let requestedSessionIDLock = NSLock()
    private var requestedSessionID: String?
    private var hasRequestedSessionID = false

    @objc public var configuration: [AnyHashable: Any]? {
        didSet {
            advanceAttributeEpochIfActive()
            let previous = consentMappings
            consentMappings = parsedConsentMappings(configuration?[Constants.consentMapping])
            // A changed mapping applies now, so clearing it also lifts a $NoTargeting that consent set.
            if started, !previous.elementsEqual(consentMappings, by: ==) {
                syncNoTargetingAfterIdentityChange(currentFilteredUser(fallback: nil))
            }
        }
    }
    @objc public private(set) var started = false
    // GDPR purposes, trimmed and lowercased as core stores them, and the privacy flag each declines.
    private(set) var consentMappings: [(purpose: String, flag: String)] = []
    private var reportedConsentMappingProblems: Set<String> = []

    // These closures bridge operations that are intentionally kept at the Objective-C boundary:
    // variadic kit logging, the core message queue, and access to the connection-filtered user.
    @objc public var warningHandler: ((String) -> Void)?
    @objc public var afterPendingAttributeWrites: ((@escaping () -> Void) -> Void)?
    @objc public var filterUserAttributes: (([String: Any], FilteredMParticleUser) -> [String: Any]?)?

    private weak var owner: (any MPKitProtocol)?
    private weak var kitAPI: MPKitAPI?
    private let roktClient: MPRoktSDKClient
    private let identityClient: MPRoktIdentityClient
    private let storedWrapperSdk: () -> (MPWrapperSdk, String?)
    private let pendingAttributesLock = NSLock()
    private var pendingMappedAttributes: [String: String] = [:]
    private var pendingClearedPrivacyKeys: Set<String> = []
    private var pendingAttributesUserID: NSNumber?
    private var pendingAttributesGeneration: UInt = 0
    private let preparationQueueLock = NSRecursiveLock()
    private var preparationQueue: [(UInt, (UInt) -> Void)] = []
    private var preparationInProgress = false
    private var preparationGeneration: UInt = 0
    private var preparationSequence: UInt = 0
    // Newest preparation that passed each canonical privacy key, per MPID. At most four entries per
    // MPID seen in this process, so it stays small and is never pruned.
    private var privacySequenceByUserID: [NSNumber: [String: UInt]] = [:]
    private var stoppedAtSequence: UInt = 0
    // The newest preparation that fired its own identify. An older identify callback is dropped.
    private var lastIdentifySequence: UInt = 0
    // The `$NoTargeting` result of the last placement-call sync, per MPID. An identity change counts
    // it as a source, so a per-call opt-out lasts until that user's next placement call even when
    // the identity callback runs after the call's own identify. In memory only, like the web flag.
    private var placementNoTargetingByUserID: [NSNumber: Bool] = [:]
    // The `$NoTargeting` state the kit last asked core to write, per MPID, from any sync.
    private var requestedNoTargetingTagByUserID: [NSNumber: Bool] = [:]
    private struct AbsorbedLayoutIdentify {
        let token: UInt64
        let previousUserID: Int64?
        let previousGeneration: UInt64
        let email: String?
        let hashedEmail: String?
        let expectedIdentities: [NSNumber: String]
        var identifiedUserID: Int64?
        var targetGeneration: UInt64?
        var completed: Bool
        var pendingCount: UInt
    }

    // Tracks the active user for SwiftUI layout invalidation tokens so external user switches,
    // logouts, and known-account switches invalidate mounted layouts while an anonymous layout's
    // own mismatched-email identify does not tear down that layout.
    private var hasObservedLayoutUserID = false
    private var lastObservedLayoutUserID: Int64?
    private var layoutUserGeneration: UInt64 = 0
    private var nextLayoutIdentifyToken: UInt64 = 0
    private var absorbedLayoutIdentify: AbsorbedLayoutIdentify?

    /// Entry point used by the Objective-C shell in production.
    @objc public override convenience init() {
        self.init(
            roktClient: DefaultMPRoktSDKClient(),
            identityClient: DefaultMPRoktIdentityClient()
        )
    }

    init(
        roktClient: MPRoktSDKClient,
        identityClient: MPRoktIdentityClient? = nil,
        storedWrapperSdk: @escaping () -> (MPWrapperSdk, String?) = {
            (MParticle._wrapperSdk_internal(), MParticle._wrapperSdkVersion_internal())
        }
    ) {
        self.roktClient = roktClient
        self.identityClient = identityClient ?? DefaultMPRoktIdentityClient()
        self.storedWrapperSdk = storedWrapperSdk
        super.init()
    }

    /// Injects the shell and its kit API after the container creates `MPKitRokt`.
    ///
    /// The references are weak because the Objective-C shell owns this implementation.
    @objc public func setContext(owner: any MPKitProtocol, kitAPI: MPKitAPI?) {
        self.owner = owner
        self.kitAPI = kitAPI
    }

    // MARK: - Lifecycle

    /// Validates the dashboard configuration and initializes Rokt for the current workspace.
    ///
    /// Rokt reports completion through its global event stream; `start()` is invoked only after a
    /// successful `InitComplete` event.
    @objc(didFinishLaunchingWithConfiguration:)
    public func didFinishLaunching(configuration: [AnyHashable: Any]) -> MPKitExecStatus {
        guard let partnerID = configuration["accountId"] as? String, !partnerID.isEmpty else {
            return status(.requirementsNotMet)
        }

        self.configuration = configuration
        Self.setActiveInstance(self)
        Self.log("Attempting to initialize Rokt with Kit Version: \(Constants.kitVersion)")
        applyMParticleLogLevel()
        registerGlobalEventsIfNeeded()

        if let customBaseURL = MParticle.sharedInstance().networkOptions?.customBaseURL {
            roktClient.setCustomBaseURL(customBaseURL)
        }

        let (wrapperSDK, wrapperSDKVersion) = storedWrapperSdk()
        if wrapperSDK != MPWrapperSdk.none {
            roktClient.setFrameworkType(Self.roktFrameworkType(wrapperSDK))
        }

        roktClient.initialize(
            tagID: partnerID,
            sdkVersion: MParticle.sharedInstance().version,
            kitVersion: Constants.kitVersion,
            wrapperSdkVersion: wrapperSDK == MPWrapperSdk.none ? nil : wrapperSDKVersion
        )
        return status(.success)
    }

    /// Marks the kit active and posts the notification consumed by the core kit container.
    @objc public func start() {
        guard !started else { return }
        started = true
        applyStoredWrapperSdk()
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .mParticleKitDidBecomeActive,
                object: nil,
                userInfo: [mParticleKitInstanceKey: NSNumber(value: Constants.kitCode)]
            )
        }
    }

    /// Core forwards `setWrapperSdk:version:` only to active kits, and this kit becomes active in
    /// `start()`, after Rokt init. A wrapper that identified itself after launch but before then
    /// reached neither path, so `start()` applies what core stored.
    private func applyStoredWrapperSdk() {
        let (wrapperSDK, wrapperSDKVersion) = storedWrapperSdk()
        guard wrapperSDK != MPWrapperSdk.none else { return }
        let frameworkType = Self.roktFrameworkType(wrapperSDK)
        if let wrapperSDKVersion, !wrapperSDKVersion.isEmpty {
            roktClient.setFrameworkType(frameworkType, wrapperSdkVersion: wrapperSDKVersion)
        } else {
            roktClient.setFrameworkType(frameworkType)
        }
    }

    /// Re-syncs `$NoTargeting` for the user an identity call switched to, from that user's own
    /// sources: the profile `noTargeting` key, that user's last placement call in this process and
    /// that user's mapped GDPR consent.
    /// A callback for a user who is no longer current is ignored; the newer change syncs instead.
    @objc public func syncNoTargetingAfterIdentityChange(_ filteredUser: FilteredMParticleUser?) {
        guard let filteredUser,
              let user = identityClient.currentUser,
              user.userId == filteredUser.userId else {
            return
        }
        advanceAttributeEpochIfActive()
        var sources = Self.extractedPrivacyAttributes(Self.valuesAsStrings(user.userAttributes))
        preparationQueueLock.lock()
        let lastPlacementOptedOut = placementNoTargetingByUserID[user.userId] == true
        preparationQueueLock.unlock()
        if lastPlacementOptedOut {
            sources[Constants.noTargeting] = "true"
        }
        syncNoTargetingAttribute(
            effectivePrivacyAttributes: sources,
            filteredUser: nil,
            targetUser: user,
            consentOptedOut: consentPrivacyAttributes(filteredUser)[Constants.noTargeting] != nil,
            recordsPlacementResult: false
        )
    }

    /// Re-syncs `$NoTargeting` for the current user after a consent change. Without a consent
    /// mapping consent has no effect on the kit, so nothing is written.
    @objc public func syncNoTargetingAfterConsentChange() {
        guard !consentMappings.isEmpty else { return }
        advanceAttributeEpochIfActive()
        syncNoTargetingAfterIdentityChange(currentFilteredUser(fallback: nil))
    }

    /// Ends the current workspace and removes all workspace- and user-scoped state.
    @objc public func stop() {
        Self.log("Stopping Rokt Kit for workspace switch and clearing the Rokt session")
        let invalidationHandler: (() -> Void)?
        let stopHandler: ((ClosedRange<UInt64>) -> Void)?
        let stoppedEpochs: ClosedRange<UInt64>?
        Self.activeInstanceLock.lock()
        stoppedEpochs = ownedWorkspaceEpochRange
        ownedWorkspaceEpochRange = nil
        stopHandler = stoppedEpochs == nil ? nil : Self.layoutWorkspaceStopHandler
        if Self.activeInstance === self {
            Self.activeInstance = nil
            Self.workspaceEpoch &+= 1
            Self.attributeEpoch &+= 1
            invalidationHandler = Self.layoutSessionInvalidationHandler
        } else {
            invalidationHandler = nil
        }
        Self.activeInstanceLock.unlock()
        invalidationHandler?()
        if let stoppedEpochs {
            stopHandler?(stoppedEpochs)
        }
        preparationQueueLock.lock()
        preparationGeneration &+= 1
        preparationSequence &+= 1
        stoppedAtSequence = preparationSequence
        privacySequenceByUserID = [:]
        placementNoTargetingByUserID = [:]
        requestedNoTargetingTagByUserID = [:]
        hasObservedLayoutUserID = false
        lastObservedLayoutUserID = nil
        layoutUserGeneration = 0
        absorbedLayoutIdentify = nil
        preparationQueue = []
        preparationInProgress = false
        roktClient.close()
        roktClient.clearSession()
        preparationQueueLock.unlock()
        started = false
        configuration = nil
        pendingAttributesLock.lock()
        pendingMappedAttributes = [:]
        pendingClearedPrivacyKeys = []
        pendingAttributesUserID = nil
        pendingAttributesLock.unlock()
    }

    // MARK: - Placement APIs

    /// Prepares filtered attributes and then invokes Rokt's standard placement API.
    ///
    /// Preparation may complete asynchronously when a legacy-core write barrier is required. The
    /// call-time `RoktPlacementOptions` supplied by core is preserved.
    @objc(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:)
    public func selectPlacements(
        identifier: String?,
        attributes: [String: String],
        embeddedViews: [String: RoktEmbeddedView]?,
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?,
        filteredUser: FilteredMParticleUser,
        options: RoktPlacementOptions?
    ) -> MPKitExecStatus {
        selectPlacements(
            identifier: identifier,
            attributes: attributes,
            embeddedViews: embeddedViews,
            config: config,
            onEvent: onEvent,
            filteredUser: filteredUser,
            options: options,
            screenViewId: nil
        )
    }

    @objc(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:screenViewId:)
    public func selectPlacements(
        identifier: String?,
        attributes: [String: String],
        embeddedViews: [String: RoktEmbeddedView]?,
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?,
        filteredUser: FilteredMParticleUser,
        options: RoktPlacementOptions?,
        screenViewId: String?
    ) -> MPKitExecStatus {
        prepareAttributes(
            attributes,
            filteredUser: filteredUser,
            screenViewId: screenViewId,
            allowEmptyOverrides: true
        ) { finalAttributes, _ in
            Self.logPlacementEvent(name: "selectPlacements", attributes: finalAttributes)
            let views = self.confirmedEmbeddedViews(embeddedViews)
            let placementOptions = options ?? RoktPlacementOptions(timestamp: 0)
            self.roktClient.selectPlacements(
                identifier: identifier ?? "",
                attributes: finalAttributes,
                placements: views,
                config: config,
                options: placementOptions,
                onEvent: onEvent
            )
        }
        return status(.success)
    }

    /// Uses the same attribute pipeline as standard placements before selecting Shoppable Ads.
    @objc(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:)
    public func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?,
        filteredUser: FilteredMParticleUser
    ) -> MPKitExecStatus {
        selectShoppableAds(
            identifier: identifier,
            attributes: attributes,
            config: config,
            onEvent: onEvent,
            filteredUser: filteredUser,
            screenViewId: nil
        )
    }

    @objc(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:screenViewId:)
    public func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?,
        filteredUser: FilteredMParticleUser,
        screenViewId: String?
    ) -> MPKitExecStatus {
        prepareAttributes(attributes, filteredUser: filteredUser, screenViewId: screenViewId) { finalAttributes, _ in
            Self.logPlacementEvent(name: "selectShoppableAds", attributes: finalAttributes)
            self.roktClient.selectShoppableAds(
                identifier: identifier,
                attributes: finalAttributes,
                config: config,
                onEvent: onEvent
            )
        }
        return status(.success)
    }

    // MARK: - Rokt API forwarding

    /// Registers a payment extension and adds the dashboard Stripe key when configured.
    @objc(registerPaymentExtension:)
    public func registerPaymentExtension(_ paymentExtension: PaymentExtension) -> MPKitExecStatus {
        var paymentConfig: [String: String] = [:]
        if let stripeKey = configuration?[Constants.stripePublishableKey] as? String, !stripeKey.isEmpty {
            paymentConfig["stripeKey"] = stripeKey
        }
        roktClient.registerPaymentExtension(paymentExtension, config: paymentConfig)
        return status(.success)
    }

    /// Forwards purchase completion after validating the Objective-C nullable arguments.
    @objc(purchaseFinalized:catalogItemId:success:)
    public func purchaseFinalized(
        _ identifier: String?,
        catalogItemId: String?,
        success: NSNumber?
    ) -> MPKitExecStatus {
        guard let identifier, let catalogItemId, let success else {
            return status(.fail)
        }
        roktClient.purchaseFinalized(
            identifier: identifier,
            catalogItemID: catalogItemId,
            success: success.boolValue
        )
        return status(.success)
    }

    @objc(events:onEvent:)
    public func events(_ identifier: String, onEvent: ((RoktEvent) -> Void)?) -> MPKitExecStatus {
        roktClient.events(identifier: identifier, onEvent: onEvent)
        return status(.success)
    }

    @objc(globalEvents:)
    public func globalEvents(_ onEvent: @escaping (RoktEvent) -> Void) -> MPKitExecStatus {
        roktClient.globalEvents(onEvent: onEvent)
        return status(.success)
    }

    @objc public func close() -> MPKitExecStatus {
        enqueuePreparation { [weak self] generation in
            self?.completePreparation(generation: generation) {
                self?.roktClient.close()
            }
        }
        return status(.success)
    }

    /// Sets the session (id + token) applied to the next execute call.
    ///
    /// Takes the fields rather than the `MPRoktSession` that carries them because that object
    /// declares all three nonnull. Swift imports them as values that cannot be absent, so the
    /// checks below could not be written against the object, let alone tested.
    ///
    /// An incomplete session is ignored rather than partially applied: seeding an id without its
    /// token would leave offers and events unauthorized while looking like a successful handoff.
    /// `setSessionId` remains the legacy id-only path.
    ///
    /// Queued behind preparation for the same reason as the other execute-affecting calls, so a
    /// caller that sets a session and then selects placements cannot have the placement overtake
    /// the token it handed off.
    @objc(setSessionWithSessionId:sessionToken:expiresAt:)
    public func setSession(sessionID: String?,
                           sessionToken: String?,
                           expiresAt: NSNumber?) -> MPKitExecStatus {
        let sessionID = sessionID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sessionToken = sessionToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !sessionID.isEmpty, !sessionToken.isEmpty, let expiresAt else {
            return status(.success)
        }

        let roktSession = RoktSession(sessionId: sessionID,
                                      sessionToken: sessionToken,
                                      expiresAt: expiresAt)
        if recordRequestedSessionID(sessionID) {
            advanceWorkspaceEpochIfActive()
        }
        enqueuePreparation { [weak self] generation in
            self?.completePreparation(generation: generation) {
                self?.roktClient.setSession(roktSession)
            }
        }
        return status(.success)
    }

    /// Reads the current session (id + token) for handoff to a non-native integration.
    ///
    /// Returns nil unless the session is complete, so a caller cannot hand a WebView an id whose
    /// token is missing and have it fail authorization later instead of here.
    @objc public func getSession() -> MPRoktSession? {
        guard let session = roktClient.getSession(),
              !session.sessionId.isEmpty,
              !session.sessionToken.isEmpty,
              let expiresAt = session.expiresAt
        else { return nil }

        return MPRoktSession(sessionId: session.sessionId,
                             sessionToken: session.sessionToken,
                             expiresAt: expiresAt)
    }

    @objc(setSessionId:)
    public func setSessionID(_ sessionID: String) -> MPKitExecStatus {
        if recordRequestedSessionID(sessionID) {
            advanceWorkspaceEpochIfActive()
        }
        enqueuePreparation { [weak self] generation in
            self?.completePreparation(generation: generation) {
                self?.roktClient.setSessionID(sessionID)
            }
        }
        return status(.success)
    }

    @objc public func getSessionId() -> String? {
        roktClient.getSessionID()
    }

    @objc public func clearSession() -> MPKitExecStatus {
        Self.log("Rokt Kit clearing the Rokt session")
        _ = recordRequestedSessionID(nil)
        advanceWorkspaceEpochIfActive()
        enqueuePreparation { [weak self] generation in
            self?.completePreparation(generation: generation) {
                self?.roktClient.clearSession()
            }
        }
        return status(.success)
    }

    @objc(handleURLCallback:)
    public func handleURLCallback(_ url: URL) -> Bool {
        roktClient.handleURLCallback(url)
    }

    @objc(logMParticleApiDiagnostic:)
    public func logMParticleAPIDiagnostic(_ code: String) {
        roktClient.logMParticleAPICall(code)
    }

    @objc(setWrapperSdk:version:)
    public func setWrapperSDK(_ wrapperSDK: MPWrapperSdk, version: String) -> MPKitExecStatus {
        roktClient.setFrameworkType(Self.roktFrameworkType(wrapperSDK), wrapperSdkVersion: version)
        return status(.success)
    }

    // MARK: - Compatibility and SwiftUI entry points

    /// Compatibility helper retained for callers of the existing Objective-C class method.
    ///
    /// New placement calls use `prepareAttributes(_:filteredUser:completion:)`, which also applies
    /// profile filtering and identity synchronization.
    @objc(prepareAttributes:filteredUser:performMapping:)
    public static func prepareLegacyAttributes(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser?,
        performMapping: Bool
    ) -> [String: String] {
        guard let instance = currentActiveInstance() else {
            var sanitized = attributes
            sanitized.removeValue(forKey: Constants.screenViewId)
            return confirmingSandbox(sanitized)
        }
        return instance.preparedLegacyAttributes(
            attributes,
            filteredUser: filteredUser,
            performMapping: performMapping
        )
    }

    func preparedLegacyAttributes(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser?,
        performMapping: Bool
    ) -> [String: String] {
        var attributesWithoutScreenViewId = attributes
        attributesWithoutScreenViewId.removeValue(forKey: Constants.screenViewId)
        let mapped = performMapping ? mappedAttributes(attributesWithoutScreenViewId) : attributesWithoutScreenViewId
        let resolvedUser = filteredUser ?? currentFilteredUser(fallback: nil)
        let effectivePrivacyAttributes = self.effectivePrivacyAttributes(
            mapped: mapped,
            filteredProfile: resolvedUser?.userAttributes,
            filteredUser: resolvedUser
        ).merging(consentPrivacyAttributes(resolvedUser)) { _, consent in consent }
        var normalized = Self.applyingPrivacyAttributes(
            effectivePrivacyAttributes,
            to: mapped
        )
        // Legacy fallback runs without core 9.6.0+ connection filtering, so omit screen_view_id.
        normalized.removeValue(forKey: Constants.screenViewId)
        if let explicitSandbox = Self.extractedSandboxValue(mapped) ?? Self.extractedSandboxValue(attributes) {
            normalized = normalized.filter {
                $0.key.caseInsensitiveCompare(Constants.sandbox) != .orderedSame
            }
            normalized[Constants.sandbox] = explicitSandbox
        }
        return enrichedAttributes(normalized, filteredUser: resolvedUser)
    }

    @objc public static func getRoktHashedEmailUserIdentityType() -> NSNumber? {
        currentActiveInstance()?.hashedEmailIdentityType()
    }

    @objc(logSelectPlacementEvent:)
    public static func logSelectPlacementEvent(_ attributes: [String: String]) {
        logPlacementEvent(name: "selectPlacements", attributes: attributes)
    }

    @objc(logSelectShoppableAdsEvent:)
    public static func logSelectShoppableAdsEvent(_ attributes: [String: String]) {
        logPlacementEvent(name: "selectShoppableAds", attributes: attributes)
    }

    /// Gives `MPRoktLayout` the same workspace, identity, mapping, and filtering behavior as the
    /// imperative placement APIs.
    public static func prepareAttributesForLayout(
        _ attributes: [String: String],
        screenViewId: String? = nil,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        prepareAttributesForLayout(
            attributes,
            screenViewId: screenViewId,
            retry: nil,
            completion: completion
        )
    }

    /// Rebuilds layout attributes using a screen view ID already resolved for the original page,
    /// reapplying connection filters without starting another lookup or reading the live screen.
    /// For the user of the previous preparation, nothing is saved or identified again.
    public static func prepareAttributesForLayout(
        _ attributes: [String: String],
        resolvedScreenViewId: String?,
        isSameUser: Bool,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        prepareAttributesForLayout(
            attributes,
            screenViewId: resolvedScreenViewId,
            retry: isSameUser ? .sameUser : .otherUser,
            completion: completion
        )
    }

    /// A layout preparation that runs again after the wait for the page ID.
    private enum LayoutRetry {
        case sameUser
        case otherUser
    }

    private static func prepareAttributesForLayout(
        _ attributes: [String: String],
        screenViewId: String?,
        retry: LayoutRetry?,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        guard let instance = currentActiveInstance(),
              let filteredUser = instance.currentFilteredUser(fallback: nil) else {
            completion(confirmingSandbox(attributes), false)
            return
        }
        let resolved: String?
        if let screenViewId {
            resolved = screenViewId
        } else if retry == nil {
            let callerId = attributes[Constants.screenViewId]
            resolved = shouldDeferEarlyPlacementBridge(callerId)
                ? pendingScreenViewId
                : resolveLayoutScreenViewId(callerId: callerId)
        } else {
            resolved = nil
        }
        instance.prepareAttributes(
            attributes,
            filteredUser: filteredUser,
            screenViewId: resolved,
            absorbLayoutIdentify: true,
            layoutRetry: retry,
            completion: completion
        )
    }

    enum EarlyPlacementScreenViewIdResult {
        case resolved(String?)
        case cancelled
    }

    /// Stands in for the page ID while the page is still opening, so connection filters decide on the key as usual.
    private static let pendingScreenViewId = "pending-\(UUID().uuidString)"

    static var shouldDeferEarlyPlacementBridge: (String?) -> Bool = { callerId in
        defaultShouldDeferEarlyPlacement(on: MParticle.sharedInstance(), callerId: callerId)
    }

    static var resolveEarlyPlacementScreenViewIdBridge: (
        String?,
        @escaping (EarlyPlacementScreenViewIdResult) -> Void
    ) -> Void = { callerId, completion in
        defaultResolveEarlyPlacementScreenViewId(
            on: MParticle.sharedInstance(),
            callerId: callerId,
            completion: completion
        )
    }

    public static func needsLayoutScreenViewIdWait(_ prepared: [String: String]) -> Bool {
        prepared[Constants.screenViewId] == pendingScreenViewId
    }

    /// Waits for the page ID of attributes prepared while the page was still opening. Completes
    /// with `nil` on cancellation and otherwise replaces or removes the pending placeholder.
    public static func finishLayoutScreenViewId(
        _ prepared: [String: String],
        completion: @escaping ([String: String]?) -> Void
    ) {
        guard needsLayoutScreenViewIdWait(prepared) else {
            completion(prepared)
            return
        }
        resolveEarlyPlacementScreenViewIdBridge(nil) { result in
            switch result {
            case .cancelled:
                completion(nil)
            case let .resolved(resolvedId):
                var finished = prepared
                finished[Constants.screenViewId] = resolvedId
                completion(finished)
            }
        }
    }

    static func defaultShouldDeferEarlyPlacement(on instance: NSObject, callerId: String?) -> Bool {
        let selector = NSSelectorFromString("mp_shouldDeferEarlyPlacementWithCallerId:")
        guard instance.responds(to: selector),
              let implementation = instance.method(for: selector) else {
            return false
        }
        typealias ShouldDeferIMP = @convention(c) (AnyObject, Selector, NSString?) -> ObjCBool
        let invoke = unsafeBitCast(implementation, to: ShouldDeferIMP.self)
        return invoke(instance, selector, callerId as NSString?).boolValue
    }

    static func defaultResolveEarlyPlacementScreenViewId(
        on core: NSObject,
        callerId: String?,
        completion: @escaping (EarlyPlacementScreenViewIdResult) -> Void
    ) {
        let selector = NSSelectorFromString("mp_resolveEarlyPlacementScreenViewIdWithCallerId:completion:")
        guard core.responds(to: selector),
              let implementation = core.method(for: selector) else {
            completion(.resolved(nil))
            return
        }
        typealias ResolveCompletion = @convention(block) (NSString?, ObjCBool) -> Void
        typealias ResolveIMP = @convention(c) (AnyObject, Selector, NSString?, ResolveCompletion) -> Void
        let block: ResolveCompletion = { resolvedId, cancelled in
            if cancelled.boolValue {
                completion(.cancelled)
            } else {
                completion(.resolved(resolvedId as String?))
            }
        }
        unsafeBitCast(implementation, to: ResolveIMP.self)(core, selector, callerId as NSString?, block)
    }

    private static func resolveLayoutScreenViewId(callerId: String?) -> String? {
        let instance = MParticle.sharedInstance()
        let selector = NSSelectorFromString("mp_resolvePlacementScreenViewIdWithCallerId:")
        guard instance.responds(to: selector) else {
            return nil
        }
        let arg: NSString? = callerId.map { $0 as NSString }
        return instance.perform(selector, with: arg)?.takeUnretainedValue() as? String
    }

    // MARK: - Attribute and identity pipeline

    /// Produces the final dictionary sent to Rokt.
    ///
    /// Processing order is deliberately significant:
    /// 1. fire identify for mismatched email identities without waiting for it;
    /// 2. apply dashboard key mapping;
    /// 3. persist non-empty caller attributes, except per-call payment and order keys;
    /// 4. merge the profile and apply connection/data-plan filters;
    /// 5. warn for caller keys removed by those filters;
    /// 6. send per-call keys only with this call's values, never stored ones; and
    /// 7. append identities, MPID, and sandbox after filtering, with caller email values winning.
    func prepareAttributes(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser,
        screenViewId: String? = nil,
        absorbLayoutIdentify: Bool = false,
        allowEmptyOverrides: Bool = false,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        prepareAttributes(
            attributes,
            filteredUser: filteredUser,
            screenViewId: screenViewId,
            absorbLayoutIdentify: absorbLayoutIdentify,
            allowEmptyOverrides: allowEmptyOverrides,
            layoutRetry: nil,
            completion: completion
        )
    }

    private func prepareAttributes(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser,
        screenViewId: String?,
        absorbLayoutIdentify: Bool,
        allowEmptyOverrides: Bool = false,
        layoutRetry: LayoutRetry?,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        enqueuePreparation { [weak self] generation in
            guard let self else { return }
            self.performAttributePreparation(
                attributes,
                filteredUser: filteredUser,
                screenViewId: screenViewId,
                absorbLayoutIdentify: absorbLayoutIdentify,
                allowEmptyOverrides: allowEmptyOverrides,
                layoutRetry: layoutRetry
            ) { prepared, identified in
                self.completePreparation(generation: generation) {
                    completion(prepared, identified)
                }
            }
        }
    }

    /// Runs one placement preparation. `prepareAttributes` serializes calls to this method so a
    /// pending-write barrier cannot let a later placement overtake or modify the earlier request.
    private func performAttributePreparation(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser,
        screenViewId: String?,
        absorbLayoutIdentify: Bool,
        allowEmptyOverrides: Bool,
        layoutRetry: LayoutRetry?,
        completion: @escaping ([String: String], Bool) -> Void
    ) {
        // Never map screen_view_id onto another profile attribute; handle exact key separately.
        // Exclude blank protected inputs before mapping so a mapped destination cannot clear a stored value.
        let attributesForMapping = attributes.filter { key, value in
            key != Constants.screenViewId &&
                !(allowEmptyOverrides && value.isEmpty && Self.isProtectedFromEmptyOverride(key))
        }
        let mapped = self.mappedAttributes(
            attributesForMapping,
            skipBlankProtectedKeys: allowEmptyOverrides
        )
        // Capture request-scoped screen_view_id once before async identify or filter work.
        // Match only the exact key so ordinary attributes with similar names are unaffected.
        // A retry keeps the result of the page lookup, also when the lookup found no ID.
        let callerScreenViewId = layoutRetry == nil
            ? Self.validatedScreenViewId(attributes[Constants.screenViewId]) ??
                Self.validatedScreenViewId(mapped[Constants.screenViewId])
            : nil
        let requestScreenViewId = callerScreenViewId ?? Self.validatedScreenViewId(screenViewId)
        let callerPrivacyAttributes = Self.extractedPrivacyAttributes(mapped)
        let preparationSequence = self.nextPreparationSequence()
        // Every sync writes `$NoTargeting`, set or removed, so a call claims noTargeting for each user it
        // syncs even when it did not pass the key. An older identify then leaves the newer result alone.
        let claimedPrivacyKeys = Set(callerPrivacyAttributes.keys).union([Constants.noTargeting])
        _ = claimPrivacyKeys(
            claimedPrivacyKeys,
            userID: identityClient.currentUser?.userId,
            sequence: preparationSequence
        )

        let onIdentifyCompleted: (MParticleUser?) -> Void = { [weak self] identifiedUser in
            guard let self else { return }
            // Core writes user attributes to the current user, so a callback for a user who is no
            // longer current would write to someone else. The newer identity change owns that user.
            if let identifiedUser, identifiedUser.userId != self.identityClient.currentUser?.userId {
                return
            }
            // Core applies those writes later on its queue, behind an identify a newer call already
            // queued, so this user may not be current by then. That call syncs its own user.
            guard !self.isIdentifySuperseded(preparationSequence) else { return }
            // Keys a newer preparation has passed for this user are left to that preparation.
            let targetUserID = (identifiedUser ?? self.identityClient.currentUser)?.userId
            guard let claimedKeys = self.claimPrivacyKeys(
                claimedPrivacyKeys,
                userID: targetUserID,
                sequence: preparationSequence
            ) else {
                return
            }
            let claimedPrivacyAttributes = callerPrivacyAttributes.filter { claimedKeys.contains($0.key) }
            self.clearOverriddenStoredPrivacyAttributes(
                callerPrivacyAttributes: claimedPrivacyAttributes,
                filteredUser: nil,
                targetUser: identifiedUser
            )
            guard !self.isPrivacyKeySuperseded(
                Constants.noTargeting,
                userID: targetUserID,
                sequence: preparationSequence
            ) else {
                return
            }
            let targetAttributes = identifiedUser?.userAttributes ?? self.identityClient.currentUser?.userAttributes ?? [:]
            var identifyPrivacyAttributes = Self.extractedPrivacyAttributes(
                Self.valuesAsStrings(targetAttributes)
            )
            for (key, value) in claimedPrivacyAttributes where identifyPrivacyAttributes[key]?.lowercased() != "true" {
                identifyPrivacyAttributes[key] = value
            }
            let consentUser = self.currentFilteredUser(fallback: nil)
            self.syncNoTargetingAttribute(
                effectivePrivacyAttributes: identifyPrivacyAttributes,
                filteredUser: nil,
                targetUser: identifiedUser,
                consentOptedOut: consentUser?.userId == targetUserID &&
                    self.consentPrivacyAttributes(consentUser)[Constants.noTargeting] != nil
            )
        }
        let willIdentify: () -> Void = { [weak self] in self?.recordIdentifyFired(preparationSequence) }

        // The first preparation already saved these attributes and identified this user.
        let isSameUserRetry = layoutRetry == .sameUser
        confirmUser(
            attributes: isSameUserRetry ? [:] : attributes,
            user: identityClient.currentUser,
            absorbLayoutIdentify: absorbLayoutIdentify,
            onIdentifyCompleted: onIdentifyCompleted,
            willIdentify: willIdentify
        ) { _, identified in
            let currentFilteredUser = self.currentFilteredUser(fallback: filteredUser)
            // Identify is not awaited, so the user's identities may still hold the old values.
            let callerIdentities = mapped.filter {
                ($0.key == "email" || $0.key == Constants.emailSHA256) && !$0.value.isEmpty
            }
            let isPerCallKey = self.perCallKeyMatcher()
            let persistableMapped = mapped.filter {
                !Self.isReservedKey($0.key) &&
                    !isPerCallKey($0.key) &&
                    $0.key != Constants.screenViewId &&
                    !$0.value.isEmpty
            }
            let emptyCallerMapped: [String: String] = allowEmptyOverrides
                ? mapped.filter {
                    !Self.isProtectedFromEmptyOverride($0.key) &&
                        !isPerCallKey($0.key) &&
                        $0.key != Constants.screenViewId &&
                        $0.value.isEmpty
                }
                : [:]
            // Filtered and sent to Rokt like the persisted attributes, but kept off the profile.
            var perCallMapped = mapped.filter {
                isPerCallKey($0.key) && $0.key != Constants.screenViewId && !$0.value.isEmpty
            }
            if let requestScreenViewId {
                perCallMapped[Constants.screenViewId] = requestScreenViewId
            }

            // Per-call values Rokt may receive, by name, always taken from this call and never from
            // the profile. The filtered profile only decides whether each name is allowed.
            var sendablePerCall = perCallMapped
            // Core 9.6.0+ merges the call's names exactly, so its filter decision is per exact name.
            // Earlier cores update an existing attribute under its stored casing, so there a name is
            // looked up in any case.
            var matchesStoredCasing = false

            let persist: ([String: String]) -> Void = { attributes in
                guard !isSameUserRetry, let kitAPI = self.kitAPI, let currentFilteredUser else { return }
                for (key, value) in attributes {
                    kitAPI.setUserAttribute(key, value: value, for: currentFilteredUser)
                }
            }
            persist(persistableMapped)
            // Cores below 9.6.0 filter only what is stored, and save the caller's raw attributes
            // themselves. The kit writes the mapped per-call names too, as earlier releases did, so
            // the connection filters decide on them; the profile read supplies no per-call value.
            // `paypalpayerid` and `screen_view_id` are never written to the profile by the kit, and
            // on cores below 9.6.0 (filter unavailable) `screen_view_id` is omitted from the request.
            let prepareStoredProfileRead = {
                matchesStoredCasing = true
                sendablePerCall.removeValue(forKey: Constants.screenViewId)
                persist(perCallMapped.filter {
                    Self.normalizedAttributeKey($0.key) != "paypalpayerid" && $0.key != Constants.screenViewId
                })
                // A raw name differing from a sent name only in case is the same stored attribute.
                let sentNames = Set(perCallMapped.keys.map { $0.lowercased() })
                for (key, value) in attributes where isPerCallKey(key) && key != Constants.screenViewId
                    && !value.isEmpty && !sentNames.contains(key.lowercased()) {
                    sendablePerCall[key] = value
                }
            }

            let finishPreparation: ([String: Any], FilteredMParticleUser?) -> Void = { filteredProfile, refreshedUser in
                // The user can change between the start of this call and here. Record its keys under
                // the user it writes to as well, so an older identify for that user leaves them alone.
                _ = self.claimPrivacyKeys(
                    claimedPrivacyKeys,
                    userID: self.identityClient.currentUser?.userId ?? refreshedUser?.userId,
                    sequence: preparationSequence
                )
                self.clearOverriddenStoredPrivacyAttributes(
                    callerPrivacyAttributes: callerPrivacyAttributes,
                    filteredUser: refreshedUser
                )
                let effectivePrivacyAttributes = self.effectivePrivacyAttributes(
                    mapped: mapped,
                    filteredProfile: filteredProfile,
                    filteredUser: refreshedUser
                )
                let consentPrivacyAttributes = self.consentPrivacyAttributes(refreshedUser)
                self.syncNoTargetingAttribute(
                    effectivePrivacyAttributes: effectivePrivacyAttributes,
                    filteredUser: refreshedUser,
                    consentOptedOut: consentPrivacyAttributes[Constants.noTargeting] != nil
                )
                let requestPrivacyAttributes = effectivePrivacyAttributes.merging(consentPrivacyAttributes) { _, consent in
                    consent
                }

                let checkedPerCall = matchesStoredCasing
                    ? perCallMapped.filter { $0.key != Constants.screenViewId }
                    : perCallMapped
                let keptNames = Set(filteredProfile.keys.map { matchesStoredCasing ? $0.lowercased() : $0 })
                let blockedEmptyKeys: [String]
                if emptyCallerMapped.isEmpty {
                    blockedEmptyKeys = []
                } else if matchesStoredCasing {
                    let keptEmptyNames = Set(filteredProfile.keys.map(Self.caseFoldedKey))
                    let storedProfileKeys: Set<String>
                    if let refreshedUser,
                       let currentUser = self.identityClient.currentUser,
                       currentUser.userId == refreshedUser.userId {
                        storedProfileKeys = Set(currentUser.userAttributes.keys.map(Self.caseFoldedKey))
                    } else {
                        storedProfileKeys = []
                    }
                    blockedEmptyKeys = emptyCallerMapped.keys
                        .filter {
                            let folded = Self.caseFoldedKey($0)
                            return storedProfileKeys.contains(folded) && !keptEmptyNames.contains(folded)
                        }
                } else {
                    blockedEmptyKeys = self.blockedAttributeKeys(
                        mapped: emptyCallerMapped,
                        filteredProfile: filteredProfile,
                        ignoringCase: false
                    )
                }
                let sentMapped = persistableMapped.merging(checkedPerCall) { _, perCall in perCall }
                let blockedKeys = Set(
                    self.blockedAttributeKeys(
                        mapped: sentMapped,
                        filteredProfile: filteredProfile,
                        ignoringCase: matchesStoredCasing
                    )
                ).union(blockedEmptyKeys).sorted()
                for key in blockedKeys {
                    self.warning("attribute \"\(key)\" not forwarded to Rokt — blocked by data filter")
                }

                // Stored per-call values belong to earlier calls, so every per-call key and any
                // stored screen_view_id is dropped and only this call's allowed values are put back.
                var stringProfile = Self.valuesAsStrings(filteredProfile).filter {
                    !isPerCallKey($0.key) && $0.key != Constants.screenViewId
                }
                if !emptyCallerMapped.isEmpty {
                    if matchesStoredCasing {
                        let emptyFoldedKeys = Set(emptyCallerMapped.keys.map(Self.caseFoldedKey))
                        var nonEmptyValuesByFoldedKey: [String: Set<String>] = [:]
                        for (key, value) in persistableMapped {
                            nonEmptyValuesByFoldedKey[Self.caseFoldedKey(key), default: []].insert(value)
                        }
                        for (key, value) in stringProfile {
                            let folded = Self.caseFoldedKey(key)
                            guard emptyFoldedKeys.contains(folded) else { continue }
                            if nonEmptyValuesByFoldedKey[folded]?.contains(value) == true {
                                continue
                            }
                            stringProfile[key] = ""
                        }
                    } else {
                        let allowedEmptyOverrides = emptyCallerMapped.filter { keptNames.contains($0.key) }
                        if !allowedEmptyOverrides.isEmpty {
                            let emptyFoldedKeys = Set(allowedEmptyOverrides.keys.map(Self.caseFoldedKey))
                            stringProfile = stringProfile.filter { entry in
                                let folded = Self.caseFoldedKey(entry.key)
                                return !emptyFoldedKeys.contains(folded) ||
                                    allowedEmptyOverrides[entry.key] != nil ||
                                    persistableMapped[entry.key] == entry.value
                            }
                            for (key, value) in allowedEmptyOverrides {
                                stringProfile[key] = value
                            }
                        }
                    }
                }
                for (key, value) in sendablePerCall
                    where keptNames.contains(matchesStoredCasing ? key.lowercased() : key) {
                    stringProfile[key] = value
                }
                if let explicitSandbox = Self.extractedSandboxValue(mapped) ?? Self.extractedSandboxValue(attributes) {
                    stringProfile = stringProfile.filter {
                        $0.key.caseInsensitiveCompare(Constants.sandbox) != .orderedSame
                    }
                    stringProfile[Constants.sandbox] = explicitSandbox
                }
                stringProfile = Self.applyingPrivacyAttributes(
                    requestPrivacyAttributes,
                    to: stringProfile
                )
                if requestPrivacyAttributes[Constants.noTargeting]?.lowercased() == "true" {
                    stringProfile[Constants.noTargetingUserAttribute] = "true"
                } else {
                    stringProfile = stringProfile.filter {
                        $0.key.caseInsensitiveCompare(Constants.noTargetingUserAttribute) != .orderedSame
                    }
                }
                completion(
                    self.enrichedAttributes(
                        stringProfile,
                        filteredUser: refreshedUser,
                        callerIdentities: callerIdentities
                    ),
                    identified
                )
            }
            if let currentFilteredUser, let filterUserAttributes = self.filterUserAttributes {
                let optOutCallerKeys = Set(
                    callerPrivacyAttributes.compactMap { key, value in
                        value.lowercased() == "true" ? key : nil
                    }
                )
                let pending = self.attributesByMergingPendingWrites(
                    isSameUserRetry ? [:] : persistableMapped,
                    clearedPrivacyKeys: optOutCallerKeys,
                    userID: currentFilteredUser.userId
                )
                let toFilter = pending.attributes
                    .merging(persistableMapped) { _, caller in caller }
                    .merging(emptyCallerMapped) { _, empty in empty }
                    .merging(perCallMapped) { _, perCall in perCall }
                if let filteredProfile = filterUserAttributes(toFilter, currentFilteredUser) {
                    finishPreparation(filteredProfile, currentFilteredUser)
                    self.afterPendingAttributeWrites? {
                        self.clearPendingAttributes(
                            generation: pending.generation,
                            userID: currentFilteredUser.userId
                        )
                    }
                } else {
                    self.clearPendingAttributes(
                        generation: pending.generation,
                        userID: currentFilteredUser.userId
                    )
                    prepareStoredProfileRead()
                    self.finishAfterPendingWrites(
                        currentFilteredUser: currentFilteredUser,
                        finishPreparation: finishPreparation
                    )
                }
            } else {
                prepareStoredProfileRead()
                self.finishAfterPendingWrites(
                    currentFilteredUser: currentFilteredUser,
                    finishPreparation: finishPreparation
                )
            }
        }
    }

    private func nextPreparationSequence() -> UInt {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        preparationSequence &+= 1
        return preparationSequence
    }

    /// Records `sequence` for each of `keys` on `userID` and returns the keys no newer preparation
    /// has passed for that user, or nil when the kit stopped after `sequence` began.
    private func claimPrivacyKeys(_ keys: Set<String>, userID: NSNumber?, sequence: UInt) -> Set<String>? {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        guard sequence > stoppedAtSequence else { return nil }
        guard let userID else { return keys }
        var newestByKey = privacySequenceByUserID[userID] ?? [:]
        let claimedKeys = keys.filter { (newestByKey[$0] ?? 0) <= sequence }
        for key in claimedKeys {
            newestByKey[key] = sequence
        }
        privacySequenceByUserID[userID] = newestByKey
        return claimedKeys
    }

    private func recordIdentifyFired(_ sequence: UInt) {
        preparationQueueLock.lock()
        lastIdentifySequence = max(lastIdentifySequence, sequence)
        preparationQueueLock.unlock()
    }

    private func isIdentifySuperseded(_ sequence: UInt) -> Bool {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        return lastIdentifySequence > sequence
    }

    private func isPrivacyKeySuperseded(_ key: String, userID: NSNumber?, sequence: UInt) -> Bool {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        guard let userID, let newest = privacySequenceByUserID[userID]?[key] else { return false }
        return newest > sequence
    }

    private func enqueuePreparation(_ preparation: @escaping (UInt) -> Void) {
        preparationQueueLock.lock()
        let generation = preparationGeneration
        preparationQueue.append((generation, preparation))
        let next: (UInt, (UInt) -> Void)?
        if preparationInProgress {
            next = nil
        } else {
            preparationInProgress = true
            next = preparationQueue.removeFirst()
        }
        preparationQueueLock.unlock()
        if let next {
            next.1(next.0)
        }
    }

    /// Completes an operation only if it still belongs to the active workspace, then advances the
    /// FIFO. Holding the recursive lock through `action` prevents `stop()` from closing Rokt and
    /// clearing its session between the generation check and the SDK call.
    private func completePreparation(generation: UInt, action: () -> Void) {
        preparationQueueLock.lock()
        guard generation == preparationGeneration, preparationInProgress else {
            preparationQueueLock.unlock()
            return
        }

        action()

        guard generation == preparationGeneration, preparationInProgress else {
            preparationQueueLock.unlock()
            return
        }

        let next: (UInt, (UInt) -> Void)?
        if preparationQueue.isEmpty {
            preparationInProgress = false
            next = nil
        } else {
            next = preparationQueue.removeFirst()
        }
        preparationQueueLock.unlock()
        if let next {
            next.1(next.0)
        }
    }

    /// Legacy-core fallback used when synchronous candidate filtering is unavailable.
    ///
    /// The shell schedules this callback behind queued user-attribute writes, then returns to the
    /// main queue before Rokt is invoked. Cores below 9.6.0 already write placement attributes in
    /// `MPRokt.m` and filter them through `FilteredMParticleUser.userAttributes`, so this fallback
    /// passes the filtered profile without restoring unchecked per-call values.
    private func finishAfterPendingWrites(
        currentFilteredUser: FilteredMParticleUser?,
        finishPreparation: @escaping ([String: Any], FilteredMParticleUser?) -> Void
    ) {
        if let afterPendingAttributeWrites, kitAPI != nil {
            afterPendingAttributeWrites {
                let refreshedUser = self.currentFilteredUser(fallback: currentFilteredUser)
                finishPreparation(refreshedUser?.userAttributes ?? [:], refreshedUser)
            }
        } else {
            finishPreparation(currentFilteredUser?.userAttributes ?? [:], currentFilteredUser)
        }
    }

    private func currentFilteredUser(fallback: FilteredMParticleUser?) -> FilteredMParticleUser? {
        guard let owner, let kitAPI else { return fallback }
        return kitAPI.getCurrentUser(withKit: owner)
    }

    /// Fires identify when a supplied email or configured hashed-email identity differs from the
    /// current user, then completes at once without waiting for the response. `identified` reports
    /// that an update is pending.
    func confirmUser(
        attributes: [String: String],
        user: MParticleUser?,
        absorbLayoutIdentify: Bool = false,
        onIdentifyCompleted: ((MParticleUser?) -> Void)? = nil,
        willIdentify: (() -> Void)? = nil,
        completion: @escaping (MParticleUser?, Bool) -> Void
    ) {
        let email = attributes["email"].flatMap { $0.isEmpty ? nil : $0 }
        let hashedEmail = attributes[Constants.emailSHA256].flatMap { $0.isEmpty ? nil : $0 }
        let hashedIdentity = hashedEmailIdentityType()
        let emailKey = NSNumber(value: MPIdentity.email.rawValue)
        let emailMismatch = email.map { user?.identities[emailKey] != $0 } ?? false
        let hashMismatch = hashedEmail.map { value in
            guard let hashedIdentity else { return false }
            return user?.identities[hashedIdentity] != value
        } ?? false

        guard emailMismatch || hashMismatch else {
            completion(user, false)
            return
        }

        if emailMismatch {
            warning(
                "The existing email on the user does not match the email passed in to " +
                    "`selectPlacements:`. Please sync the email identity to mParticle as soon " +
                    "as you receive it. Identifying the user in the background."
            )
        } else if hashMismatch {
            warning(
                "The existing hashed email on the user does not match the hashed email passed " +
                    "in to `selectPlacements:`. Please sync the hashed email identity to " +
                    "mParticle as soon as you receive it. Identifying the user in the background."
            )
        }

        let request = user.map(MPIdentityApiRequest.init(user:)) ?? MPIdentityApiRequest()
        var requestIdentities: [NSNumber: String] = [:]
        if let email {
            request.setIdentity(email, identityType: MPIdentity.email)
            if !email.isEmpty {
                requestIdentities[emailKey] = email
            }
        }
        if let hashedEmail,
           let hashedIdentity,
           let identity = MPIdentity(rawValue: hashedIdentity.uintValue) {
            request.setIdentity(hashedEmail, identityType: identity)
            if !hashedEmail.isEmpty {
                requestIdentities[hashedIdentity] = hashedEmail
            }
        }
        let absorbedIdentifyToken = absorbLayoutIdentify
            ? beginLayoutIdentifyTransition(
                from: user,
                email: email,
                hashedEmail: hashedIdentity != nil ? hashedEmail : nil,
                expectedIdentities: requestIdentities
            )
            : nil
        willIdentify?()
        identityClient.identify(request) { [weak self] result, error in
            if let error {
                if let absorbedIdentifyToken {
                    self?.finishLayoutIdentifyTransition(
                        token: absorbedIdentifyToken,
                        previousUser: nil,
                        identifiedUserID: nil,
                        succeeded: false
                    )
                }
                Self.log("Failed to sync email from selectPlacements to user: \(error)")
                return
            }
            let identifiedUser = result?.user ?? self?.identityClient.currentUser
            if let absorbedIdentifyToken {
                self?.finishLayoutIdentifyTransition(
                    token: absorbedIdentifyToken,
                    previousUser: result?.previousUser,
                    identifiedUserID: identifiedUser?.userId.int64Value,
                    succeeded: true
                )
            }
            onIdentifyCompleted?(identifiedUser)
        }
        completion(user, true)
    }

    /// Applies the URL-encoded dashboard `placementAttributesMapping` configuration.
    ///
    /// Invalid or incomplete mapping configuration is treated as no mapping.
    func mappedAttributes(
        _ attributes: [String: String],
        skipBlankProtectedKeys: Bool = false
    ) -> [String: String] {
        guard let mappings = placementMappings(warnIfInvalid: true) else {
            return attributes
        }

        var result = attributes
        for mapping in mappings {
            guard let value = result.removeValue(forKey: mapping.source) else {
                continue
            }
            if skipBlankProtectedKeys && value.isEmpty && Self.isProtectedFromEmptyOverride(mapping.destination) {
                continue
            }
            result[mapping.destination] = value
        }
        return result
    }

    /// The `(map, value)` pairs of the dashboard mapping, or nil when none is configured or it is
    /// invalid. Entries whose members are not strings are skipped.
    private func placementMappings(warnIfInvalid: Bool) -> [(source: String, destination: String)]? {
        guard let encoded = configuration?[Constants.mapping] as? String else {
            return nil
        }
        guard let data = encoded.removingPercentEncoding?.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data),
              let entries = json as? [[String: Any]] else {
            if warnIfInvalid {
                warning("Rokt placement attribute mapping is invalid and was ignored.")
            }
            return nil
        }
        return entries.compactMap { entry in
            guard let source = entry[Constants.mappingSource] as? String,
                  let destination = entry[Constants.mappingDestination] as? String else {
                return nil
            }
            return (source, destination)
        }
    }

    /// Matches per-call keys by their own name and by every name the dashboard mapping links to one:
    /// a per-call key renamed to another name (through any chain of renames), and a caller name
    /// renamed to a per-call key. Privacy keys and `sandbox` are never per-call.
    func perCallKeyMatcher() -> (String) -> Bool {
        let mappings = placementMappings(warnIfInvalid: false) ?? []
        // Exact alias names, and their normalized forms. A name whose normalized form has no ASCII
        // letter or digit (`支付`, `支付.方式`) would collide with unrelated names, so it matches by
        // its exact form only.
        var aliases: Set<String> = []
        var normalizedAliases: Set<String> = []
        let distinctiveForm = { (name: String) -> String? in
            let normalized = Self.normalizedAttributeKey(name)
            return normalized.unicodeScalars.contains { $0 != "." } ? normalized : nil
        }
        let isLinked = { (name: String) -> Bool in
            if Self.isPerCallAttribute(name) || aliases.contains(name) {
                return true
            }
            return distinctiveForm(name).map { normalizedAliases.contains($0) } ?? false
        }
        var changed = true
        while changed {
            changed = false
            for mapping in mappings where isLinked(mapping.source) != isLinked(mapping.destination) {
                let alias = isLinked(mapping.source) ? mapping.destination : mapping.source
                aliases.insert(alias)
                if let normalized = distinctiveForm(alias) {
                    normalizedAliases.insert(normalized)
                }
                changed = true
            }
        }
        return { key in
            !Self.isReservedKey(key) && isLinked(key)
        }
    }

    /// Adds filtered user identities and MPID, applies hashed-email precedence, and guarantees a
    /// sandbox value. These values are appended after user-attribute filtering by design.
    func enrichedAttributes(
        _ attributes: [String: String],
        filteredUser: FilteredMParticleUser?,
        callerIdentities: [String: String] = [:]
    ) -> [String: String] {
        var result = attributes
        if let filteredUser {
            for (key, value) in filteredUser.userIdentities {
                if let identityKey = identityString(key.uintValue) {
                    result[identityKey] = value
                }
            }
            result[Constants.mpid] = filteredUser.userId.stringValue
        }
        // Only replaces keys already present, so filtering decisions are unchanged.
        for (key, value) in callerIdentities where result[key] != nil {
            result[key] = value
        }

        if result[Constants.emailSHA256] != nil {
            result.removeValue(forKey: "email")
        }
        return Self.confirmingSandbox(result)
    }

    func identityString(_ identity: UInt) -> String? {
        if hashedEmailIdentityType()?.uintValue == identity {
            return Constants.emailSHA256
        }
        let values: [UInt: String] = [
            MPIdentity.alias.rawValue: "alias",
            MPIdentity.customerId.rawValue: "customerid",
            MPIdentity.email.rawValue: "email",
            MPIdentity.facebook.rawValue: "facebook",
            MPIdentity.facebookCustomAudienceId.rawValue: "facebookcustomaudienceid",
            MPIdentity.google.rawValue: "google",
            MPIdentity.microsoft.rawValue: "microsoft",
            MPIdentity.other.rawValue: "other",
            MPIdentity.twitter.rawValue: "twitter",
            MPIdentity.yahoo.rawValue: "yahoo",
            MPIdentity.other2.rawValue: "other2",
            MPIdentity.other3.rawValue: "other3",
            MPIdentity.other4.rawValue: "other4",
            MPIdentity.other5.rawValue: "other5",
            MPIdentity.other6.rawValue: "other6",
            MPIdentity.other7.rawValue: "other7",
            MPIdentity.other8.rawValue: "other8",
            MPIdentity.other9.rawValue: "other9",
            MPIdentity.other10.rawValue: "other10",
            MPIdentity.mobileNumber.rawValue: "mobile_number",
            MPIdentity.phoneNumber2.rawValue: "phone_number_2",
            MPIdentity.phoneNumber3.rawValue: "phone_number_3",
            MPIdentity.iosAdvertiserId.rawValue: "ios_idfa",
            MPIdentity.iosVendorId.rawValue: "ios_idfv",
            MPIdentity.pushToken.rawValue: "push_token",
            MPIdentity.deviceApplicationStamp.rawValue: "device_application_stamp"
        ]
        return values[identity]
    }

    func hashedEmailIdentityType() -> NSNumber? {
        guard let value = configuration?[Constants.hashedEmailIdentity] as? String else { return nil }
        let identities: [String: MPIdentity] = [
            "alias": .alias, "customerid": .customerId, "email": .email,
            "facebook": .facebook, "facebookcustomaudienceid": .facebookCustomAudienceId,
            "google": .google, "microsoft": .microsoft, "other": .other,
            "twitter": .twitter, "yahoo": .yahoo, "other2": .other2, "other3": .other3,
            "other4": .other4, "other5": .other5, "other6": .other6, "other7": .other7,
            "other8": .other8, "other9": .other9, "other10": .other10,
            "mobile_number": .mobileNumber, "phone_number_2": .phoneNumber2,
            "phone_number_3": .phoneNumber3, "ios_idfa": .iosAdvertiserId,
            "ios_idfv": .iosVendorId, "push_token": .pushToken,
            "device_application_stamp": .deviceApplicationStamp
        ]
        guard let identity = identities[value.lowercased()] else { return nil }
        return NSNumber(value: identity.rawValue)
    }

    func confirmedEmbeddedViews(
        _ embeddedViews: [String: RoktEmbeddedView]?
    ) -> [String: RoktEmbeddedView] {
        embeddedViews ?? [:]
    }

    private func warning(_ message: String) {
        if let warningHandler {
            warningHandler(message)
        } else {
            Self.log(message)
        }
    }

    private func status(_ code: MPKitReturnCode) -> MPKitExecStatus {
        MPKitExecStatus(sdkCode: NSNumber(value: Constants.kitCode), returnCode: code)
    }

    static func extractedSandboxValue(_ attributes: [String: String]) -> String? {
        if let exact = attributes[Constants.sandbox], !exact.isEmpty {
            return exact
        }
        for key in attributes.keys.sorted()
        where key.caseInsensitiveCompare(Constants.sandbox) == .orderedSame {
            if let value = attributes[key], !value.isEmpty {
                return value
            }
        }
        return nil
    }

    static func confirmingSandbox(_ attributes: [String: String]) -> [String: String] {
        var result = attributes.filter {
            $0.key.caseInsensitiveCompare(Constants.sandbox) != .orderedSame
        }
        if let explicit = extractedSandboxValue(attributes) {
            result[Constants.sandbox] = explicit
        } else {
            result[Constants.sandbox] =
                MParticle.sharedInstance().environment == .development ? "true" : "false"
        }
        return result
    }

    static func valuesAsStrings(_ values: [String: Any]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in values {
            switch value {
            case let string as String:
                result[key] = string
            case let number as NSNumber:
                result[key] = CFGetTypeID(number) == CFBooleanGetTypeID()
                    ? (number.boolValue ? "true" : "false")
                    : number.stringValue
            case let date as Date:
                result[key] = MPKitAPI.string(fromDateRFC3339: date)
            case let data as Data where !data.isEmpty:
                result[key] = String(data: data, encoding: .utf8)
            case is NSNull:
                result[key] = "null"
            case let collection as NSArray:
                result[key] = collection.description
            case let dictionary as NSDictionary:
                result[key] = dictionary.description
            default:
                continue
            }
        }
        return result
    }

    private static func caseFoldedKey(_ key: String) -> String {
        key.folding(options: .caseInsensitive, locale: nil)
    }

    static func canonicalPrivacyKey(_ key: String) -> String? {
        switch key.lowercased() {
        case "nofunctional":
            return Constants.noFunctional
        case "notargeting":
            return Constants.noTargeting
        case "donotshareorsell":
            return Constants.doNotShareOrSell
        case "gpcenabled":
            return Constants.gpcEnabled
        default:
            return nil
        }
    }

    static func isReservedKey(_ key: String) -> Bool {
        key.caseInsensitiveCompare(Constants.sandbox) == .orderedSame || canonicalPrivacyKey(key) != nil
    }

    private static func isProtectedFromEmptyOverride(_ key: String) -> Bool {
        key.caseInsensitiveCompare(Constants.sandbox) == .orderedSame ||
            key.caseInsensitiveCompare(Constants.noFunctional) == .orderedSame ||
            key.caseInsensitiveCompare(Constants.noTargeting) == .orderedSame ||
            key.caseInsensitiveCompare(Constants.doNotShareOrSell) == .orderedSame ||
            key.caseInsensitiveCompare(Constants.gpcEnabled) == .orderedSame ||
            key.caseInsensitiveCompare("email") == .orderedSame ||
            key.caseInsensitiveCompare(Constants.emailSHA256) == .orderedSame
    }

    static func extractedPrivacyAttributes(_ attributes: [String: String]) -> [String: String] {
        var result: [String: String] = [:]
        for key in attributes.keys.sorted() {
            guard let canonicalKey = canonicalPrivacyKey(key),
                  let value = attributes[key],
                  !value.isEmpty else {
                continue
            }
            if let existing = result[canonicalKey] {
                if existing.lowercased() == "true" {
                    continue
                }
                if value.lowercased() == "true" || key == canonicalKey {
                    result[canonicalKey] = value
                }
            } else {
                result[canonicalKey] = value
            }
        }
        return result
    }

    static func applyingPrivacyAttributes(
        _ privacyAttributes: [String: String],
        to attributes: [String: String]
    ) -> [String: String] {
        var result = attributes.filter { canonicalPrivacyKey($0.key) == nil }
        for (key, value) in privacyAttributes {
            result[key] = value
        }
        return result
    }

    private func clearOverriddenStoredPrivacyAttributes(
        callerPrivacyAttributes: [String: String],
        filteredUser: FilteredMParticleUser?,
        targetUser: MParticleUser? = nil
    ) {
        let optOutCallerKeys = Set(
            callerPrivacyAttributes.compactMap { key, value in
                value.lowercased() == "true" ? key : nil
            }
        )
        guard !optOutCallerKeys.isEmpty else { return }
        let resolvedUser = targetUser ?? identityClient.currentUser
        if let resolvedUser {
            let storedStrings = Self.valuesAsStrings(resolvedUser.userAttributes)
            for (existingKey, existingValue) in storedStrings {
                guard let canonicalKey = Self.canonicalPrivacyKey(existingKey),
                      optOutCallerKeys.contains(canonicalKey),
                      existingValue.lowercased() != "true" else {
                    continue
                }
                resolvedUser.removeAttribute(existingKey)
            }
        } else if let kitAPI = self.kitAPI, let filteredUser {
            let storedStrings = Self.valuesAsStrings(filteredUser.userAttributes)
            for (existingKey, existingValue) in storedStrings {
                guard let canonicalKey = Self.canonicalPrivacyKey(existingKey),
                      optOutCallerKeys.contains(canonicalKey),
                      existingValue.lowercased() != "true" else {
                    continue
                }
                kitAPI.removeUserAttribute(existingKey, for: filteredUser)
            }
        }
    }

    private func profilePrivacyAttributes(
        filteredProfile: [String: Any]? = nil,
        filteredUser: FilteredMParticleUser?
    ) -> [String: String] {
        let clearedKeys = currentPendingClearedPrivacyKeys(userID: filteredUser?.userId)
        var result: [String: String] = [:]
        let sources: [[String: Any]] = [
            filteredProfile ?? [:],
            filteredUser?.userAttributes ?? [:],
            identityClient.currentUser?.userAttributes ?? [:]
        ]
        for source in sources {
            let extracted = Self.extractedPrivacyAttributes(Self.valuesAsStrings(source))
            for (key, value) in extracted {
                if clearedKeys.contains(key) && value.lowercased() != "true" {
                    continue
                }
                if result[key]?.lowercased() != "true" {
                    result[key] = value
                }
            }
        }
        return result
    }

    private func effectivePrivacyAttributes(
        mapped: [String: String],
        filteredProfile: [String: Any]? = nil,
        filteredUser: FilteredMParticleUser?
    ) -> [String: String] {
        var effectivePrivacyAttributes = profilePrivacyAttributes(
            filteredProfile: filteredProfile,
            filteredUser: filteredUser
        )
        let callerPrivacyAttributes = Self.extractedPrivacyAttributes(mapped)
        for (key, value) in callerPrivacyAttributes where effectivePrivacyAttributes[key]?.lowercased() != "true" {
            effectivePrivacyAttributes[key] = value
        }
        return effectivePrivacyAttributes
    }

    /// Reads the consent mapping setting, a JSON array of `{"map": <GDPR purpose>, "value": <flag>}`
    /// whose quotes may arrive HTML-escaped. Flag names match in any letter case.
    private func parsedConsentMappings(_ setting: Any?) -> [(purpose: String, flag: String)] {
        guard let setting = setting as? String, !setting.isEmpty else { return [] }
        guard let data = setting.replacingOccurrences(of: "&quot;", with: "\"").data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            warnOnce("Rokt consent mapping is invalid and was ignored.")
            return []
        }
        let flags = [Constants.noTargeting, Constants.noFunctional, Constants.doNotShareOrSell]
        var mappings: [(purpose: String, flag: String)] = []
        for case let entry as [String: Any] in json as? [Any] ?? [] {
            guard let map = entry[Constants.mappingSource] as? String,
                  let value = entry[Constants.mappingDestination] as? String else {
                continue
            }
            let wanted = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let flag = flags.first(where: { $0.caseInsensitiveCompare(wanted) == .orderedSame }) else {
                warnOnce("Rokt consent mapping value \"\(value)\" is not a privacy flag and was ignored.")
                continue
            }
            let purpose = map.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !purpose.isEmpty {
                mappings.append((purpose, flag))
            }
        }
        return mappings
    }

    /// The flags the user's GDPR consent opts out of through the mapping, each `"true"`. A grant or a
    /// purpose with no decision adds nothing, so consent can only add an opt-out, never lift one.
    private func consentPrivacyAttributes(_ user: FilteredMParticleUser?) -> [String: String] {
        // Older cores do not expose consent on the filtered user; consent then adds nothing, rather
        // than reading the unfiltered user state.
        guard !consentMappings.isEmpty,
              let user,
              user.responds(to: NSSelectorFromString("consentState")),
              let gdpr = (user.value(forKey: "consentState") as? MPConsentState)?.gdprConsentState() else {
            return [:]
        }
        let declined = Set(gdpr.compactMap { purpose, consent in
            consent.consented ? nil : purpose.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        var result: [String: String] = [:]
        for mapping in consentMappings where declined.contains(mapping.purpose) {
            result[mapping.flag] = "true"
        }
        return result
    }

    private func warnOnce(_ message: String) {
        guard reportedConsentMappingProblems.insert(message).inserted else { return }
        warning(message)
    }

    /// Sets `$NoTargeting` when the effective `noTargeting` is true and removes it otherwise, as web
    /// does, so a tag no source asks for does not stay on the profile.
    private func syncNoTargetingAttribute(
        effectivePrivacyAttributes: [String: String],
        filteredUser: FilteredMParticleUser?,
        targetUser: MParticleUser? = nil,
        consentOptedOut: Bool = false,
        recordsPlacementResult: Bool = true
    ) {
        let resolvedUser = targetUser ?? identityClient.currentUser
        let placementOptedOut = effectivePrivacyAttributes[Constants.noTargeting]?.lowercased() == "true"
        let optedOut = placementOptedOut || consentOptedOut
        let userID = resolvedUser?.userId ?? filteredUser?.userId
        // Core applies attribute writes later on its queue, so the stored profile can lag behind the
        // kit's own last write. Decide from that write as well, so a queued opposite write never wins.
        var lastRequested: Bool?
        if let userID {
            preparationQueueLock.lock()
            lastRequested = requestedNoTargetingTagByUserID[userID]
            requestedNoTargetingTagByUserID[userID] = optedOut
            // Consent is re-read on every sync, so remembering it here would outlive a later grant.
            if recordsPlacementResult {
                placementNoTargetingByUserID[userID] = placementOptedOut
            }
            preparationQueueLock.unlock()
        }
        let storedAttributes = resolvedUser?.userAttributes ?? filteredUser?.userAttributes ?? [:]
        if optedOut {
            let storedTrue = (storedAttributes[Constants.noTargetingUserAttribute] as? String) == "true"
            guard !storedTrue || lastRequested == false else { return }
            if let resolvedUser {
                resolvedUser.setUserAttribute(Constants.noTargetingUserAttribute, value: "true")
            } else if let kitAPI = self.kitAPI, let filteredUser {
                kitAPI.setUserAttribute(Constants.noTargetingUserAttribute, value: "true", for: filteredUser)
            }
        } else {
            var keys = storedAttributes.keys.filter {
                $0.caseInsensitiveCompare(Constants.noTargetingUserAttribute) == .orderedSame
            }
            if keys.isEmpty && lastRequested == true {
                keys = [Constants.noTargetingUserAttribute]
            }
            for key in keys {
                if let resolvedUser {
                    resolvedUser.removeAttribute(key)
                } else if let kitAPI = self.kitAPI, let filteredUser {
                    kitAPI.removeUserAttribute(key, for: filteredUser)
                }
            }
        }
    }

    func blockedAttributeKeys(
        mapped: [String: String],
        filteredProfile: [String: Any],
        ignoringCase: Bool = false
    ) -> [String] {
        let keptNames = Set(filteredProfile.keys.map { ignoringCase ? $0.lowercased() : $0 })
        return mapped.keys
            .filter { !Self.isReservedKey($0) && !keptNames.contains(ignoringCase ? $0.lowercased() : $0) }
            .sorted()
    }

    /// Keeps writes from immediately consecutive placements visible until the core message queue
    /// persists them. State is scoped by MPID to prevent attributes crossing user boundaries.
    private func attributesByMergingPendingWrites(
        _ attributes: [String: String],
        clearedPrivacyKeys: Set<String> = [],
        userID: NSNumber
    ) -> (attributes: [String: String], generation: UInt) {
        pendingAttributesLock.lock()
        defer { pendingAttributesLock.unlock() }
        if pendingAttributesUserID != userID {
            pendingMappedAttributes = [:]
            pendingClearedPrivacyKeys = []
            pendingAttributesUserID = userID
        }
        pendingMappedAttributes.merge(attributes) { _, latest in latest }
        pendingClearedPrivacyKeys.formUnion(clearedPrivacyKeys)
        pendingAttributesGeneration &+= 1
        return (pendingMappedAttributes, pendingAttributesGeneration)
    }

    private func currentPendingClearedPrivacyKeys(userID: NSNumber?) -> Set<String> {
        guard let userID else { return [] }
        pendingAttributesLock.lock()
        defer { pendingAttributesLock.unlock() }
        guard pendingAttributesUserID == userID else { return [] }
        return pendingClearedPrivacyKeys
    }

    /// Clears only the latest pending-write generation; an older queue callback must not erase
    /// attributes belonging to a newer placement.
    private func clearPendingAttributes(generation: UInt, userID: NSNumber) {
        pendingAttributesLock.lock()
        defer { pendingAttributesLock.unlock() }
        guard pendingAttributesGeneration == generation, pendingAttributesUserID == userID else {
            return
        }
        pendingMappedAttributes = [:]
        pendingClearedPrivacyKeys = []
        pendingAttributesUserID = nil
    }

    /// Installs one process-wide initialization observer while routing success to the active
    /// workspace instance.
    private func registerGlobalEventsIfNeeded() {
        Self.activeInstanceLock.lock()
        guard !Self.didRegisterGlobalEvents else {
            Self.activeInstanceLock.unlock()
            return
        }
        Self.didRegisterGlobalEvents = true
        Self.activeInstanceLock.unlock()

        roktClient.globalEvents { event in
            guard let complete = event as? RoktEvent.InitComplete, complete.success,
                  let instance = Self.currentActiveInstance() else {
                return
            }
            instance.start()
            NotificationCenter.default.post(
                name: NSNotification.Name(rawValue: "mParticle.Rokt.Initialized"),
                object: nil,
                userInfo: [mParticleKitInstanceKey: NSNumber(value: Constants.kitCode)]
            )
        }
    }

    /// Invalidation token for a mounted ``MPRoktLayout`` covering the inputs preparation depends
    /// on that `RoktLayout` cannot observe: workspace, current user (excluding an anonymous
    /// layout's own mismatched-email identify transition), and effective privacy flags after
    /// consent mapping.
    public struct LayoutInvalidationToken: Hashable {
        public let workspaceEpoch: UInt64
        public let userGeneration: UInt64
        public let effectivePrivacyFlags: [String: String]
    }

    private static func attributesMatchAbsorbedIdentify(
        _ callerAttributes: [String: String],
        absorbed: AbsorbedLayoutIdentify
    ) -> Bool {
        if let email = absorbed.email, callerAttributes["email"] == email {
            return true
        }
        if let hashedEmail = absorbed.hashedEmail,
           callerAttributes[Constants.emailSHA256] == hashedEmail {
            return true
        }
        return false
    }

    private static func identitiesCouldMatchPendingIdentify(
        _ identities: [NSNumber: String],
        pending: AbsorbedLayoutIdentify
    ) -> Bool {
        for (identityKey, expectedValue) in pending.expectedIdentities {
            if let actual = identities[identityKey], !actual.isEmpty, actual != expectedValue {
                return false
            }
        }
        return true
    }

    private static func previousUserMatchesAbsorbedIdentify(
        _ user: MParticleUser?,
        identifiedUserID: Int64,
        expectedIdentities: [NSNumber: String]
    ) -> Bool {
        if !hasKnownIdentity(user) {
            return true
        }
        guard user?.userId.int64Value == identifiedUserID,
              !expectedIdentities.isEmpty,
              let identities = user?.identities else {
            return false
        }
        for (key, expectedValue) in expectedIdentities where identities[key] != expectedValue {
            return false
        }
        return true
    }

    private func beginLayoutIdentifyTransition(
        from previousUser: MParticleUser?,
        email: String?,
        hashedEmail: String?,
        expectedIdentities: [NSNumber: String]
    ) -> UInt64? {
        guard !Self.hasKnownIdentity(previousUser) else { return nil }
        let normalizedEmail = (email?.isEmpty == false) ? email : nil
        let normalizedHashedEmail = (hashedEmail?.isEmpty == false) ? hashedEmail : nil
        guard normalizedEmail != nil || normalizedHashedEmail != nil else { return nil }

        let previousUserID = (previousUser?.userId ?? currentFilteredUser(fallback: nil)?.userId)?.int64Value
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        if var existing = absorbedLayoutIdentify {
            let matchesObservedUser = lastObservedLayoutUserID == previousUserID
                || (existing.identifiedUserID != nil
                    && lastObservedLayoutUserID == existing.identifiedUserID
                    && existing.targetGeneration == layoutUserGeneration)
            if existing.previousUserID == previousUserID,
               existing.email == normalizedEmail,
               existing.hashedEmail == normalizedHashedEmail,
               existing.expectedIdentities == expectedIdentities,
               matchesObservedUser {
                existing.pendingCount &+= 1
                absorbedLayoutIdentify = existing
                return existing.token
            }
        }
        if !hasObservedLayoutUserID {
            hasObservedLayoutUserID = true
            lastObservedLayoutUserID = previousUserID
        } else if lastObservedLayoutUserID != previousUserID {
            lastObservedLayoutUserID = previousUserID
            layoutUserGeneration &+= 1
            absorbedLayoutIdentify = nil
        }
        nextLayoutIdentifyToken &+= 1
        let token = nextLayoutIdentifyToken
        absorbedLayoutIdentify = AbsorbedLayoutIdentify(
            token: token,
            previousUserID: previousUserID,
            previousGeneration: layoutUserGeneration,
            email: normalizedEmail,
            hashedEmail: normalizedHashedEmail,
            expectedIdentities: expectedIdentities,
            identifiedUserID: nil,
            targetGeneration: nil,
            completed: false,
            pendingCount: 1
        )
        return token
    }

    private func finishLayoutIdentifyTransition(
        token: UInt64,
        previousUser: MParticleUser?,
        identifiedUserID: Int64?,
        succeeded: Bool
    ) {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        guard var active = absorbedLayoutIdentify, active.token == token else { return }
        if active.pendingCount > 0 {
            active.pendingCount -= 1
        }
        guard succeeded else {
            if active.completed || active.pendingCount > 0 {
                absorbedLayoutIdentify = active
            } else {
                absorbedLayoutIdentify = nil
            }
            return
        }
        guard let identifiedUserID,
              identifiedUserID != active.previousUserID else {
            if active.completed || active.pendingCount > 0 {
                absorbedLayoutIdentify = active
            } else {
                absorbedLayoutIdentify = nil
            }
            return
        }
        guard Self.previousUserMatchesAbsorbedIdentify(
            previousUser,
            identifiedUserID: identifiedUserID,
            expectedIdentities: active.expectedIdentities
        ) else {
            absorbedLayoutIdentify = nil
            return
        }
        if active.identifiedUserID == nil {
            if lastObservedLayoutUserID == active.previousUserID {
                lastObservedLayoutUserID = identifiedUserID
                layoutUserGeneration &+= 1
                active.identifiedUserID = identifiedUserID
                active.targetGeneration = layoutUserGeneration
                active.completed = true
                absorbedLayoutIdentify = active
            } else if lastObservedLayoutUserID == identifiedUserID,
                      layoutUserGeneration == active.previousGeneration &+ 1 {
                active.identifiedUserID = identifiedUserID
                active.targetGeneration = layoutUserGeneration
                active.completed = true
                absorbedLayoutIdentify = active
            } else {
                absorbedLayoutIdentify = nil
            }
        } else if active.identifiedUserID == identifiedUserID,
                  lastObservedLayoutUserID == identifiedUserID,
                  active.targetGeneration == layoutUserGeneration {
            active.completed = true
            absorbedLayoutIdentify = active
        } else {
            absorbedLayoutIdentify = nil
        }
    }

    private func resolvedLayoutUserGeneration(
        for userID: Int64?,
        currentUserIdentities: [NSNumber: String],
        callerAttributes: [String: String]
    ) -> UInt64 {
        preparationQueueLock.lock()
        defer { preparationQueueLock.unlock() }
        if !hasObservedLayoutUserID {
            hasObservedLayoutUserID = true
            lastObservedLayoutUserID = userID
            return layoutUserGeneration
        }
        if lastObservedLayoutUserID != userID {
            let previousID = lastObservedLayoutUserID
            lastObservedLayoutUserID = userID
            layoutUserGeneration &+= 1
            if var pending = absorbedLayoutIdentify,
               !pending.completed,
               pending.identifiedUserID == nil,
               pending.previousUserID == previousID,
               let newUserID = userID,
               Self.identitiesCouldMatchPendingIdentify(
                   currentUserIdentities,
                   pending: pending
               ) {
                pending.identifiedUserID = newUserID
                pending.targetGeneration = layoutUserGeneration
                absorbedLayoutIdentify = pending
            } else {
                absorbedLayoutIdentify = nil
            }
        }
        if let absorbed = absorbedLayoutIdentify,
           let identifiedUserID = absorbed.identifiedUserID,
           let targetGeneration = absorbed.targetGeneration,
           userID == identifiedUserID,
           layoutUserGeneration == targetGeneration,
           Self.attributesMatchAbsorbedIdentify(callerAttributes, absorbed: absorbed) {
            return absorbed.previousGeneration
        }
        return layoutUserGeneration
    }

    /// Computes the current invalidation token for a mounted ``MPRoktLayout``.
    public static func layoutInvalidationToken(for attributes: [String: String]) -> LayoutInvalidationToken {
        let instance: MPRoktKitImplementation?
        let workspace: UInt64
        activeInstanceLock.lock()
        instance = activeInstance
        workspace = workspaceEpoch
        activeInstanceLock.unlock()

        let filteredUser = instance?.currentFilteredUser(fallback: nil)
        let currentUser = instance?.identityClient.currentUser
        let userID = (currentUser?.userId ?? filteredUser?.userId)?.int64Value
        let currentIdentities = currentUser?.identities ?? [:]
        let userGeneration = instance?.resolvedLayoutUserGeneration(
            for: userID,
            currentUserIdentities: currentIdentities,
            callerAttributes: attributes
        ) ?? 0

        let profilePrivacy = instance?.profilePrivacyAttributes(filteredUser: filteredUser) ?? [:]
        let callerPrivacy = mappedPrivacyAttributes(attributes)
        let consentPrivacy = instance?.consentPrivacyAttributes(filteredUser) ?? [:]

        var effective = profilePrivacy
        for (key, value) in callerPrivacy where effective[key]?.lowercased() != "true" {
            effective[key] = value
        }
        effective.merge(consentPrivacy) { _, consent in consent }
        let normalizedPrivacy = effective.mapValues { $0.lowercased() }

        return LayoutInvalidationToken(
            workspaceEpoch: workspace,
            userGeneration: userGeneration,
            effectivePrivacyFlags: normalizedPrivacy
        )
    }

    /// Applies active dashboard key mapping to `attributes` (excluding `screen_view_id`) and
    /// returns the canonical caller privacy attributes.
    public static func mappedPrivacyAttributes(_ attributes: [String: String]) -> [String: String] {
        var attributesWithoutScreenViewId = attributes
        attributesWithoutScreenViewId.removeValue(forKey: Constants.screenViewId)
        let mapped = currentActiveInstance()?.mappedAttributes(attributesWithoutScreenViewId)
            ?? attributesWithoutScreenViewId
        return extractedPrivacyAttributes(mapped)
    }

    /// Snapshot of workspace/session epochs, current user identity, filtered profile attributes,
    /// profile-level privacy attributes, and effective filtered consent privacy attributes used
    /// to validate deferred SwiftUI attribute preparations.
    public struct LayoutStateSnapshot: Hashable {
        public let workspaceEpoch: UInt64
        public let attributeEpoch: UInt64
        public let userID: Int64?
        public let profilePrivacyAttributes: [String: String]
        public let consentPrivacyAttributes: [String: String]
        public let filteredProfileAttributes: [String: String]

        public func matchesInFlightEpoch(_ other: LayoutStateSnapshot) -> Bool {
            workspaceEpoch == other.workspaceEpoch
                && attributeEpoch == other.attributeEpoch
                && userID == other.userID
                && profilePrivacyAttributes == other.profilePrivacyAttributes
                && consentPrivacyAttributes == other.consentPrivacyAttributes
        }
    }

    /// Returns the current workspace/session and attribute epochs along with the active user ID,
    /// filtered profile attributes, profile privacy attributes, and effective filtered consent
    /// privacy attributes.
    public static func activeLayoutState() -> LayoutStateSnapshot {
        let instance: MPRoktKitImplementation?
        let workspace: UInt64
        let attributes: UInt64
        activeInstanceLock.lock()
        instance = activeInstance
        workspace = workspaceEpoch
        attributes = attributeEpoch
        activeInstanceLock.unlock()

        let filteredUser = instance?.currentFilteredUser(fallback: nil)
        let currentUser = instance?.identityClient.currentUser
        let userID = (currentUser?.userId ?? filteredUser?.userId)?.int64Value
        let privacy = instance?.profilePrivacyAttributes(filteredUser: filteredUser) ?? [:]
        let consentPrivacy = instance?.consentPrivacyAttributes(filteredUser) ?? [:]
        let filteredProfile = Self.valuesAsStrings(filteredUser?.userAttributes ?? [:])
        return LayoutStateSnapshot(
            workspaceEpoch: workspace,
            attributeEpoch: attributes,
            userID: userID,
            profilePrivacyAttributes: privacy,
            consentPrivacyAttributes: consentPrivacy,
            filteredProfileAttributes: filteredProfile
        )
    }

    /// The user a mounted layout's caller attributes were captured for.
    public struct LayoutUserBinding: Equatable {
        public let userID: Int64
        public let hadKnownIdentity: Bool
    }

    private static let deviceIdentityTypes: Set<UInt> = [
        MPIdentity.iosAdvertiserId.rawValue,
        MPIdentity.iosVendorId.rawValue,
        MPIdentity.pushToken.rawValue,
        MPIdentity.deviceApplicationStamp.rawValue
    ]

    private static func hasKnownIdentity(_ user: MParticleUser?) -> Bool {
        guard let identities = user?.identities else { return false }
        return identities.contains { key, value in
            !value.isEmpty && !deviceIdentityTypes.contains(key.uintValue)
        }
    }

    /// Captures the current user for caller attributes passed to a layout, or `nil` with no user.
    public static func layoutUserBinding() -> LayoutUserBinding? {
        guard let userID = activeLayoutState().userID else { return nil }
        let hadKnownIdentity = hasKnownIdentity(currentActiveInstance()?.identityClient.currentUser)
        return LayoutUserBinding(userID: userID, hadKnownIdentity: hadKnownIdentity)
    }

    /// Whether caller attributes captured for `binding` may be prepared for the current user.
    ///
    /// When the MPID has changed, attributes carrying an email or configured hashed email are
    /// allowed only if the current user already holds that identity (this layout's own identify, or
    /// a login as the same person). Attributes without one are allowed only if they were captured
    /// for a user with no known identity, so a login after an anonymous mount still prepares while a
    /// switch between known accounts never replays the previous account's attributes.
    public static func layoutAttributes(
        _ attributes: [String: String],
        mayPrepareFor binding: LayoutUserBinding,
        currentUserID: Int64?
    ) -> Bool {
        guard currentUserID != binding.userID else { return true }
        guard currentUserID != nil else { return false }
        let instance = currentActiveInstance()
        let identities = instance?.identityClient.currentUser?.identities ?? [:]
        var carriesIdentity = false
        if let email = attributes["email"], !email.isEmpty {
            carriesIdentity = true
            if identities[NSNumber(value: MPIdentity.email.rawValue)] == email { return true }
        }
        if let hashedEmail = attributes[Constants.emailSHA256], !hashedEmail.isEmpty,
           let hashedIdentity = instance?.hashedEmailIdentityType() {
            carriesIdentity = true
            if identities[hashedIdentity] == hashedEmail { return true }
        }
        return !carriesIdentity && !binding.hadKnownIdentity
    }

    /// Registers a callback invoked when the active workspace, session, or attribute epoch
    /// advances.
    public static func setLayoutSessionInvalidationHandler(_ handler: (() -> Void)?) {
        activeInstanceLock.lock()
        layoutSessionInvalidationHandler = handler
        activeInstanceLock.unlock()
    }

    /// Registers a callback invoked when a workspace stops so in-flight deferred SwiftUI
    /// preparations belonging to that workspace's epochs can complete with `nil` instead of
    /// remaining unanswered.
    public static func setLayoutWorkspaceStopHandler(_ handler: ((ClosedRange<UInt64>) -> Void)?) {
        activeInstanceLock.lock()
        layoutWorkspaceStopHandler = handler
        activeInstanceLock.unlock()
    }

    private func advanceWorkspaceEpochIfActive() {
        let invalidationHandler: (() -> Void)?
        Self.activeInstanceLock.lock()
        if Self.activeInstance === self {
            Self.workspaceEpoch &+= 1
            Self.attributeEpoch &+= 1
            if let range = ownedWorkspaceEpochRange {
                ownedWorkspaceEpochRange = range.lowerBound...Self.workspaceEpoch
            } else {
                ownedWorkspaceEpochRange = Self.workspaceEpoch...Self.workspaceEpoch
            }
            invalidationHandler = Self.layoutSessionInvalidationHandler
        } else {
            invalidationHandler = nil
        }
        Self.activeInstanceLock.unlock()
        invalidationHandler?()
    }

    /// Records `sessionID` as the app's latest session and returns whether it differs from the
    /// previous one. Before the app hands over any session, the widget's current id is the baseline.
    private func recordRequestedSessionID(_ sessionID: String?) -> Bool {
        requestedSessionIDLock.lock()
        defer { requestedSessionIDLock.unlock() }
        let previous = hasRequestedSessionID ? requestedSessionID : roktClient.getSessionID()
        requestedSessionID = sessionID
        hasRequestedSessionID = true
        return previous != sessionID
    }

    private func advanceAttributeEpochIfActive() {
        let invalidationHandler: (() -> Void)?
        Self.activeInstanceLock.lock()
        if Self.activeInstance === self {
            Self.attributeEpoch &+= 1
            invalidationHandler = Self.layoutSessionInvalidationHandler
        } else {
            invalidationHandler = nil
        }
        Self.activeInstanceLock.unlock()
        invalidationHandler?()
    }

    private static func setActiveInstance(_ instance: MPRoktKitImplementation) {
        let invalidationHandler: (() -> Void)?
        activeInstanceLock.lock()
        activeInstance = instance
        workspaceEpoch &+= 1
        attributeEpoch &+= 1
        instance.ownedWorkspaceEpochRange = workspaceEpoch...workspaceEpoch
        invalidationHandler = layoutSessionInvalidationHandler
        activeInstanceLock.unlock()
        invalidationHandler?()
    }

    private static func currentActiveInstance() -> MPRoktKitImplementation? {
        activeInstanceLock.lock()
        defer { activeInstanceLock.unlock() }
        return activeInstance
    }

    private func applyMParticleLogLevel() {
        let level: RoktLogLevel
        switch MParticle.sharedInstance().logLevel {
        case .verbose: level = .verbose
        case .debug: level = .debug
        case .warning: level = .warning
        case .error: level = .error
        default: level = .none
        }
        roktClient.setLogLevel(level)
    }

    private static func roktFrameworkType(_ wrapperSDK: MPWrapperSdk) -> RoktFrameworkType {
        switch wrapperSDK {
        case .cordova: return .Cordova
        case .reactNative: return .ReactNative
        case .flutter: return .Flutter
        case .maui: return .Maui
        default: return .iOS
        }
    }

    /// The placement event carries no custom attributes. The core forwards it to every other kit
    /// and uploads it, while the prepared attributes hold the user's Rokt-filtered profile, the
    /// caller's placement attributes and the identities with the MPID, which Rokt alone receives.
    /// See the README's "Placement analytics" section and the fix in pull request 1012.
    private static func logPlacementEvent(name: String, attributes: [String: String]) {
        guard let event = MPEvent(name: name, type: .other) else { return }
        MParticle.sharedInstance().logEvent(event)
    }

    private static func log(_ message: String) {
        if MParticle.sharedInstance().environment == .development {
            NSLog("%@", "MPRokt -> \(message)")
        }
    }
}
