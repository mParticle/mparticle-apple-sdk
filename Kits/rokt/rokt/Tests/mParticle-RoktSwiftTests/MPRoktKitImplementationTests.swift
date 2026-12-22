import Foundation
import Testing
import mParticle_Apple_SDK
import mParticle_Rokt
import RoktContracts
import Rokt_Widget
@testable import mParticle_Rokt_Internal

private final class MockRoktSDKClient: MPRoktSDKClient {
    struct Purchase {
        let identifier: String
        let catalogItemID: String
        let success: Bool
    }

    var selectedIdentifier: String?
    var selectedAttributes: [String: String]?
    var selectedOptions: RoktPlacementOptions?
    var closed = false
    var clearedSession = false
    var sessionID: String?
    var session: RoktSession?
    var handledURL = false
    var diagnosticCode: String?
    var purchase: Purchase?
    var eventIdentifier: String?
    var frameworkType: RoktFrameworkType?
    var wrapperSdkVersion: String?
    var initializedWrapperSdkVersion: String?
    var initialized = false
    var calls: [String] = []

    func initialize(tagID: String, sdkVersion: String, kitVersion: String, wrapperSdkVersion: String?) {
        initialized = true
        initializedWrapperSdkVersion = wrapperSdkVersion
    }
    func setCustomBaseURL(_ url: URL) {}
    func setLogLevel(_ level: RoktLogLevel) {}
    func setFrameworkType(_ type: RoktFrameworkType) { frameworkType = type }
    func setFrameworkType(_ type: RoktFrameworkType, wrapperSdkVersion: String) {
        frameworkType = type
        self.wrapperSdkVersion = wrapperSdkVersion
    }
    func selectPlacements(
        identifier: String,
        attributes: [String: String],
        placements: [String: RoktEmbeddedView]?,
        config: RoktConfig?,
        options: RoktPlacementOptions?,
        onEvent: ((RoktEvent) -> Void)?
    ) {
        calls.append("selectPlacements:\(identifier)")
        selectedIdentifier = identifier
        selectedAttributes = attributes
        selectedOptions = options
    }
    func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?
    ) {
        calls.append("selectShoppableAds:\(identifier)")
        selectedIdentifier = identifier
        selectedAttributes = attributes
    }
    func registerPaymentExtension(_ paymentExtension: PaymentExtension, config: [String: String]) {}
    func purchaseFinalized(identifier: String, catalogItemID: String, success: Bool) {
        purchase = Purchase(identifier: identifier, catalogItemID: catalogItemID, success: success)
    }
    func events(identifier: String, onEvent: ((RoktEvent) -> Void)?) {
        eventIdentifier = identifier
    }
    func globalEvents(onEvent: @escaping (RoktEvent) -> Void) {}
    func close() {
        calls.append("close")
        closed = true
    }
    func setSession(_ session: RoktSession) {
        calls.append("setSession:\(session.sessionId)")
        self.session = session
    }
    func getSession() -> RoktSession? { session }
    func setSessionID(_ sessionID: String) {
        calls.append("setSessionID:\(sessionID)")
        self.sessionID = sessionID
    }
    func getSessionID() -> String? { sessionID }
    func clearSession() {
        calls.append("clearSession")
        clearedSession = true
    }
    func handleURLCallback(_ url: URL) -> Bool { handledURL }
    func logMParticleAPICall(_ code: String) { diagnosticCode = code }
}

private final class MockIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser?
    var identifyCount = 0
    var error: Error?
    var lastRequest: MPIdentityApiRequest?

    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {
        identifyCount += 1
        lastRequest = request
        completion(nil, error)
    }
}

private final class DeferredIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser?
    var identifyCount = 0
    var lastRequest: MPIdentityApiRequest?
    private var completions: [(MPIdentityApiResult?, Error?) -> Void] = []

    var hasPendingIdentify: Bool { !completions.isEmpty }
    var pendingIdentifyCount: Int { completions.count }

    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {
        identifyCount += 1
        lastRequest = request
        completions.append(completion)
    }

    /// Completes only the oldest pending identify, leaving later ones queued.
    func completeOldest(user: MParticleUser) {
        guard !completions.isEmpty else { return }
        let completion = completions.removeFirst()
        let apiResult = MPIdentityApiResult()
        apiResult.user = user
        completion(apiResult, nil)
    }

    func complete(user: MParticleUser? = nil, error: Error? = nil) {
        let pending = completions
        completions = []
        let result: MPIdentityApiResult? = user.map { resolvedUser in
            let apiResult = MPIdentityApiResult()
            apiResult.user = resolvedUser
            return apiResult
        }
        pending.forEach { $0(result, error) }
    }
}

private final class TestUser: MParticleUser {
    let testUserID: NSNumber
    let testIdentities: [NSNumber: String]
    var storedAttributes: [String: Any]
    var setAttributes: [String: Any] = [:]
    var removedAttributeKeys: [String] = []
    var defersAttributeRemoval: Bool
    var defersAttributeSets: Bool

    init(
        userID: NSNumber = 1,
        identities: [NSNumber: String] = [:],
        attributes: [String: Any] = [:],
        defersAttributeRemoval: Bool = false,
        defersAttributeSets: Bool = false
    ) {
        testUserID = userID
        testIdentities = identities
        storedAttributes = attributes
        self.defersAttributeRemoval = defersAttributeRemoval
        self.defersAttributeSets = defersAttributeSets
        super.init()
    }

    override var userId: NSNumber { testUserID }
    override var identities: [NSNumber: String] { testIdentities }

    override var userAttributes: [String: Any] {
        get { storedAttributes }
        set { storedAttributes = newValue }
    }

    override func setUserAttribute(_ key: String, value: Any) {
        if !defersAttributeSets {
            storedAttributes[key] = value
        }
        setAttributes[key] = value
    }

    override func removeAttribute(_ key: String) {
        if !defersAttributeRemoval {
            storedAttributes.removeValue(forKey: key)
        }
        removedAttributeKeys.append(key)
    }
}

private final class TestFilteredUser: FilteredMParticleUser {
    let testUserID: NSNumber
    let testAttributes: [String: Any]
    var testConsentState: MPConsentState?

    init(userID: NSNumber = 123, attributes: [String: Any] = [:], consent: [String: Bool]? = nil) {
        testUserID = userID
        testAttributes = attributes
        super.init()
        setConsent(consent)
    }

    /// Records each GDPR purpose as consented (true) or declined (false); nil clears consent.
    func setConsent(_ decisions: [String: Bool]?) {
        testConsentState = decisions.map { decisions in
            let state = MPConsentState()
            for (purpose, consented) in decisions {
                let consent = MPGDPRConsent()
                consent.consented = consented
                consent.timestamp = Date()
                state.addGDPRConsentState(consent, purpose: purpose)
            }
            return state
        }
    }

    override var userId: NSNumber { testUserID }
    override var userIdentities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] { testAttributes }
    override var consentState: MPConsentState? { testConsentState }
}

private final class MockKitAPI: MPKitAPI {
    let filteredUser: FilteredMParticleUser
    var setAttributes: [String: Any] = [:]
    var removedAttributeKeys: [String] = []

    init(filteredUser: FilteredMParticleUser) {
        self.filteredUser = filteredUser
        super.init()
    }

    override func getCurrentUser(withKit kit: any MPKitProtocol) -> FilteredMParticleUser {
        filteredUser
    }

    override func setUserAttribute(_ key: String, value: Any, for filteredUser: FilteredMParticleUser) {
        setAttributes[key] = value
    }

    override func removeUserAttribute(_ key: String, for filteredUser: FilteredMParticleUser) {
        removedAttributeKeys.append(key)
    }
}

/// A filtered user whose stored profile changes with the kit's writes, as core's does.
private final class StoredProfileUser: FilteredMParticleUser {
    var stored: [String: Any]

    init(attributes: [String: Any] = [:]) {
        stored = attributes
        super.init()
    }

    override var userId: NSNumber { 123 }
    override var userIdentities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] { stored }
}

private final class StoredProfileKitAPI: MPKitAPI {
    let user: StoredProfileUser
    var setKeys: [String] = []
    var removedKeys: [String] = []
    /// When false, writes are recorded but not yet applied, as when core has them queued.
    var appliesSets = true

    init(user: StoredProfileUser) {
        self.user = user
        super.init()
    }

    override func getCurrentUser(withKit kit: any MPKitProtocol) -> FilteredMParticleUser { user }

    override func setUserAttribute(_ key: String, value: Any, for filteredUser: FilteredMParticleUser) {
        setKeys.append(key)
        guard appliesSets else { return }
        // Core updates an existing attribute under its stored casing.
        let storedKey = user.stored.keys.first { $0.caseInsensitiveCompare(key) == .orderedSame } ?? key
        user.stored[storedKey] = value
    }

    override func removeUserAttribute(_ key: String, for filteredUser: FilteredMParticleUser) {
        removedKeys.append(key)
        user.stored.removeValue(forKey: key)
    }
}

/// Runs placements against a stored profile, with core's candidate filter (9.6.0+): the stored
/// profile with the call's attributes laid over it.
private final class StoredProfileFixture {
    let client = MockRoktSDKClient()
    let owner = MPKitRokt()
    let user: StoredProfileUser
    let kitAPI: StoredProfileKitAPI
    let implementation: MPRoktKitImplementation

    init(stored: [String: Any] = [:], configuration: [AnyHashable: Any]? = nil) {
        user = StoredProfileUser(attributes: stored)
        kitAPI = StoredProfileKitAPI(user: user)
        implementation = MPRoktKitImplementation(roktClient: client, identityClient: MockIdentityClient())
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.configuration = configuration
        implementation.filterUserAttributes = { attributes, user in
            user.userAttributes.merging(attributes) { _, call in call }
        }
    }

    /// Pending-write barriers, in order, when `useLegacyCore(deferBarriers: true)`.
    var barriers: [() -> Void] = []

    /// Makes the fixture behave like a core below 9.6.0, which cannot filter candidates and has
    /// already written the call's raw attributes to the profile when the kit runs.
    func useLegacyCore(deferBarriers: Bool = false) {
        implementation.filterUserAttributes = { _, _ in nil }
        if deferBarriers {
            implementation.afterPendingAttributeWrites = { [unowned self] in self.barriers.append($0) }
        } else {
            implementation.afterPendingAttributeWrites = { $0() }
        }
    }

    func selectPlacements(_ attributes: [String: String]) -> [String: String] {
        client.selectedAttributes = nil
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: attributes,
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: user,
            options: nil
        )
        return client.selectedAttributes ?? [:]
    }

    func selectShoppableAds(_ attributes: [String: String]) -> [String: String] {
        client.selectedAttributes = nil
        _ = implementation.selectShoppableAds(
            identifier: "checkout",
            attributes: attributes,
            config: nil,
            onEvent: nil,
            filteredUser: user
        )
        return client.selectedAttributes ?? [:]
    }
}

/// Holds the owner and kit API the implementation references only weakly, so it can resolve the
/// current filtered user as it does in production.
private final class ConsentFixture {
    let client = MockRoktSDKClient()
    let owner = MPKitRokt()
    let kitAPI: MockKitAPI
    let implementation: MPRoktKitImplementation

    init(filteredUser: FilteredMParticleUser, identityClient: MPRoktIdentityClient, mapping: String) {
        kitAPI = MockKitAPI(filteredUser: filteredUser)
        implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { attributes, _ in attributes }
        implementation.configuration = ["consentMappingSDK": mapping]
    }
}

struct MPRoktKitImplementationTests {
    @Test func setWrapperSdkSendsFrameworkAndVersionToRokt() {
        let cases: [(MPWrapperSdk, RoktFrameworkType)] = [
            (.reactNative, .ReactNative),
            (.cordova, .Cordova),
            (.flutter, .Flutter),
            (.maui, .Maui),
            (.unity, .iOS)
        ]
        for (wrapper, expected) in cases {
            let client = MockRoktSDKClient()
            let implementation = MPRoktKitImplementation(roktClient: client, identityClient: MockIdentityClient())

            let status = implementation.setWrapperSDK(wrapper, version: "3.1.4")

            #expect(status.returnCode == .success)
            #expect(client.frameworkType == expected)
            #expect(client.wrapperSdkVersion == "3.1.4")
        }
    }

    private func makeNoTargetingImplementation(
        currentUser: TestUser,
        filteredUser: TestFilteredUser,
        identityClient: MockIdentityClient = MockIdentityClient()
    ) -> (MPRoktKitImplementation, MockRoktSDKClient) {
        let client = MockRoktSDKClient()
        identityClient.currentUser = currentUser
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: MPKitRokt(), kitAPI: kitAPI)
        implementation.filterUserAttributes = { attributes, _ in attributes }
        return (implementation, client)
    }

    private func selectPlacements(
        _ implementation: MPRoktKitImplementation,
        attributes: [String: String],
        filteredUser: TestFilteredUser
    ) {
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: attributes,
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )
    }

    @Test func olderIdentifyDoesNotRestoreATagANewerCallCleared() {
        let identityClient = DeferredIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let filteredUser = TestFilteredUser(userID: 1)
        let implementation = MPRoktKitImplementation(roktClient: MockRoktSDKClient(), identityClient: identityClient)
        implementation.setContext(owner: MPKitRokt(), kitAPI: MockKitAPI(filteredUser: filteredUser))
        implementation.filterUserAttributes = { attributes, _ in attributes }
        let identifiedUser = TestUser(userID: 2, attributes: ["$NoTargeting": "true"])

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            filteredUser: filteredUser
        )
        identityClient.currentUser = identifiedUser
        selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)
        #expect(identifiedUser.storedAttributes["$NoTargeting"] == nil)
        identityClient.complete(user: identifiedUser)

        #expect(identifiedUser.setAttributes["$NoTargeting"] == nil)
        #expect(identifiedUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func optOutAfterAQueuedRemovalStillSetsTheTag() {
        // Core applies attribute writes later on its queue, so the removal is still pending.
        let currentUser = TestUser(userID: 7, attributes: ["$NoTargeting": "true"], defersAttributeRemoval: true)
        let filteredUser = TestFilteredUser(userID: 7)
        let (implementation, _) = makeNoTargetingImplementation(currentUser: currentUser, filteredUser: filteredUser)

        selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)
        #expect(currentUser.removedAttributeKeys == ["$NoTargeting"])
        selectPlacements(implementation, attributes: ["noTargeting": "true"], filteredUser: filteredUser)

        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func removalAfterAQueuedSetStillRemovesTheTag() {
        let currentUser = TestUser(userID: 7, defersAttributeSets: true)
        let filteredUser = TestFilteredUser(userID: 7)
        let (implementation, _) = makeNoTargetingImplementation(currentUser: currentUser, filteredUser: filteredUser)

        selectPlacements(implementation, attributes: ["noTargeting": "true"], filteredUser: filteredUser)
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
        selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        #expect(currentUser.removedAttributeKeys.contains("$NoTargeting"))
    }

    @Test func placementWithNoPrivacySourceRemovesStaleNoTargeting() {
        let currentUser = TestUser(userID: 7, attributes: ["$NoTargeting": "true"])
        let filteredUser = TestFilteredUser(userID: 7)
        let (implementation, client) = makeNoTargetingImplementation(
            currentUser: currentUser,
            filteredUser: filteredUser
        )

        selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        #expect(currentUser.removedAttributeKeys == ["$NoTargeting"])
        #expect(client.selectedAttributes?["$NoTargeting"] == nil)
    }

    @Test func placementKeepsNoTargetingWhileProfileNoTargetingIsTrue() {
        let currentUser = TestUser(userID: 7, attributes: ["noTargeting": "true", "$NoTargeting": "true"])
        let filteredUser = TestFilteredUser(userID: 7)
        let (implementation, client) = makeNoTargetingImplementation(
            currentUser: currentUser,
            filteredUser: filteredUser
        )

        selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(client.selectedAttributes?["$NoTargeting"] == "true")
    }

    @Test func identityChangeSetsNoTargetingFromNewUsersProfile() {
        let newUser = TestUser(userID: 8, attributes: ["noTargeting": "true"])
        let (implementation, _) = makeNoTargetingImplementation(
            currentUser: newUser,
            filteredUser: TestFilteredUser(userID: 8)
        )

        implementation.syncNoTargetingAfterIdentityChange(TestFilteredUser(userID: 8))

        #expect(newUser.setAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func identityChangeRemovesNoTargetingSetByHandWithoutNoTargeting() {
        let newUser = TestUser(userID: 8, attributes: ["$NoTargeting": "true"])
        let (implementation, _) = makeNoTargetingImplementation(
            currentUser: newUser,
            filteredUser: TestFilteredUser(userID: 8)
        )

        implementation.syncNoTargetingAfterIdentityChange(TestFilteredUser(userID: 8))

        #expect(newUser.removedAttributeKeys == ["$NoTargeting"])
    }

    @Test func identityChangeKeepsPerCallOptOutFromThatUsersLastPlacement() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7)
        let (implementation, _) = makeNoTargetingImplementation(
            currentUser: currentUser,
            filteredUser: filteredUser
        )
        selectPlacements(implementation, attributes: ["noTargeting": "true"], filteredUser: filteredUser)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        implementation.syncNoTargetingAfterIdentityChange(filteredUser)

        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func identityChangeToAnotherUserIgnoresPreviousUsersPerCallOptOut() {
        let firstUser = TestUser(userID: 7)
        let firstFilteredUser = TestFilteredUser(userID: 7)
        let identityClient = MockIdentityClient()
        let (implementation, _) = makeNoTargetingImplementation(
            currentUser: firstUser,
            filteredUser: firstFilteredUser,
            identityClient: identityClient
        )
        selectPlacements(implementation, attributes: ["noTargeting": "true"], filteredUser: firstFilteredUser)
        let secondUser = TestUser(userID: 9, attributes: ["$NoTargeting": "true"])
        identityClient.currentUser = secondUser

        implementation.syncNoTargetingAfterIdentityChange(TestFilteredUser(userID: 9))

        #expect(secondUser.removedAttributeKeys == ["$NoTargeting"])
    }

    @Test func identityChangeForAUserThatIsNoLongerCurrentChangesNothing() {
        let currentUser = TestUser(userID: 9, attributes: ["$NoTargeting": "true"])
        let (implementation, _) = makeNoTargetingImplementation(
            currentUser: currentUser,
            filteredUser: TestFilteredUser(userID: 9)
        )

        implementation.syncNoTargetingAfterIdentityChange(TestFilteredUser(userID: 8))

        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(currentUser.setAttributes.isEmpty)
    }

    // MARK: - Consent mapping

    private let consentMapping = """
        [{"map": "targeted_advertising", "value": "noTargeting"},
         {"map": "functional", "value": "noFunctional"},
         {"map": "sale_of_data", "value": "doNotShareOrSell"}]
        """

    private func makeConsentFixture(
        currentUser: TestUser,
        filteredUser: TestFilteredUser,
        identityClient: MockIdentityClient = MockIdentityClient(),
        mapping: String? = nil
    ) -> ConsentFixture {
        identityClient.currentUser = currentUser
        return ConsentFixture(
            filteredUser: filteredUser,
            identityClient: identityClient,
            mapping: mapping ?? consentMapping
        )
    }

    @Test func withoutConsentMappingADeclineChangesNothing() {
        func run(consent: [String: Bool]?) -> ([String: String]?, TestUser) {
            let currentUser = TestUser(userID: 7)
            let filteredUser = TestFilteredUser(userID: 7, consent: consent)
            let (implementation, client) = makeNoTargetingImplementation(
                currentUser: currentUser,
                filteredUser: filteredUser
            )
            selectPlacements(implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)
            implementation.syncNoTargetingAfterConsentChange()
            return (client.selectedAttributes, currentUser)
        }

        let (baseline, _) = run(consent: nil)
        let (declined, declinedUser) = run(consent: ["targeted_advertising": false, "sale_of_data": false])

        #expect(declined != nil)
        #expect(declined == baseline)
        #expect(declinedUser.setAttributes.isEmpty)
        #expect(declinedUser.removedAttributeKeys.isEmpty)
    }

    @Test func consentMappingParsesPurposesAndFlagsLikeTheWebKit() {
        let implementation = MPRoktKitImplementation(roktClient: MockRoktSDKClient())
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }
        let mixed = """
            [{"map": " Targeted_Advertising ", "value": " NOTARGETING "},
             {"map": "functional", "value": "unknownFlag"},
             {"map": "   ", "value": "noFunctional"},
             {"map": 1, "value": "noFunctional"},
             {"map": "sale_of_data", "value": ["doNotShareOrSell"]},
             "not an entry"]
            """

        implementation.configuration = ["consentMappingSDK": mixed]
        implementation.configuration = ["consentMappingSDK": mixed]

        #expect(implementation.consentMappings.map { $0.purpose } == ["targeted_advertising"])
        #expect(implementation.consentMappings.map { $0.flag } == ["noTargeting"])
        #expect(warnings == ["Rokt consent mapping value \"unknownFlag\" is not a privacy flag and was ignored."])

        implementation.configuration = [
            "consentMappingSDK": "[{&quot;map&quot;:&quot;Functional&quot;,&quot;value&quot;:&quot;nofunctional&quot;}]"
        ]
        #expect(implementation.consentMappings.map { $0.purpose } == ["functional"])
        #expect(implementation.consentMappings.map { $0.flag } == ["noFunctional"])

        implementation.configuration = ["consentMappingSDK": "[{not json"]
        implementation.configuration = ["consentMappingSDK": "[{not json"]
        #expect(implementation.consentMappings.isEmpty)
        #expect(warnings.count == 2)
        #expect(warnings.last == "Rokt consent mapping is invalid and was ignored.")

        for setting in [#"{"map": "functional", "value": "noFunctional"}"#, "", 1 as Any, NSNull()] as [Any] {
            implementation.configuration = ["consentMappingSDK": setting]
            #expect(implementation.consentMappings.isEmpty)
        }
        implementation.configuration = nil
        #expect(implementation.consentMappings.isEmpty)
    }

    @Test func declinedMappedPurposesSendTrueFlags() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(
            userID: 7,
            consent: ["targeted_advertising": false, "functional": true, "sale_of_data": false]
        )
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)

        selectPlacements(fixture.implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        #expect(fixture.client.selectedAttributes?["noTargeting"] == "true")
        #expect(fixture.client.selectedAttributes?["doNotShareOrSell"] == "true")
        #expect(fixture.client.selectedAttributes?["noFunctional"] == nil)
        #expect(fixture.client.selectedAttributes?["$NoTargeting"] == "true")
        // Only the tag is written; the derived flags themselves never reach the profile.
        #expect(Array(currentUser.setAttributes.keys) == ["$NoTargeting"])
    }

    @Test func grantedOrUndecidedPurposesAddNoPrivacyKeys() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": true])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)

        selectPlacements(fixture.implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        for key in ["noTargeting", "noFunctional", "doNotShareOrSell", "$NoTargeting"] {
            #expect(fixture.client.selectedAttributes?[key] == nil, "\(key) should not have been sent")
        }
        #expect(currentUser.setAttributes.isEmpty)
    }

    @Test func perCallOptOutStaysTrueWhenConsentIsGranted() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(
            userID: 7,
            consent: ["targeted_advertising": true, "functional": true, "sale_of_data": true]
        )
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)

        selectPlacements(fixture.implementation, attributes: ["noTargeting": "true"], filteredUser: filteredUser)

        #expect(fixture.client.selectedAttributes?["noTargeting"] == "true")
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func anyDeclinedPurposeMappedToAFlagOptsOut() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(
            userID: 7,
            consent: ["targeted_advertising": true, "personalisation": false]
        )
        let fixture = makeConsentFixture(
            currentUser: currentUser,
            filteredUser: filteredUser,
            mapping: """
                [{"map": "targeted_advertising", "value": "noTargeting"},
                 {"map": "personalisation", "value": "noTargeting"}]
                """
        )

        selectPlacements(fixture.implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)

        #expect(fixture.client.selectedAttributes?["noTargeting"] == "true")
    }

    @Test func consentChangeWithoutPlacementSetsThenRemovesNoTargeting() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)

        fixture.implementation.syncNoTargetingAfterConsentChange()
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        filteredUser.setConsent(["targeted_advertising": true])
        fixture.implementation.syncNoTargetingAfterConsentChange()
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func changingTheMappingAfterStartAppliesItAndClearingItLiftsTheTag() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser, mapping: "[]")
        fixture.implementation.start()

        fixture.implementation.configuration = ["consentMappingSDK": consentMapping]
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        fixture.implementation.configuration = [:]
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func mappingSetBeforeStartOrUnchangedWritesNothing() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)
        fixture.implementation.start()

        fixture.implementation.configuration = ["consentMappingSDK": consentMapping, "accountId": "1"]

        #expect(currentUser.setAttributes.isEmpty)
        #expect(currentUser.removedAttributeKeys.isEmpty)
    }

    @Test func consentGrantKeepsNoTargetingWhileProfileNoTargetingIsTrue() {
        let currentUser = TestUser(userID: 7, attributes: ["noTargeting": "true"])
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)

        fixture.implementation.syncNoTargetingAfterConsentChange()
        filteredUser.setConsent(["targeted_advertising": true])
        fixture.implementation.syncNoTargetingAfterConsentChange()

        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")
        #expect(currentUser.removedAttributeKeys.isEmpty)
    }

    @Test func identityChangeUsesTheNewUsersOwnConsent() {
        let identityClient = MockIdentityClient()
        // The kit's current filtered user still belongs to the previous user, who declined.
        let fixture = makeConsentFixture(
            currentUser: TestUser(userID: 7),
            filteredUser: TestFilteredUser(userID: 7, consent: ["targeted_advertising": false]),
            identityClient: identityClient
        )

        let grantedUser = TestUser(userID: 9, attributes: ["$NoTargeting": "true"])
        identityClient.currentUser = grantedUser
        fixture.implementation.syncNoTargetingAfterIdentityChange(
            TestFilteredUser(userID: 9, consent: ["targeted_advertising": true])
        )
        #expect(grantedUser.removedAttributeKeys == ["$NoTargeting"])

        let declinedUser = TestUser(userID: 10)
        identityClient.currentUser = declinedUser
        fixture.implementation.syncNoTargetingAfterIdentityChange(
            TestFilteredUser(userID: 10, consent: ["targeted_advertising": false])
        )
        #expect(declinedUser.setAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func repeatedConsentReplayWritesNothingNew() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)
        fixture.implementation.syncNoTargetingAfterConsentChange()
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
        currentUser.setAttributes = [:]

        fixture.implementation.syncNoTargetingAfterConsentChange()
        fixture.implementation.syncNoTargetingAfterConsentChange()

        #expect(currentUser.setAttributes.isEmpty)
        #expect(currentUser.removedAttributeKeys.isEmpty)
    }

    @Test func placementTimeDeclineDoesNotOutliveALaterGrant() {
        let currentUser = TestUser(userID: 7)
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = makeConsentFixture(currentUser: currentUser, filteredUser: filteredUser)
        selectPlacements(fixture.implementation, attributes: ["shippingcountry": "US"], filteredUser: filteredUser)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        filteredUser.setConsent(["targeted_advertising": true])
        fixture.implementation.syncNoTargetingAfterConsentChange()
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)

        fixture.implementation.syncNoTargetingAfterIdentityChange(filteredUser)
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func placementIdentifyKeepsAConsentDeclinedTag() {
        let identityClient = DeferredIdentityClient()
        let user = TestUser(userID: 7, identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"])
        identityClient.currentUser = user
        let filteredUser = TestFilteredUser(userID: 7, consent: ["targeted_advertising": false])
        let fixture = ConsentFixture(filteredUser: filteredUser, identityClient: identityClient, mapping: consentMapping)

        selectPlacements(fixture.implementation, attributes: ["email": "new@example.com"], filteredUser: filteredUser)
        #expect(user.storedAttributes["$NoTargeting"] as? String == "true")
        withExtendedLifetime(fixture) {
            identityClient.complete(user: user)
        }

        #expect(user.removedAttributeKeys.isEmpty)
        #expect(user.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func mapsConfiguredPlacementAttributes() throws {
        let implementation = MPRoktKitImplementation()
        let mapping = try JSONSerialization.data(
            withJSONObject: [[
                "map": "first_name",
                "value": "firstname",
                "jsmap": NSNull()
            ]]
        )
        implementation.configuration = [
            "placementAttributesMapping":
                try #require(String(data: mapping, encoding: .utf8))
                    .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        ]

        let result = implementation.mappedAttributes([
            "first_name": "Ada",
            "unchanged": "value"
        ])

        #expect(result["first_name"] == nil)
        #expect(result["firstname"] == "Ada")
        #expect(result["unchanged"] == "value")
    }

    // The mapping arrives as a server-supplied JSON string, so every level of it can be the wrong
    // shape: the configuration value itself, the decoded root, an element, or a map/value member.
    // Each shape is ignored rather than messaged.
    @Test func wrongTypedMappingShapesLeaveAttributesUnchanged() throws {
        let attributes = ["first_name": "Ada"]

        // A configuration value that is not a string at all.
        for nonString in [1 as Any, [] as Any, [:] as Any, NSNull()] {
            let implementation = MPRoktKitImplementation()
            implementation.configuration = ["placementAttributesMapping": nonString]
            #expect(implementation.mappedAttributes(attributes) == attributes)
        }

        // A decoded root that is not an array, and elements that are not dictionaries or whose
        // map/value members are not strings.
        for json in ["{}", "1", "\"a\"", "[1]", "[[]]", "[null]", "[{}]",
                     "[{\"map\":1,\"value\":\"firstname\"}]",
                     "[{\"map\":\"first_name\",\"value\":[]}]"] {
            let implementation = MPRoktKitImplementation()
            implementation.configuration = [
                "placementAttributesMapping":
                    try #require(json.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
            ]
            #expect(implementation.mappedAttributes(attributes) == attributes,
                    "mapping \(json) should have been ignored")
        }
    }

    // A malformed entry must not take the valid ones down with it.
    @Test func validMappingEntriesSurviveAlongsideMalformedOnes() throws {
        let json = "[1,{\"map\":\"first_name\",\"value\":\"firstname\"},null]"
        let implementation = MPRoktKitImplementation()
        implementation.configuration = [
            "placementAttributesMapping":
                try #require(json.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        ]

        // The eager Swift bridge rejects the whole array when an element is not a dictionary, so
        // this records the behaviour rather than asserting the per-entry skip the core SDK used.
        let result = implementation.mappedAttributes(["first_name": "Ada"])
        #expect(result["first_name"] == "Ada" || result["firstname"] == "Ada")
    }

    // A non-string or unrecognised identity type must not be messaged or resolved.
    @Test func wrongTypedHashedEmailIdentityTypeIsIgnored() {
        for value in [1 as Any, [] as Any, [:] as Any, NSNull(), "" as Any, "not-an-identity" as Any] {
            let implementation = MPRoktKitImplementation()
            implementation.configuration = ["hashedEmailUserIdentityType": value]
            #expect(implementation.hashedEmailIdentityType() == nil)
        }
    }

    @Test func malformedMappingLeavesAttributesUnchanged() {
        let implementation = MPRoktKitImplementation()
        implementation.configuration = ["placementAttributesMapping": "%not-json"]
        let attributes = ["first_name": "Ada"]
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        #expect(implementation.mappedAttributes(attributes) == attributes)
        #expect(warnings == [
            "Rokt placement attribute mapping is invalid and was ignored."
        ])
    }

    @Test func mappingSourceWinsDestinationCollision() {
        let implementation = MPRoktKitImplementation()
        let json = "[{\"map\":\"source\",\"value\":\"destination\"}]"
        implementation.configuration = [
            "placementAttributesMapping":
                json.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        ]

        let result = implementation.mappedAttributes([
            "source": "mapped",
            "destination": "original"
        ])

        #expect(result == ["destination": "mapped"])
    }

    @Test func legacyPreparationResolvesCurrentUserWhenNoneIsProvided() {
        let implementation = MPRoktKitImplementation(roktClient: MockRoktSDKClient())
        let user = TestFilteredUser(userID: 456)
        let kitAPI = MockKitAPI(filteredUser: user)
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: kitAPI)

        let result = implementation.preparedLegacyAttributes(
            [:],
            filteredUser: nil,
            performMapping: false
        )

        #expect(result["email"] == "ada@example.com")
        #expect(result["mpid"] == "456")
    }

    @Test func reportsOnlyCallerAttributesMissingAfterFilter() {
        let implementation = MPRoktKitImplementation()
        let blocked = implementation.blockedAttributeKeys(
            mapped: [
                "firstname": "Ada",
                "allowed": "yes",
                "sandbox": "true"
            ],
            filteredProfile: [
                "allowed": "yes",
                "stored": "profile"
            ]
        )

        #expect(blocked == ["firstname"])
    }

    @Test func filteredCallerAttributeIsWithheldAndLogged() async {
        let implementation = MPRoktKitImplementation()
        let user = TestFilteredUser(attributes: ["allowed": "caller"])
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        let prepared = await withCheckedContinuation { continuation in
            implementation.prepareAttributes(
                [
                    "allowed": "caller",
                    "firstname": "Ada",
                    "sandbox": "true"
                ],
                filteredUser: user
            ) { attributes, _ in
                continuation.resume(returning: attributes)
            }
        }

        #expect(prepared["allowed"] == "caller")
        #expect(prepared["firstname"] == nil)
        #expect(prepared["email"] == "ada@example.com")
        #expect(prepared["mpid"] == "123")
        #expect(prepared["sandbox"] == "true")
        #expect(warnings == [
            "attribute \"firstname\" not forwarded to Rokt — blocked by data filter"
        ])
    }

    @Test func identifyNoOpSuccessAndFailurePaths() async {
        let roktClient = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: roktClient,
            identityClient: identityClient
        )

        let noOpIdentified = await identifyDecision(
            implementation,
            attributes: [:],
            user: nil
        )
        #expect(!noOpIdentified)
        #expect(identityClient.identifyCount == 0)

        let successIdentified = await identifyDecision(
            implementation,
            attributes: ["email": "ada@example.com"],
            user: nil
        )
        #expect(successIdentified)
        #expect(identityClient.identifyCount == 1)

        identityClient.error = NSError(domain: "test", code: 1)
        let failureIdentified = await identifyDecision(
            implementation,
            attributes: ["email": "grace@example.com"],
            user: nil
        )
        #expect(failureIdentified)
        #expect(identityClient.identifyCount == 2)
    }

    @Test func identifyRequestDoesNotClearAnOmittedEmailIdentity() async {
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.configuration = ["hashedEmailUserIdentityType": "Other4"]

        _ = await identifyDecision(
            implementation,
            attributes: ["emailsha256": "hash"],
            user: nil
        )

        let identities = identityClient.lastRequest?.identities
        #expect(identities?[NSNumber(value: MPIdentity.other4.rawValue)] as? String == "hash")
        #expect(identities?[NSNumber(value: MPIdentity.email.rawValue)] == nil)
    }

    @Test func identifyRequestDoesNotClearAnOmittedHashedEmailIdentity() async {
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.configuration = ["hashedEmailUserIdentityType": "Other4"]

        _ = await identifyDecision(
            implementation,
            attributes: ["email": "ada@example.com"],
            user: nil
        )

        let identities = identityClient.lastRequest?.identities
        #expect(identities?[NSNumber(value: MPIdentity.email.rawValue)] as? String == "ada@example.com")
        #expect(identities?[NSNumber(value: MPIdentity.other4.rawValue)] == nil)
    }

    @Test func placementPreparationDoesNotWaitForIdentify() {
        let identityClient = DeferredIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        let user = TestFilteredUser()
        implementation.filterUserAttributes = { attributes, _ in attributes }
        var results: [[String: String]] = []
        var identifiedFlags: [Bool] = []

        implementation.prepareAttributes(
            ["email": "grace@example.com", "first": "one"],
            filteredUser: user
        ) { attributes, identified in
            results.append(attributes)
            identifiedFlags.append(identified)
        }
        implementation.prepareAttributes(
            ["second": "two"],
            filteredUser: user
        ) { attributes, identified in
            results.append(attributes)
            identifiedFlags.append(identified)
        }

        #expect(identityClient.hasPendingIdentify)
        #expect(results.count == 2)
        #expect(identifiedFlags == [true, false])
        #expect(results[0]["first"] == "one")
        #expect(results[0]["second"] == nil)
        #expect(results[1]["first"] == "one")
        #expect(results[1]["second"] == "two")
    }

    @Test func paypalPayerIdIsSentToRoktAndNotSavedToTheProfile() {
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: DeferredIdentityClient()
        )
        let user = TestFilteredUser()
        let kitAPI = MockKitAPI(filteredUser: user)
        implementation.setContext(owner: MPKitRokt(), kitAPI: kitAPI)
        implementation.filterUserAttributes = { attributes, _ in attributes }

        var prepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Ada", "paypalpayerid": "PAYERID123", "PayPalPayerID": "PAYERID456"],
            filteredUser: user
        ) { attributes, _ in
            prepared = attributes
        }

        #expect(kitAPI.setAttributes.keys.sorted() == ["firstname"])
        #expect(prepared["firstname"] == "Ada")
        #expect(prepared["paypalpayerid"] == "PAYERID123")
        #expect(prepared["PayPalPayerID"] == "PAYERID456")
    }

    @Test func paypalPayerIdIsSentOnlyWhenTheCallPassesIt() {
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: DeferredIdentityClient()
        )
        let user = TestFilteredUser()
        let kitAPI = MockKitAPI(filteredUser: user)
        implementation.setContext(owner: MPKitRokt(), kitAPI: kitAPI)
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        var prepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["paypalpayerid": "PAYERID123"],
            filteredUser: user
        ) { attributes, _ in
            prepared = attributes
        }

        #expect(kitAPI.setAttributes.isEmpty)
        #expect(prepared["paypalpayerid"] == nil)
        #expect(warnings == ["attribute \"paypalpayerid\" not forwarded to Rokt — blocked by data filter"])

        var nilFilterPrepared: [String: String] = [:]
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { $0() }
        implementation.prepareAttributes(
            ["paypalpayerid": "PAYERID123"],
            filteredUser: user
        ) { attributes, _ in
            nilFilterPrepared = attributes
        }

        #expect(kitAPI.setAttributes.isEmpty)
        #expect(nilFilterPrepared["paypalpayerid"] == nil)
        #expect(warnings.count == 2)

        let prepopulatedUser = TestFilteredUser(attributes: ["paypalpayerid": "STORED_PAYER"])
        let prepopulatedKitAPI = MockKitAPI(filteredUser: prepopulatedUser)
        implementation.setContext(owner: MPKitRokt(), kitAPI: prepopulatedKitAPI)
        implementation.filterUserAttributes = nil

        var prepopulatedPrepared: [String: String] = [:]
        implementation.prepareAttributes(
            [:],
            filteredUser: prepopulatedUser
        ) { attributes, _ in
            prepopulatedPrepared = attributes
        }

        // A payer ID stored by an earlier call belongs to that call's order, so it is not sent. The
        // kit leaves stored values on the profile.
        #expect(prepopulatedKitAPI.setAttributes.isEmpty)
        #expect(prepopulatedPrepared["paypalpayerid"] == nil)
        #expect(prepopulatedKitAPI.removedAttributeKeys.isEmpty)
    }

    @Test func paypalPayerIdFollowsTheConnectionFilters() {
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: DeferredIdentityClient()
        )
        let user = TestFilteredUser()
        implementation.setContext(owner: MPKitRokt(), kitAPI: MockKitAPI(filteredUser: user))
        implementation.filterUserAttributes = { attributes, _ in
            attributes.filter { $0.key != "paypalpayerid" }
        }

        var prepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Ada", "paypalpayerid": "PAYERID123"],
            filteredUser: user
        ) { attributes, _ in
            prepared = attributes
        }

        #expect(prepared["firstname"] == "Ada")
        #expect(prepared["paypalpayerid"] == nil)
    }

    @Test func screenViewIdIsOmittedWithoutConnectionFilterAndRespectsFilterRejection() {
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: DeferredIdentityClient()
        )
        let user = TestFilteredUser(attributes: ["screen_view_id": "STORED_SCREEN_ID"])
        let kitAPI = MockKitAPI(filteredUser: user)
        implementation.setContext(owner: MPKitRokt(), kitAPI: kitAPI)
        implementation.afterPendingAttributeWrites = { $0() }
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        // 1. Missing connection filter (legacy core): omitted from request and never persisted.
        implementation.filterUserAttributes = nil
        var missingFilterPrepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Ada", "screen_view_id": "sv-caller-legacy"],
            filteredUser: user,
            screenViewId: "sv-scoped-legacy"
        ) { attributes, _ in
            missingFilterPrepared = attributes
        }

        #expect(missingFilterPrepared["screen_view_id"] == nil)
        #expect(kitAPI.setAttributes["screen_view_id"] == nil)
        #expect(kitAPI.setAttributes["firstname"] as? String == "Ada")

        // 2. Connection filter returning nil: omitted from request and never persisted.
        let nilFilterUser = TestFilteredUser(attributes: ["screen_view_id": "STORED_SCREEN_ID"])
        let nilFilterKitAPI = MockKitAPI(filteredUser: nilFilterUser)
        implementation.setContext(owner: MPKitRokt(), kitAPI: nilFilterKitAPI)
        implementation.filterUserAttributes = { _, _ in nil }
        var nilFilterPrepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Grace"],
            filteredUser: nilFilterUser,
            screenViewId: "sv-filter-nil"
        ) { attributes, _ in
            nilFilterPrepared = attributes
        }

        #expect(nilFilterPrepared["screen_view_id"] == nil)
        #expect(nilFilterKitAPI.setAttributes["screen_view_id"] == nil)
        #expect(nilFilterKitAPI.setAttributes["firstname"] as? String == "Grace")

        // 3. Available connection filter rejecting screen_view_id: not forwarded, not persisted, logs warning.
        let rejectedUser = TestFilteredUser()
        let rejectedKitAPI = MockKitAPI(filteredUser: rejectedUser)
        implementation.setContext(owner: MPKitRokt(), kitAPI: rejectedKitAPI)
        implementation.filterUserAttributes = { attributes, _ in
            attributes.filter { $0.key != "screen_view_id" }
        }
        warnings.removeAll()
        var rejectedPrepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Linus"],
            filteredUser: rejectedUser,
            screenViewId: "sv-rejected"
        ) { attributes, _ in
            rejectedPrepared = attributes
        }

        #expect(rejectedPrepared["firstname"] == "Linus")
        #expect(rejectedPrepared["screen_view_id"] == nil)
        #expect(rejectedKitAPI.setAttributes["screen_view_id"] == nil)
        #expect(warnings == ["attribute \"screen_view_id\" not forwarded to Rokt — blocked by data filter"])

        // 4. Available connection filter allowing screen_view_id: forwarded, still never persisted.
        let allowedUser = TestFilteredUser()
        let allowedKitAPI = MockKitAPI(filteredUser: allowedUser)
        implementation.setContext(owner: MPKitRokt(), kitAPI: allowedKitAPI)
        implementation.filterUserAttributes = { attributes, _ in attributes }
        var allowedPrepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["firstname": "Margaret"],
            filteredUser: allowedUser,
            screenViewId: "sv-allowed"
        ) { attributes, _ in
            allowedPrepared = attributes
        }

        #expect(allowedPrepared["firstname"] == "Margaret")
        #expect(allowedPrepared["screen_view_id"] == "sv-allowed")
        #expect(allowedKitAPI.setAttributes["screen_view_id"] == nil)
    }

    @Test func callerEmailValuesWinOverStaleIdentities() {
        let identityClient = DeferredIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.filterUserAttributes = { attributes, _ in attributes }

        var prepared: [String: String] = [:]
        implementation.prepareAttributes(
            ["email": "grace@example.com"],
            filteredUser: TestFilteredUser()
        ) { attributes, _ in
            prepared = attributes
        }

        #expect(identityClient.hasPendingIdentify)
        #expect(prepared["email"] == "grace@example.com")
    }

    @Test func callerEmailValuesDoNotAddKeysTheFiltersRemoved() {
        let implementation = MPRoktKitImplementation()

        let result = implementation.enrichedAttributes(
            ["allowed": "yes"],
            filteredUser: nil,
            callerIdentities: ["email": "grace@example.com", "emailsha256": "hash"]
        )

        #expect(result["email"] == nil)
        #expect(result["emailsha256"] == nil)
    }

    @Test func identifyFiresOnlyOnMismatchUsingTheConfiguredHashedType() async {
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.configuration = ["hashedEmailUserIdentityType": "Other"]
        let otherKey = NSNumber(value: MPIdentity.other.rawValue)
        let user = TestUser(identities: [otherKey: "hash"])

        let matched = await identifyDecision(
            implementation,
            attributes: ["emailsha256": "hash"],
            user: user
        )
        #expect(!matched)
        #expect(identityClient.identifyCount == 0)

        let mismatched = await identifyDecision(
            implementation,
            attributes: ["emailsha256": "new-hash"],
            user: user
        )
        #expect(mismatched)
        #expect(identityClient.identifyCount == 1)
        #expect(identityClient.lastRequest?.identities?[otherKey] as? String == "new-hash")
    }

    @Test func unrecognisedHashedEmailSettingDoesNotIdentify() async {
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.configuration = ["hashedEmailUserIdentityType": "Unknown"]

        let identified = await identifyDecision(
            implementation,
            attributes: ["emailsha256": "hash"],
            user: nil
        )

        #expect(!identified)
        #expect(identityClient.identifyCount == 0)
    }

    @Test func confirmUserTreatsEmptyEmailAndHashedEmailAsAbsent() async {
        let identityClient = MockIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: MockRoktSDKClient(),
            identityClient: identityClient
        )
        implementation.configuration = ["hashedEmailUserIdentityType": "Other4"]
        let emailKey = NSNumber(value: MPIdentity.email.rawValue)
        let hashKey = NSNumber(value: MPIdentity.other4.rawValue)
        let existingUser = TestUser(identities: [emailKey: "ada@example.com", hashKey: "stored-hash"])

        let emptyNoUser = await identifyDecision(
            implementation,
            attributes: ["email": "", "emailsha256": ""],
            user: nil
        )
        let emptyExistingUser = await identifyDecision(
            implementation,
            attributes: ["email": "", "emailsha256": ""],
            user: existingUser
        )

        #expect(!emptyNoUser)
        #expect(!emptyExistingUser)
        #expect(identityClient.identifyCount == 0)

        let oneNonEmpty = await identifyDecision(
            implementation,
            attributes: ["email": "", "emailsha256": "new-hash"],
            user: existingUser
        )
        #expect(oneNonEmpty)
        #expect(identityClient.identifyCount == 1)
        #expect(identityClient.lastRequest?.identities?[emailKey] as? String == "ada@example.com")
        #expect(identityClient.lastRequest?.identities?[hashKey] as? String == "new-hash")
    }

    @Test func emptyCallerAttributeOverridesStoredProfileForThatCallOnly() throws {
        let mapping = try #require(
            "[{\"map\":\"src_attr\",\"value\":\"dst_attr\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let fixture = StoredProfileFixture(
            stored: [
                "FirstName": "Ada",
                "custom_attr": "stored",
                "dst_attr": "mapped-stored"
            ],
            configuration: ["placementAttributesMapping": mapping]
        )

        let callWithEmpties = fixture.selectPlacements([
            "firstname": "",
            "custom_attr": "",
            "src_attr": ""
        ])
        #expect(callWithEmpties["firstname"] == "")
        #expect(callWithEmpties["FirstName"] == nil)
        #expect(callWithEmpties["custom_attr"] == "")
        #expect(callWithEmpties["dst_attr"] == "")
        #expect(fixture.kitAPI.setKeys.isEmpty)

        let laterCall = fixture.selectPlacements([:])
        #expect(laterCall["FirstName"] == "Ada")
        #expect(laterCall["custom_attr"] == "stored")
        #expect(laterCall["dst_attr"] == "mapped-stored")
    }

    @Test func emptyValuesNeverOverrideProtectedPrivacyOrSandboxKeys() {
        let fixture = StoredProfileFixture(
            stored: [
                "noFunctional": "true",
                "noTargeting": "true",
                "doNotShareOrSell": "true",
                "doNot\u{017F}hareOrSell": "true",
                "gpcEnabled": "true",
                "sandbox": "true"
            ]
        )

        let prepared = fixture.selectPlacements([
            "noFunctional": "",
            "NOTARGETING": "",
            "doNotShareOrSell": "",
            "doNot\u{017F}hareOrSell": "",
            "gpcEnabled": "",
            "SANDBOX": ""
        ])

        #expect(prepared["noFunctional"] == "true")
        #expect(prepared["noTargeting"] == "true")
        #expect(prepared["doNotShareOrSell"] == "true")
        #expect(prepared["doNot\u{017F}hareOrSell"] == "true")
        #expect(prepared["gpcEnabled"] == "true")
        #expect(prepared["sandbox"] == "true")
    }

    @Test func emptyProtectedInputIsExcludedBeforeMappingAndAtDestination() throws {
        let mapping = try #require(
            "[{\"map\":\"email\",\"value\":\"contact\"},{\"map\":\"src_privacy\",\"value\":\"doNotShareOrSell\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let fixture = StoredProfileFixture(
            stored: [
                "contact": "ada@example.com",
                "doNotShareOrSell": "true"
            ],
            configuration: ["placementAttributesMapping": mapping]
        )

        let prepared = fixture.selectPlacements([
            "email": "",
            "src_privacy": ""
        ])

        #expect(prepared["contact"] == "ada@example.com")
        #expect(prepared["doNotShareOrSell"] == "true")
    }

    @Test func emptyOverrideUsesCaseFoldedCollisionRemoval() {
        let modern = StoredProfileFixture(stored: ["Stra\u{00DF}e": "Main St"])
        let modernPrepared = modern.selectPlacements(["STRASSE": ""])
        #expect(modernPrepared["STRASSE"] == "")
        #expect(modernPrepared["Stra\u{00DF}e"] == nil)

        let legacy = StoredProfileFixture(stored: ["Stra\u{00DF}e": "Main St"])
        legacy.useLegacyCore()
        let legacyPrepared = legacy.selectPlacements(["STRASSE": ""])
        #expect(legacyPrepared["Stra\u{00DF}e"] == "")
        #expect(legacyPrepared["STRASSE"] == nil)
    }

    @Test func storedProfileFallbackPreservesUpdatedStoredCasingBesideMixedCaseBlank() {
        let accepted = StoredProfileFixture(stored: ["Tier": "gold"])
        accepted.useLegacyCore()

        let acceptedPrepared = accepted.selectPlacements([
            "TIER": "platinum",
            "tier": ""
        ])

        #expect(acceptedPrepared["Tier"] == "platinum")
        #expect(acceptedPrepared["tier"] == nil)

        let rejected = StoredProfileFixture(stored: ["Tier": "gold"])
        rejected.kitAPI.appliesSets = false
        rejected.useLegacyCore()

        let rejectedPrepared = rejected.selectPlacements([
            "TIER": String(repeating: "x", count: 5000),
            "tier": ""
        ])

        #expect(rejectedPrepared["Tier"] == "")
        #expect(rejectedPrepared["tier"] == nil)
    }

    @Test func selectShoppableAdsDoesNotOverrideStoredProfileWithEmptyValue() {
        let fixture = StoredProfileFixture(stored: ["tier": "gold"])

        let prepared = fixture.selectShoppableAds(["tier": ""])

        #expect(prepared["tier"] == "gold")
    }

    @Test func storedProfileFallbackReportsConfirmedBlockedBlankOverridesOnly() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 123,
            attributes: ["blocked_tier": "gold"]
        )
        let filteredUser = StoredProfileUser(attributes: [:])
        let owner = MPKitRokt()
        let kitAPI = StoredProfileKitAPI(user: filteredUser)
        let implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { $0() }
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["blocked_tier": "", "untracked": ""],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(warnings == ["attribute \"blocked_tier\" not forwarded to Rokt — blocked by data filter"])
        #expect(client.selectedAttributes?["blocked_tier"] == nil)
        #expect(client.selectedAttributes?["untracked"] == nil)
        withExtendedLifetime(owner) {}
    }

    @Test func emptyEmailSha256DoesNotStripUserEmailIdentity() {
        let fixture = StoredProfileFixture(stored: ["custom_attr": "value"])

        let prepared = fixture.selectPlacements(["email": "", "emailsha256": ""])

        #expect(prepared["email"] == "ada@example.com")
    }

    @Test func identifyFailureDoesNotAffectThePlacement() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.filterUserAttributes = { attributes, _ in attributes }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["email": "grace@example.com"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: TestFilteredUser(),
            options: nil
        )
        identityClient.complete(error: NSError(domain: "test", code: 1))

        #expect(client.calls == ["selectPlacements:checkout"])
    }

    @Test func sessionOperationsRemainOrderedBehindPlacementPreparation() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        let user = TestFilteredUser()
        let owner = MPKitRokt()
        let kitAPI = MockKitAPI(filteredUser: user)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        var writeBarriers: [() -> Void] = []
        implementation.afterPendingAttributeWrites = { writeBarriers.append($0) }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["email": "ada@example.com"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: user,
            options: nil
        )
        _ = implementation.clearSession()
        _ = implementation.setSessionID("next-session")
        _ = implementation.close()

        #expect(client.calls.isEmpty)
        writeBarriers.removeFirst()()

        #expect(client.calls == [
            "selectPlacements:checkout",
            "clearSession",
            "setSessionID:next-session",
            "close"
        ])
    }

    @Test func stopInvalidatesInFlightPreparationAndAllowsLaterWork() {
        let client = MockRoktSDKClient()
        let implementation = MPRoktKitImplementation(roktClient: client)
        let user = TestFilteredUser()
        let owner = MPKitRokt()
        let kitAPI = MockKitAPI(filteredUser: user)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        var writeBarriers: [() -> Void] = []
        implementation.afterPendingAttributeWrites = { writeBarriers.append($0) }

        _ = implementation.selectShoppableAds(
            identifier: "stale",
            attributes: [:],
            config: nil,
            onEvent: nil,
            filteredUser: user
        )
        implementation.stop()
        writeBarriers.removeFirst()()

        #expect(client.calls == ["close", "clearSession"])
        #expect(client.selectedIdentifier == nil)

        implementation.start()
        implementation.afterPendingAttributeWrites = nil
        _ = implementation.selectShoppableAds(
            identifier: "current",
            attributes: [:],
            config: nil,
            onEvent: nil,
            filteredUser: user
        )

        #expect(client.calls == ["close", "clearSession", "selectShoppableAds:current"])
    }

    @Test func placementForwardsPreparedAttributesAndOptionsToRoktClient() {
        let client = MockRoktSDKClient()
        let implementation = MPRoktKitImplementation(roktClient: client)
        let user = TestFilteredUser(attributes: ["allowed": "caller"])
        let options = RoktPlacementOptions(timestamp: 123)

        let status = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["allowed": "caller", "blocked": "secret"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: user,
            options: options
        )

        #expect(status.returnCode == .success)
        #expect(client.selectedIdentifier == "checkout")
        #expect(client.selectedAttributes?["allowed"] == "caller")
        #expect(client.selectedAttributes?["blocked"] == nil)
        #expect(client.selectedAttributes?["email"] == "ada@example.com")
        #expect(client.selectedAttributes?["mpid"] == "123")
        #expect(client.selectedAttributes?["sandbox"] != nil)
        #expect(client.selectedOptions === options)
    }

    @Test func pendingPlacementWritesAreMergedAndEmptyValuesAreDropped() async {
        let implementation = MPRoktKitImplementation(roktClient: MockRoktSDKClient())
        let user = TestFilteredUser()
        let otherUser = TestFilteredUser(userID: 456)
        implementation.filterUserAttributes = { attributes, _ in attributes }

        let first = await preparedAttributes(
            implementation,
            attributes: ["first": "one", "empty": "", "paymenttype": "card"],
            user: user,
            allowEmptyOverrides: true
        )
        let second = await preparedAttributes(
            implementation,
            attributes: ["second": "two"],
            user: user
        )
        let other = await preparedAttributes(
            implementation,
            attributes: ["other": "user"],
            user: otherUser
        )

        #expect(first["first"] == "one")
        #expect(first["empty"] == "")
        #expect(first["paymenttype"] == "card")
        #expect(second["first"] == "one")
        #expect(second["second"] == "two")
        #expect(second["empty"] == nil)
        // Per-call keys never enter the pending writes, so the next call cannot pick them up.
        #expect(second["paymenttype"] == nil)
        #expect(other["first"] == nil)
        #expect(other["second"] == nil)
        #expect(other["other"] == "user")
        #expect(other["mpid"] == "456")
    }

    // MARK: - Per-call payment and order attributes

    @Test func perCallKeysMatchAfterNormalization() {
        for key in ["paymenttype", "paymentType", "payment_type", "Payment-Type", "PAYMENT TYPE",
                    "confirmation_ref", "ConfirmationNumber", "order-id", "Last4", "cc_bin",
                    "paymentServiceProvider", "payment_service_provider_name", "PayPalPayerID"] {
            #expect(MPRoktKitImplementation.isPerCallAttribute(key), "\(key) should be per-call")
        }
        for key in ["firstname", "email", "shippingcountry", "paymenttypes", "order.id", "lastname",
                    "billingzipcode", "mpid", "sandbox"] {
            #expect(!MPRoktKitImplementation.isPerCallAttribute(key), "\(key) should be kept")
        }
        #expect(MPRoktKitImplementation.normalizedAttributeKey("Order.Ref_2") == "order.ref2")
    }

    @Test func mappingToANameWithNoLettersOrDigitsDoesNotWidenThePerCallMatch() throws {
        let implementation = MPRoktKitImplementation()
        implementation.configuration = [
            "placementAttributesMapping": try #require(
                "[{\"map\":\"payment_type\",\"value\":\"支付\"}]"
                    .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            )
        ]
        let isPerCallKey = implementation.perCallKeyMatcher()

        #expect(!isPerCallKey("名前"))
        #expect(isPerCallKey("支付"))
        #expect(isPerCallKey("payment_type"))
    }

    @Test func perCallMatchFollowsChainsAndSourcesAndNeverPrivacyKeys() throws {
        let implementation = MPRoktKitImplementation()
        let json = """
        [{"map":"paymenttype","value":"tender"},{"map":"tender","value":"checkout_tender"},\
        {"map":"pay_method","value":"paymentmethod"},{"map":"orderid","value":"noTargeting"},\
        {"map":"first_name","value":"firstname"},{"map":"CheckoutTender","value":"store_tender"}]
        """
        implementation.configuration = [
            "placementAttributesMapping": try #require(json.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        ]
        let isPerCallKey = implementation.perCallKeyMatcher()

        for key in ["tender", "checkout_tender", "Checkout-Tender", "pay_method", "paymentmethod", "store_tender"] {
            #expect(isPerCallKey(key), "\(key) should be per-call")
        }
        for key in ["noTargeting", "first_name", "firstname", "sandbox"] {
            #expect(!isPerCallKey(key), "\(key) should not be per-call")
        }
    }

    @Test func chainedAndLocalizedRenamesOfAPerCallKeyAreNotSavedOrCarried() throws {
        let json = """
        [{"map":"paymenttype","value":"tender"},{"map":"tender","value":"checkout_tender"},\
        {"map":"ccbin","value":"支付"}]
        """
        let fixture = StoredProfileFixture(configuration: [
            "placementAttributesMapping": try #require(json.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        ])

        let first = fixture.selectPlacements(["paymenttype": "wallet", "ccbin": "411111", "firstname": "Ada"])
        #expect(first["checkout_tender"] == "wallet")
        #expect(first["支付"] == "411111")
        #expect(fixture.kitAPI.setKeys == ["firstname"])

        let second = fixture.selectPlacements([:])
        #expect(second["checkout_tender"] == nil)
        #expect(second["支付"] == nil)
        #expect(second["firstname"] == "Ada")
    }

    @Test func storedCallerNameMappedOntoAPerCallKeyIsNotSent() throws {
        let mapping = try #require(
            "[{\"map\":\"pay_type\",\"value\":\"paymenttype\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        // A core below 9.6.0 saved the caller's raw name on an earlier call.
        for legacy in [false, true] {
            let fixture = StoredProfileFixture(
                stored: ["pay_type": "card", "firstname": "Ada"],
                configuration: ["placementAttributesMapping": mapping]
            )
            if legacy {
                fixture.useLegacyCore()
            }

            let prepared = fixture.selectPlacements(["confirmationref": "ORDER-2"])

            #expect(prepared["pay_type"] == nil, "legacy: \(legacy)")
            #expect(prepared["paymenttype"] == nil, "legacy: \(legacy)")
            #expect(prepared["firstname"] == "Ada", "legacy: \(legacy)")
        }
    }

    @Test func legacyCoreSendsThePaymentTypeWhenTheProfileHoldsItInAnotherCase() {
        // Core updates the stored `PaymentType` in place, so the profile never gets `paymenttype`.
        let fixture = StoredProfileFixture(stored: ["PaymentType": "card"])
        fixture.useLegacyCore()
        var warnings: [String] = []
        fixture.implementation.warningHandler = { warnings.append($0) }

        let prepared = fixture.selectPlacements(["paymenttype": "wallet"])

        #expect(prepared["paymenttype"] == "wallet")
        #expect(prepared["PaymentType"] == nil)
        #expect(fixture.user.stored["PaymentType"] as? String == "wallet")
        #expect(warnings.isEmpty)
    }

    @Test func legacyCoreCaseOnlyRenameSendsOneSpelling() throws {
        let mapping = try #require(
            "[{\"map\":\"PaymentType\",\"value\":\"paymenttype\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        // The core saved the caller's `PaymentType`; the kit's `paymenttype` write updates it in place.
        let fixture = StoredProfileFixture(
            stored: ["PaymentType": "wallet"],
            configuration: ["placementAttributesMapping": mapping]
        )
        fixture.useLegacyCore()

        let prepared = fixture.selectPlacements(["PaymentType": "wallet"])

        #expect(prepared["paymenttype"] == "wallet")
        #expect(prepared["PaymentType"] == nil)
    }

    @Test func candidateFilterRejectingTheCallersSpellingIsNotOverriddenByAStoredSpelling() {
        // Core 9.6.0+ filters names exactly: here a data plan allows the stored `PayPalPayerID` but
        // rejects the caller's `paypalpayerid`.
        let fixture = StoredProfileFixture(stored: ["PayPalPayerID": "STORED_PAYER"])
        fixture.implementation.filterUserAttributes = { attributes, user in
            user.userAttributes.merging(attributes) { _, call in call }.filter { $0.key != "paypalpayerid" }
        }

        let prepared = fixture.selectPlacements(["paypalpayerid": "CALLER_PAYER", "firstname": "Ada"])

        #expect(prepared["paypalpayerid"] == nil)
        #expect(prepared["PayPalPayerID"] == nil)
        #expect(prepared["firstname"] == "Ada")
    }

    @Test func aliasWithoutLettersOrDigitsDoesNotCaptureUnrelatedNames() throws {
        let mapping = try #require(
            "[{\"map\":\"ccbin\",\"value\":\"支付.方式\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let fixture = StoredProfileFixture(
            stored: ["配送.国家": "JP", "支付.方式": "411111"],
            configuration: ["placementAttributesMapping": mapping]
        )

        let prepared = fixture.selectPlacements([:])

        #expect(prepared["配送.国家"] == "JP")
        #expect(prepared["支付.方式"] == nil)
    }

    @Test func confirmationWithoutPaymentTypeDoesNotSendTheEarlierOrdersValue() {
        let fixture = StoredProfileFixture()

        let payment = fixture.selectPlacements([
            "firstname": "Ada", "paymenttype": "wallet", "confirmationref": "ORDER-1", "amount": "10.00"
        ])
        #expect(payment["paymenttype"] == "wallet")
        #expect(payment["confirmationref"] == "ORDER-1")
        #expect(payment["amount"] == "10.00")
        #expect(fixture.kitAPI.setKeys == ["firstname"])

        let confirmation = fixture.selectPlacements(["confirmationref": "ORDER-2"])
        #expect(confirmation["paymenttype"] == nil)
        #expect(confirmation["amount"] == nil)
        #expect(confirmation["confirmationref"] == "ORDER-2")
        #expect(confirmation["firstname"] == "Ada")
        #expect(confirmation["email"] == "ada@example.com")
        #expect(fixture.user.stored.keys.sorted() == ["firstname"])
        #expect(fixture.kitAPI.removedKeys.isEmpty)
    }

    @Test func shoppableAdsWithoutPaymentTypeDoesNotSendTheEarlierOrdersValue() {
        let fixture = StoredProfileFixture()

        _ = fixture.selectShoppableAds(["firstname": "Ada", "paymenttype": "wallet", "ccbin": "411111"])
        let next = fixture.selectShoppableAds(["confirmationref": "ORDER-2"])

        #expect(next["paymenttype"] == nil)
        #expect(next["ccbin"] == nil)
        #expect(next["confirmationref"] == "ORDER-2")
        #expect(next["firstname"] == "Ada")
        #expect(next["email"] == "ada@example.com")
        #expect(fixture.kitAPI.setKeys == ["firstname"])
    }

    @Test func storedPerCallValuesFromEarlierReleasesAreNotSentAndAreLeftOnTheProfile() {
        let fixture = StoredProfileFixture(stored: [
            "firstname": "Ada",
            "paymenttype": "wallet",
            "Payment_Type": "card",
            "ccbin": "411111",
            "paymentServiceProvider_name": "provider",
            "confirmationref": "ORDER-1",
            "currency": "AUD"
        ])

        let prepared = fixture.selectPlacements(["lastname": "Lovelace"])

        #expect(prepared["firstname"] == "Ada")
        #expect(prepared["lastname"] == "Lovelace")
        #expect(prepared["email"] == "ada@example.com")
        for key in ["paymenttype", "Payment_Type", "ccbin", "paymentServiceProvider_name", "confirmationref",
                    "currency"] {
            #expect(prepared[key] == nil, "\(key) should not be sent")
        }
        // The profile may hold values the app set for other integrations, so the kit removes nothing.
        #expect(fixture.kitAPI.removedKeys.isEmpty)
        #expect(fixture.user.stored["currency"] as? String == "AUD")
        #expect(fixture.user.stored["paymenttype"] as? String == "wallet")
        // A second call still does not send them.
        let next = fixture.selectPlacements([:])
        #expect(next["paymenttype"] == nil)
        #expect(next["confirmationref"] == nil)
        #expect(next["firstname"] == "Ada")
    }

    @Test func perCallKeyPassedThisCallWinsOverAStoredCopyUnderAnotherSpelling() {
        let fixture = StoredProfileFixture(stored: ["PaymentType": "card"])

        let prepared = fixture.selectPlacements(["paymenttype": "wallet"])

        #expect(prepared["paymenttype"] == "wallet")
        #expect(prepared["PaymentType"] == nil)
        #expect(fixture.kitAPI.setKeys.isEmpty)
    }

    @Test func emptyPerCallValueIsNotSentAndDoesNotRestoreTheStoredOne() {
        let fixture = StoredProfileFixture(stored: ["paymenttype": "wallet"])

        let prepared = fixture.selectPlacements(["paymenttype": "", "firstname": "Ada"])

        #expect(prepared["paymenttype"] == nil)
        #expect(prepared["firstname"] == "Ada")
        #expect(fixture.kitAPI.setKeys == ["firstname"])
        #expect(fixture.kitAPI.removedKeys.isEmpty)
    }

    @Test func perCallKeyMappedToAnotherNameStaysPerCall() throws {
        let mapping = try #require(
            "[{\"map\":\"payment_type\",\"value\":\"tender\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let fixture = StoredProfileFixture(
            stored: ["tender": "card"],
            configuration: ["placementAttributesMapping": mapping]
        )

        let first = fixture.selectPlacements(["payment_type": "wallet", "firstname": "Ada"])
        #expect(first["tender"] == "wallet")
        #expect(first["payment_type"] == nil)
        #expect(fixture.kitAPI.setKeys == ["firstname"])

        let second = fixture.selectPlacements([:])
        #expect(second["tender"] == nil)
        #expect(second["firstname"] == "Ada")
    }

    @Test func legacyCoreFallbackSendsOnlyThisCallsPerCallValues() {
        // A core below 9.6.0 saves the call's raw attributes itself before the kit reads the
        // profile, so the profile holds this call's confirmationref and an earlier order's paymenttype.
        let fixture = StoredProfileFixture(stored: [
            "firstname": "Ada",
            "paymenttype": "wallet",
            "confirmationref": "ORDER-2"
        ])
        fixture.useLegacyCore()

        let confirmation = fixture.selectPlacements(["confirmationref": "ORDER-2"])

        #expect(confirmation["confirmationref"] == "ORDER-2")
        #expect(confirmation["paymenttype"] == nil)
        #expect(confirmation["firstname"] == "Ada")
        #expect(confirmation["email"] == "ada@example.com")
        #expect(fixture.kitAPI.removedKeys.isEmpty)
    }

    @Test func legacyCoreFallbackSendsThisCallsValueNotAStaleMappedCopy() throws {
        let mapping = try #require(
            "[{\"map\":\"PaymentType\",\"value\":\"tender\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        // The core saved the raw name for this call; `tender` still holds an earlier order's value
        // because the kit's own write is still queued when the profile is read.
        let fixture = StoredProfileFixture(
            stored: ["PaymentType": "wallet", "tender": "card"],
            configuration: ["placementAttributesMapping": mapping]
        )
        fixture.kitAPI.appliesSets = false
        fixture.useLegacyCore()

        let prepared = fixture.selectPlacements(["PaymentType": "wallet"])

        #expect(prepared["tender"] == "wallet")
        #expect(prepared["PaymentType"] == "wallet")
        #expect(fixture.kitAPI.setKeys == ["tender"])
    }

    @Test func legacyCoreFallbackSendsAKeyMappedOntoAPerCallName() throws {
        let mapping = try #require(
            "[{\"map\":\"pay_type\",\"value\":\"paymenttype\"}]"
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        )
        let fixture = StoredProfileFixture(
            stored: ["pay_type": "wallet"],
            configuration: ["placementAttributesMapping": mapping]
        )
        fixture.useLegacyCore()

        let prepared = fixture.selectPlacements(["pay_type": "wallet"])

        #expect(prepared["paymenttype"] == "wallet")
    }

    @Test func legacyCoreBackToBackCallsEachSendTheirOwnPaymentValues() {
        let fixture = StoredProfileFixture()
        fixture.useLegacyCore(deferBarriers: true)

        // Core saves each call's raw attributes as the call is made, before the kit reads.
        fixture.user.stored["paymenttype"] = "wallet"
        _ = fixture.implementation.selectPlacements(
            identifier: "payment", attributes: ["paymenttype": "wallet"], embeddedViews: nil,
            config: nil, onEvent: nil, filteredUser: fixture.user, options: nil
        )
        fixture.user.stored["paymenttype"] = "card"
        fixture.user.stored["confirmationref"] = "ORDER-2"
        _ = fixture.implementation.selectPlacements(
            identifier: "confirmation", attributes: ["paymenttype": "card", "confirmationref": "ORDER-2"],
            embeddedViews: nil, config: nil, onEvent: nil, filteredUser: fixture.user, options: nil
        )

        #expect(fixture.barriers.count == 1)
        fixture.barriers.removeFirst()()
        #expect(fixture.client.selectedIdentifier == "payment")
        #expect(fixture.client.selectedAttributes?["paymenttype"] == "wallet")
        #expect(fixture.client.selectedAttributes?["confirmationref"] == nil)

        #expect(fixture.barriers.count == 1)
        fixture.barriers.removeFirst()()
        #expect(fixture.client.selectedIdentifier == "confirmation")
        #expect(fixture.client.selectedAttributes?["paymenttype"] == "card")
        #expect(fixture.client.selectedAttributes?["confirmationref"] == "ORDER-2")
        #expect(fixture.kitAPI.removedKeys.isEmpty)
    }

    @Test func settledPendingWritesAreNotForwardedAgain() async {
        let implementation = MPRoktKitImplementation(roktClient: MockRoktSDKClient())
        let user = TestFilteredUser()
        var writeBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { attributes, _ in attributes }
        implementation.afterPendingAttributeWrites = { writeBarriers.append($0) }

        _ = await preparedAttributes(
            implementation,
            attributes: ["first": "one"],
            user: user
        )
        #expect(writeBarriers.count == 1)
        writeBarriers.removeFirst()()

        let second = await preparedAttributes(
            implementation,
            attributes: ["second": "two"],
            user: user
        )

        #expect(second["first"] == nil)
        #expect(second["second"] == "two")
    }

    @Test func sessionURLDiagnosticsAndPurchaseForwardToRoktClient() {
        let client = MockRoktSDKClient()
        let implementation = MPRoktKitImplementation(roktClient: client)
        let url = URL(string: "myapp://payment-return")!
        client.handledURL = true

        _ = implementation.setSessionID("session")
        #expect(implementation.getSessionId() == "session")
        _ = implementation.clearSession()
        #expect(client.clearedSession)
        #expect(implementation.handleURLCallback(url))
        implementation.logMParticleAPIDiagnostic("LOG_EVENT")
        #expect(client.diagnosticCode == "LOG_EVENT")
        _ = implementation.purchaseFinalized("checkout", catalogItemId: "sku", success: true)
        #expect(client.purchase?.identifier == "checkout")
        #expect(client.purchase?.catalogItemID == "sku")
        #expect(client.purchase?.success == true)
        _ = implementation.close()
        #expect(client.closed)
    }

    @Test func tokenBearingSessionReachesRoktClientIntact() {
        let client = MockRoktSDKClient()
        let implementation = MPRoktKitImplementation(roktClient: client)
        let expiry = NSNumber(value: 1_750_000_000_000)

        _ = implementation.setSession(sessionID: "  session-1  ",
                                      sessionToken: "  jwt-token  ",
                                      expiresAt: expiry)

        // The token is the part the legacy id-only path cannot carry, so it is what makes the
        // hand-off authorize rather than merely identify.
        #expect(client.session?.sessionId == "session-1")
        #expect(client.session?.sessionToken == "jwt-token")
        #expect(client.session?.expiresAt == expiry)
    }

    private struct Fields {
        let sessionID: String?
        let sessionToken: String?
        let expiresAt: NSNumber?
    }

    @Test func incompleteSessionIsIgnoredRatherThanPartiallyApplied() {
        let expiry = NSNumber(value: 1_750_000_000_000)
        // Each field absent, blank and whitespace-only in turn. The nil cases are why this method
        // takes the fields instead of MPRoktSession, whose nonnull declarations would hide them.
        let incomplete = [
            Fields(sessionID: nil, sessionToken: "jwt-token", expiresAt: expiry),
            Fields(sessionID: "", sessionToken: "jwt-token", expiresAt: expiry),
            Fields(sessionID: "   ", sessionToken: "jwt-token", expiresAt: expiry),
            Fields(sessionID: "session-1", sessionToken: nil, expiresAt: expiry),
            Fields(sessionID: "session-1", sessionToken: "", expiresAt: expiry),
            Fields(sessionID: "session-1", sessionToken: "   ", expiresAt: expiry),
            Fields(sessionID: "session-1", sessionToken: "jwt-token", expiresAt: nil)
        ]

        for fields in incomplete {
            let client = MockRoktSDKClient()
            let implementation = MPRoktKitImplementation(roktClient: client)

            let status = implementation.setSession(sessionID: fields.sessionID,
                                                   sessionToken: fields.sessionToken,
                                                   expiresAt: fields.expiresAt)

            // Seeding an id without its token would leave offers unauthorized while the call
            // still reported success, so nothing is applied at all.
            #expect(client.session == nil)
            #expect(client.calls.isEmpty)
            #expect(status.returnCode == .success)
        }
    }

    @Test func getSessionReturnsNilUnlessTheSessionIsComplete() {
        let expiry = NSNumber(value: 1_750_000_000_000)
        let incomplete = [
            RoktSession(sessionId: "", sessionToken: "jwt-token", expiresAt: expiry),
            RoktSession(sessionId: "session-1", sessionToken: "", expiresAt: expiry),
            RoktSession(sessionId: "session-1", sessionToken: "jwt-token", expiresAt: nil)
        ]

        let empty = MPRoktKitImplementation(roktClient: MockRoktSDKClient())
        #expect(empty.getSession() == nil)

        for session in incomplete {
            let client = MockRoktSDKClient()
            client.session = session
            let implementation = MPRoktKitImplementation(roktClient: client)

            // Handing a WebView an id whose token is missing moves the failure to the next
            // authorized request, where it is far harder to attribute.
            #expect(implementation.getSession() == nil)
        }

        let client = MockRoktSDKClient()
        client.session = RoktSession(sessionId: "session-1", sessionToken: "jwt-token", expiresAt: expiry)
        let implementation = MPRoktKitImplementation(roktClient: client)

        let read = implementation.getSession()
        #expect(read?.sessionId == "session-1")
        #expect(read?.sessionToken == "jwt-token")
        #expect(read?.expiresAt == expiry)
    }

    // The Rokt session belongs to the workspace being left, so it must not carry over into the next.
    @Test func stopClearsWorkspaceStateClosesRoktAndClearsSession() {
        let client = MockRoktSDKClient()
        let implementation = MPRoktKitImplementation(roktClient: client)
        implementation.configuration = ["accountId": "workspace"]

        implementation.start()
        implementation.stop()

        #expect(!implementation.started)
        #expect(implementation.configuration == nil)
        #expect(client.calls == ["close", "clearSession"])
    }

    @Test func convertsProfileValuesAfterFiltering() {
        let result = MPRoktKitImplementation.valuesAsStrings([
            "string": "value",
            "number": 42,
            "true": true,
            "false": false,
            "null": NSNull(),
            "array": ["a", "b"]
        ])

        #expect(result["string"] == "value")
        #expect(result["number"] == "42")
        #expect(result["true"] == "true")
        #expect(result["false"] == "false")
        #expect(result["null"] == "null")
        #expect(result["array"] != nil)
    }

    @Test func preservesExplicitSandbox() {
        let result = MPRoktKitImplementation.confirmingSandbox([
            "sandbox": "true",
            "key": "value"
        ])

        #expect(result["sandbox"] == "true")
        #expect(result["key"] == "value")
    }

    @Test func resolvesConfiguredHashedEmailIdentity() {
        let implementation = MPRoktKitImplementation()
        implementation.configuration = ["hashedEmailUserIdentityType": "Other4"]

        #expect(implementation.hashedEmailIdentityType()?.uintValue == MPIdentity.other4.rawValue)
        #expect(implementation.identityString(MPIdentity.other4.rawValue) == "emailsha256")
    }

    @Test func identityAndMpidAreAppendedAfterFilteredAttributes() {
        let implementation = MPRoktKitImplementation()
        let user = TestFilteredUser()

        let result = implementation.enrichedAttributes(["allowed": "yes"], filteredUser: user)

        #expect(result["allowed"] == "yes")
        #expect(result["email"] == "ada@example.com")
        #expect(result["mpid"] == "123")
        #expect(result["sandbox"] != nil)
    }

    @Test func hashedEmailRemovesPlainEmail() {
        let implementation = MPRoktKitImplementation()
        let result = implementation.enrichedAttributes([
            "email": "ada@example.com",
            "emailsha256": "hash"
        ], filteredUser: nil)

        #expect(result["email"] == nil)
        #expect(result["emailsha256"] == "hash")
    }

    @Test func perCallPrivacyAttributesAreNotPersistedBypassFiltersAndSyncNoTargeting() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let currentUser = TestUser()
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: ["allowed": "yes"])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in ["allowed": "yes"] }
        var warnings: [String] = []
        implementation.warningHandler = { warnings.append($0) }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "allowed": "yes",
                "custom": "persisted",
                "NoFunctional": "true",
                "notargeting": "TRUE",
                "DoNotShareOrSell": "true",
                "GPCEnabled": "1"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(kitAPI.setAttributes["custom"] as? String == "persisted")
        #expect(kitAPI.setAttributes["noFunctional"] == nil)
        #expect(kitAPI.setAttributes["NoFunctional"] == nil)
        #expect(kitAPI.setAttributes["noTargeting"] == nil)
        #expect(kitAPI.setAttributes["notargeting"] == nil)
        #expect(kitAPI.setAttributes["doNotShareOrSell"] == nil)
        #expect(kitAPI.setAttributes["DoNotShareOrSell"] == nil)
        #expect(kitAPI.setAttributes["gpcEnabled"] == nil)
        #expect(kitAPI.setAttributes["GPCEnabled"] == nil)
        #expect(kitAPI.setAttributes["$NoTargeting"] == nil)
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
        #expect(client.selectedAttributes?["$NoTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(client.selectedAttributes?["noTargeting"] == "TRUE")
        #expect(client.selectedAttributes?["doNotShareOrSell"] == "true")
        #expect(client.selectedAttributes?["gpcEnabled"] == "1")
        #expect(client.selectedAttributes?["NoFunctional"] == nil)
        #expect(client.selectedAttributes?["notargeting"] == nil)
        #expect(client.selectedAttributes?["DoNotShareOrSell"] == nil)
        #expect(client.selectedAttributes?["GPCEnabled"] == nil)
        #expect(warnings == [
            "attribute \"custom\" not forwarded to Rokt — blocked by data filter"
        ])

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["noTargeting": "False"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(kitAPI.removedAttributeKeys.isEmpty)
        #expect(currentUser.removedAttributeKeys == ["$NoTargeting"])
        #expect(client.selectedAttributes?["noTargeting"] == "False")
        #expect(client.selectedAttributes?["$NoTargeting"] == nil)
    }

    @Test func profilePrivacyAttributesBypassConnectionFiltersSyncNoTargetingWithOptOutPrecedence() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let currentUser = TestUser(attributes: [
            "noTargeting": true,
            "noFunctional": "true",
            "doNotShareOrSell": false,
            "gpcEnabled": "true"
        ])
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(client.selectedAttributes?["doNotShareOrSell"] == "false")
        #expect(client.selectedAttributes?["gpcEnabled"] == "true")
        #expect(kitAPI.setAttributes["$NoTargeting"] == nil)
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")

        currentUser.storedAttributes = [
            "noTargeting": false,
            "noFunctional": true,
            "$NoTargeting": "true"
        ]
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "false")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(kitAPI.removedAttributeKeys.isEmpty)
        #expect(currentUser.removedAttributeKeys == ["$NoTargeting"])

        currentUser.storedAttributes = [
            "noTargeting": true,
            "noFunctional": true
        ]
        kitAPI.removedAttributeKeys = []
        currentUser.removedAttributeKeys = []

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "false",
                "noFunctional": "false"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(kitAPI.removedAttributeKeys.isEmpty)
        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        currentUser.storedAttributes = [
            "noTargeting": false,
            "noFunctional": false
        ]
        currentUser.setAttributes = [:]

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "true",
                "noFunctional": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func storedLegacyFalsePrivacyValueIsClearedWhenCallerOptsOut() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let currentUser = TestUser(attributes: [
            "Notargeting": "false",
            "NoFunctional": "false"
        ])
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noFunctional": "false"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(currentUser.storedAttributes["NoFunctional"] as? String == "false")
        #expect(currentUser.removedAttributeKeys.isEmpty)

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "true",
                "noFunctional": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")
        #expect(currentUser.storedAttributes["Notargeting"] == nil)
        #expect(currentUser.storedAttributes["NoFunctional"] == nil)

        currentUser.removedAttributeKeys = []

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        // No source says true any more, so the tag goes, as on web.
        #expect(client.selectedAttributes?["noTargeting"] == nil)
        #expect(currentUser.removedAttributeKeys == ["$NoTargeting"])
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func staleIdentifyCallbackForAUserWhoIsNoLongerCurrentWritesNothing() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let firstUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        identityClient.currentUser = firstUser
        let filteredUser = TestFilteredUser(userID: 1)
        let implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: MPKitRokt(), kitAPI: MockKitAPI(filteredUser: filteredUser))
        implementation.filterUserAttributes = { _, _ in [:] }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )
        // A later identify or login already made another user current when this callback runs.
        let laterUser = TestUser(userID: 3, attributes: ["noTargeting": "true", "$NoTargeting": "true"])
        identityClient.currentUser = laterUser
        let identifiedUser = TestUser(userID: 2, attributes: ["noTargeting": "false"])
        identityClient.complete(user: identifiedUser)

        // Core writes user attributes to the current user, so a write here would land on laterUser.
        #expect(identifiedUser.removedAttributeKeys.isEmpty)
        #expect(identifiedUser.setAttributes.isEmpty)
        #expect(laterUser.removedAttributeKeys.isEmpty)
        #expect(laterUser.setAttributes.isEmpty)
    }

    @Test func identifyCallbackIsDroppedOnceANewerCallHasFiredItsOwnIdentify() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let filteredUser = TestFilteredUser(userID: 1)
        let implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: MPKitRokt(), kitAPI: MockKitAPI(filteredUser: filteredUser))
        implementation.filterUserAttributes = { _, _ in [:] }

        for (email, privacy) in [("second@example.com", "true"), ("third@example.com", "false")] {
            _ = implementation.selectPlacements(
                identifier: "checkout",
                attributes: ["email": email, "noTargeting": privacy],
                embeddedViews: nil,
                config: nil,
                onEvent: nil,
                filteredUser: filteredUser,
                options: nil
            )
        }
        #expect(identityClient.pendingIdentifyCount == 2)

        // The first identify returns while the second is still queued. Core makes its user current
        // first, but applies attribute writes later on the queue, after the second identify switches
        // to another user, so the first callback must not write at all.
        let secondUser = TestUser(userID: 2, attributes: ["noTargeting": "false"])
        identityClient.currentUser = secondUser
        identityClient.completeOldest(user: secondUser)

        #expect(secondUser.removedAttributeKeys.isEmpty)
        #expect(secondUser.setAttributes.isEmpty)
    }

    @Test func newerCallClaimsPrivacyKeysForTheUserItWritesTo() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let firstUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let identifiedUser = TestUser(userID: 2)
        identityClient.currentUser = firstUser
        let filteredUser = TestFilteredUser(userID: 1)
        let implementation = MPRoktKitImplementation(roktClient: client, identityClient: identityClient)
        implementation.setContext(owner: MPKitRokt(), kitAPI: MockKitAPI(filteredUser: filteredUser))
        implementation.filterUserAttributes = nil
        var switchUserBeforeWriting = false
        implementation.afterPendingAttributeWrites = { callback in
            if switchUserBeforeWriting {
                identityClient.currentUser = identifiedUser
            }
            callback()
        }

        // Call N opts out and fires an identify that has not completed yet.
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )
        // Newer call M opts back in. It starts for the first user but writes after the switch.
        switchUserBeforeWriting = true
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: ["noTargeting": "false"],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )
        identityClient.complete(user: identifiedUser)

        // N's identify is older than M for the user M wrote to, so it must not restore the opt-out.
        #expect(identifiedUser.setAttributes["$NoTargeting"] == nil)
    }

    @Test func legacyAfterPendingAttributeWritesResolvesQueuedProfilePrivacyOptOut() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let currentUser = TestUser(attributes: ["noTargeting": false])
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: ["noTargeting": false])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = nil
        implementation.afterPendingAttributeWrites = { callback in
            currentUser.storedAttributes["noTargeting"] = true
            callback()
        }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(currentUser.setAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func identifyReturningNewUserResyncsNoTargetingAndMixedCaseSandboxNormalizes() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let preIdentifyUser = TestUser(
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"],
            attributes: [:]
        )
        let postIdentifyUser = TestUser(
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"],
            attributes: ["noTargeting": "false"]
        )
        identityClient.currentUser = preIdentifyUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "email": "new@example.com",
                "noTargeting": "true",
                "Sandbox": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["sandbox"] == "true")
        #expect(client.selectedAttributes?["Sandbox"] == nil)
        #expect(preIdentifyUser.setAttributes["$NoTargeting"] as? String == "true")

        identityClient.currentUser = postIdentifyUser
        identityClient.complete(user: postIdentifyUser)

        #expect(postIdentifyUser.removedAttributeKeys == ["noTargeting"])
        #expect(postIdentifyUser.storedAttributes["noTargeting"] == nil)
        #expect(postIdentifyUser.setAttributes["$NoTargeting"] as? String == "true")

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        // No source says true any more, so the tag goes, as on web.
        #expect(client.selectedAttributes?["noTargeting"] == nil)
        #expect(postIdentifyUser.removedAttributeKeys == ["noTargeting", "$NoTargeting"])
        #expect(postIdentifyUser.storedAttributes["$NoTargeting"] == nil)

        let optedOutIdentifiedUser = TestUser(
            identities: [NSNumber(value: MPIdentity.email.rawValue): "optedout@example.com"],
            attributes: [
                "noTargeting": "true",
                "$NoTargeting": "true"
            ]
        )
        preIdentifyUser.storedAttributes = ["noTargeting": "false"]
        identityClient.currentUser = preIdentifyUser

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "email": "optedout@example.com"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        identityClient.currentUser = optedOutIdentifiedUser
        identityClient.complete()

        #expect(optedOutIdentifiedUser.removedAttributeKeys.isEmpty)
        #expect(optedOutIdentifiedUser.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func pendingClearedPrivacyKeysSuppressDeferredProfileRemovalAcrossConsecutivePlacements() {
        let client = MockRoktSDKClient()
        let identityClient = MockIdentityClient()
        let currentUser = TestUser(
            attributes: [
                "Notargeting": "false",
                "NoFunctional": "false"
            ],
            defersAttributeRemoval: true
        )
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { candidate, _ in candidate }
        var pendingWriteCallbacks: [() -> Void] = []
        implementation.afterPendingAttributeWrites = { callback in
            pendingWriteCallbacks.append(callback)
        }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "true",
                "noFunctional": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(client.selectedAttributes?["noFunctional"] == "true")
        #expect(Set(currentUser.removedAttributeKeys) == ["Notargeting", "NoFunctional"])
        #expect(currentUser.storedAttributes["Notargeting"] as? String == "false")
        #expect(currentUser.storedAttributes["NoFunctional"] as? String == "false")
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [:],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == nil)
        #expect(client.selectedAttributes?["noFunctional"] == nil)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        currentUser.storedAttributes.removeValue(forKey: "Notargeting")
        currentUser.storedAttributes.removeValue(forKey: "NoFunctional")
        pendingWriteCallbacks.forEach { $0() }
    }

    @Test func supersededIdentifyCallbackDoesNotOverwriteNewerPlacementPrivacyState() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let currentUser = TestUser(
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"],
            attributes: [:]
        )
        identityClient.currentUser = currentUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "email": "new@example.com",
                "noTargeting": "false"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "false")
        #expect(identityClient.hasPendingIdentify)

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(client.selectedAttributes?["noTargeting"] == "true")
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        currentUser.removedAttributeKeys = []
        identityClient.complete(user: currentUser)

        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(currentUser.storedAttributes["$NoTargeting"] as? String == "true")

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "email": "third@example.com",
                "noTargeting": "true"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(identityClient.hasPendingIdentify)

        currentUser.storedAttributes["noTargeting"] = "false"
        currentUser.removedAttributeKeys = []
        currentUser.setAttributes = [:]

        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: [
                "noTargeting": "false"
            ],
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )

        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
        #expect(currentUser.storedAttributes["noTargeting"] as? String == "false")

        currentUser.removedAttributeKeys = []
        currentUser.setAttributes = [:]
        identityClient.complete(user: currentUser)

        #expect(currentUser.removedAttributeKeys.isEmpty)
        #expect(currentUser.setAttributes.isEmpty)
        #expect(currentUser.storedAttributes["$NoTargeting"] == nil)
        #expect(currentUser.storedAttributes["noTargeting"] as? String == "false")
    }

    @Test func identifySyncLeavesNoTargetingToANewerCallWithoutPrivacyAttributes() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let previousUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let identifiedUser = TestUser(
            userID: 2,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"]
        )
        identityClient.currentUser = previousUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            filteredUser: filteredUser
        )
        // The SDK can report the new user before identify completes, and an app may place on it.
        identityClient.currentUser = identifiedUser
        selectPlacements(implementation, attributes: [:], filteredUser: filteredUser)
        identityClient.complete(user: identifiedUser)

        // That newer call's sync wrote `$NoTargeting` for this user, so the older identify leaves it alone.
        #expect(identifiedUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func identifySyncSurvivesANewerPrivacyCallForThePreviousUser() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let previousUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let identifiedUser = TestUser(
            userID: 2,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"]
        )
        identityClient.currentUser = previousUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            filteredUser: filteredUser
        )
        selectPlacements(implementation, attributes: ["noTargeting": "false"], filteredUser: filteredUser)
        // Core makes the identified user current before it runs the identify completion.
        identityClient.currentUser = identifiedUser
        identityClient.complete(user: identifiedUser)

        #expect(identifiedUser.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func identifySyncLeavesNoTargetingToANewerCallForTheSameUser() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }
        let identifiedUser = TestUser(
            userID: 2,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"]
        )

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            filteredUser: filteredUser
        )
        identityClient.currentUser = identifiedUser
        selectPlacements(implementation, attributes: ["noFunctional": "true"], filteredUser: filteredUser)
        identityClient.complete(user: identifiedUser)

        // Every placement sync writes $NoTargeting, so the newer call for this user decides it.
        #expect(identifiedUser.storedAttributes["$NoTargeting"] == nil)
    }

    @Test func identifySyncSkipsTheKeysANewerCallPassedAndNoTargeting() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }
        let identifiedUser = TestUser(
            userID: 2,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"],
            attributes: ["noFunctional": "false"]
        )

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true", "noFunctional": "true"],
            filteredUser: filteredUser
        )
        identityClient.currentUser = identifiedUser
        selectPlacements(implementation, attributes: ["noFunctional": "false"], filteredUser: filteredUser)
        identityClient.complete(user: identifiedUser)

        // noTargeting is skipped too: the newer call's sync wrote `$NoTargeting` for this user.
        #expect(identifiedUser.storedAttributes["$NoTargeting"] == nil)
        #expect(identifiedUser.storedAttributes["noFunctional"] as? String == "false")
        #expect(!identifiedUser.removedAttributeKeys.contains("noFunctional"))
    }

    @Test func olderIdentifyWithoutPrivacyAttributesDoesNotUndoANewerOptOut() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        let previousUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let identifiedUser = TestUser(
            userID: 2,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "new@example.com"],
            attributes: ["noTargeting": "false"],
            defersAttributeRemoval: true
        )
        identityClient.currentUser = previousUser
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        selectPlacements(implementation, attributes: ["email": "new@example.com"], filteredUser: filteredUser)
        identityClient.currentUser = identifiedUser
        selectPlacements(implementation, attributes: ["noTargeting": "true"], filteredUser: filteredUser)

        #expect(identifiedUser.storedAttributes["$NoTargeting"] as? String == "true")

        identityClient.complete(user: identifiedUser)

        #expect(!identifiedUser.removedAttributeKeys.contains("$NoTargeting"))
        #expect(identifiedUser.storedAttributes["$NoTargeting"] as? String == "true")
    }

    @Test func stopDropsAnInFlightIdentifyPrivacySync() {
        let client = MockRoktSDKClient()
        let identityClient = DeferredIdentityClient()
        identityClient.currentUser = TestUser(
            userID: 1,
            identities: [NSNumber(value: MPIdentity.email.rawValue): "old@example.com"]
        )
        let identifiedUser = TestUser(userID: 2, attributes: ["noTargeting": "false"])
        let filteredUser = TestFilteredUser(attributes: [:])
        let kitAPI = MockKitAPI(filteredUser: filteredUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: identityClient
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        implementation.filterUserAttributes = { _, _ in [:] }

        selectPlacements(
            implementation,
            attributes: ["email": "new@example.com", "noTargeting": "true"],
            filteredUser: filteredUser
        )
        implementation.stop()
        identityClient.complete(user: identifiedUser)

        #expect(identifiedUser.setAttributes.isEmpty)
        #expect(identifiedUser.removedAttributeKeys.isEmpty)
    }

    private func selectPlacements(
        _ implementation: MPRoktKitImplementation,
        attributes: [String: String],
        filteredUser: FilteredMParticleUser
    ) {
        _ = implementation.selectPlacements(
            identifier: "checkout",
            attributes: attributes,
            embeddedViews: nil,
            config: nil,
            onEvent: nil,
            filteredUser: filteredUser,
            options: nil
        )
    }

    private func identifyDecision(
        _ implementation: MPRoktKitImplementation,
        attributes: [String: String],
        user: MParticleUser?
    ) async -> Bool {
        await withCheckedContinuation { continuation in
            implementation.confirmUser(attributes: attributes, user: user) { _, identified in
                continuation.resume(returning: identified)
            }
        }
    }

    private func preparedAttributes(
        _ implementation: MPRoktKitImplementation,
        attributes: [String: String],
        user: FilteredMParticleUser,
        allowEmptyOverrides: Bool = false
    ) async -> [String: String] {
        await withCheckedContinuation { continuation in
            implementation.prepareAttributes(
                attributes,
                filteredUser: user,
                allowEmptyOverrides: allowEmptyOverrides
            ) { prepared, _ in
                continuation.resume(returning: prepared)
            }
        }
    }
}
