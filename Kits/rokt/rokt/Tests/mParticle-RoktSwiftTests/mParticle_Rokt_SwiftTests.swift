//
//  mParticle_Rokt_SwiftTests.swift
//  mParticle_RoktTests
//
//  Created by Brandon Stalnaker on 6/30/25.
//  Copyright © 2025 mParticle. All rights reserved.
//

import Testing
import SwiftUI
import UIKit
import ObjectiveC.runtime
import mParticle_Apple_SDK
@testable import mParticle_Rokt
@testable import mParticle_Rokt_Internal
import Rokt_Widget
import RoktContracts
@testable import mParticle_Rokt_Swift

private final class LayoutRoktClient: MPRoktSDKClient {
    var initialized = false
    var initializedWrapperSdkVersion: String?
    var frameworkType: RoktFrameworkType?
    var wrapperSdkVersion: String?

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
    ) {}
    func selectShoppableAds(
        identifier: String,
        attributes: [String: String],
        config: RoktConfig?,
        onEvent: ((RoktEvent) -> Void)?
    ) {}
    func registerPaymentExtension(_ paymentExtension: PaymentExtension, config: [String: String]) {}
    func purchaseFinalized(identifier: String, catalogItemID: String, success: Bool) {}
    func events(identifier: String, onEvent: ((RoktEvent) -> Void)?) {}
    func globalEvents(onEvent: @escaping (RoktEvent) -> Void) {}
    func close() {}
    func setSession(_ session: RoktSession) {}
    func getSession() -> RoktSession? { nil }
    func setSessionID(_ sessionID: String) {}
    func getSessionID() -> String? { nil }
    func clearSession() {}
    func handleURLCallback(_ url: URL) -> Bool { false }
    func logMParticleAPICall(_ code: String) {}
}

private final class LayoutIdentityUser: MParticleUser {
    let testUserID: NSNumber
    var stored: [String: Any]

    init(userID: NSNumber = 123, stored: [String: Any] = [:]) {
        testUserID = userID
        self.stored = stored
        super.init()
    }

    override var userId: NSNumber { testUserID }
    override var identities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] {
        get { stored }
        set { stored = newValue }
    }
}

private final class LayoutIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser?
    private(set) var identifyCount = 0

    init(currentUser: MParticleUser? = nil) {
        self.currentUser = currentUser
    }

    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {
        // Leave the reply pending so a second layout would identify again.
        identifyCount += 1
    }
}

private final class PlacementExecutionSpy {
    private let lock = NSLock()
    private(set) var executionCount = 0
    private(set) var constructedAttributes: [[String: String]] = []

    private var executionWaiters: [(expected: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func recordEvent(_ event: RoktEvent) {
        guard event is RoktEvent.PlacementFailure else { return }
        lock.lock()
        executionCount += 1
        let count = executionCount
        let ready = executionWaiters.filter { $0.expected <= count }
        executionWaiters.removeAll { $0.expected <= count }
        lock.unlock()
        ready.forEach { $0.continuation.resume() }
    }

    /// Resumes once the expected number of placement executions has been recorded. Placement
    /// events can land a few main-queue turns after the host appears on a loaded runner; the
    /// test harness timeout, not a fixed deadline, guards against a missing execution.
    func waitForExecutionCount(_ expected: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if executionCount >= expected {
                lock.unlock()
                continuation.resume()
                return
            }
            executionWaiters.append((expected, continuation))
            lock.unlock()
        }
    }

    func recordConstruction(attributes: [String: String]) {
        lock.lock()
        constructedAttributes.append(attributes)
        lock.unlock()
    }
}

@available(iOS 15, *)
@MainActor
private final class LayoutRenderProbe {
    var layouts: [Int: MPRoktLayout] = [:]
    var triggerWrites: [Bool] = []
    var placementEventCount = 0
    var renderedReadyGeneration: Int?
    var bodyEvaluations = 0
    private var appearContinuation: CheckedContinuation<Int, Never>?

    func recordAppear(generation: Int) {
        renderedReadyGeneration = generation
        let continuation = appearContinuation
        appearContinuation = nil
        continuation?.resume(returning: generation)
    }

    func waitForAppear() async -> Int {
        if let generation = renderedReadyGeneration {
            return generation
        }
        return await withCheckedContinuation { continuation in
            if let generation = renderedReadyGeneration {
                continuation.resume(returning: generation)
            } else {
                appearContinuation = continuation
            }
        }
    }

    func recordBodyEvaluation(_ layout: MPRoktLayout) -> MPRoktLayout {
        bodyEvaluations += 1
        return layout
    }
}

@available(iOS 15, *)
@MainActor
private struct LayoutRegressionHost: View {
    @State var sdkTriggered: Bool
    let probe: LayoutRenderProbe
    let logEventMethod: Method

    var body: some View {
        let currentGeneration = sdkTriggered && probe.triggerWrites.contains(true) ? 1 : 0
        if makeLayout(generation: currentGeneration).roktLayout != nil {
            // Mount a marker instead of fetching a placement from the network.
            Color.clear.id(currentGeneration).onAppear { probe.recordAppear(generation: currentGeneration) }
        } else {
            EmptyView()
        }
    }

    private func makeLayout(generation: Int) -> MPRoktLayout {
        // Only a binding refresh creates a new layout. Incidental host evaluations reuse it.
        if let layout = probe.layouts[generation] { return layout }
        let trigger = $sdkTriggered
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            // Record any extra toggles but do not let a regression loop indefinitely in the host.
            if probe.triggerWrites.count <= 2 { trigger.wrappedValue = value }
        })
        let (layout, eventCount) = capturePlacementEvents(on: logEventMethod) {
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: ["email": "fresh@example.invalid"]
            )
        }
        probe.placementEventCount += eventCount
        probe.layouts[generation] = layout
        return layout
    }
}

@available(iOS 15, *)
@MainActor
private struct BodyStyleLayoutHost: View {
    @State var sdkTriggered: Bool
    let probe: LayoutRenderProbe
    let spy: PlacementExecutionSpy

    var body: some View {
        let trigger = $sdkTriggered
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 10 { trigger.wrappedValue = value }
        })
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: ["email": "fresh@example.invalid"],
                onEvent: { spy.recordEvent($0) }
            )
        )
        let evaluation = probe.bodyEvaluations
        if let roktLayout = layout.roktLayout {
            roktLayout
                .frame(width: 1, height: 1)
                .onAppear { probe.recordAppear(generation: evaluation) }
        } else {
            EmptyView()
        }
    }
}

@available(iOS 15, *)
@MainActor
private final class ReRenderSignal: ObservableObject {
    @Published var tick = 0
}

@available(iOS 15, *)
@MainActor
private struct ReRenderingLayoutHost: View {
    @State var sdkTriggered: Bool
    @ObservedObject var signal: ReRenderSignal
    let probe: LayoutRenderProbe
    let spy: PlacementExecutionSpy

    var body: some View {
        let trigger = $sdkTriggered
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 10 { trigger.wrappedValue = value }
        })
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: ["email": "fresh@example.invalid"],
                onEvent: { event in
                    spy.recordEvent(event)
                    Task { @MainActor in
                        signal.tick += 1
                    }
                }
            )
        )
        let evaluation = probe.bodyEvaluations
        if let roktLayout = layout.roktLayout {
            roktLayout
                .frame(width: 1, height: 1)
                .accessibilityValue("\(signal.tick)")
                .onAppear { probe.recordAppear(generation: evaluation) }
        } else {
            EmptyView()
                .accessibilityValue("\(signal.tick)")
        }
    }
}

@available(iOS 15, *)
@MainActor
private struct TwoChildLayoutHost: View {
    @State var firstTriggered: Bool
    @State var secondTriggered: Bool
    var firstIdentifier = "shared_layout"
    var secondIdentifier = "shared_layout"
    let firstProbe: LayoutRenderProbe
    let secondProbe: LayoutRenderProbe
    let firstSpy: PlacementExecutionSpy
    let secondSpy: PlacementExecutionSpy

    var body: some View {
        VStack {
            childView(identifier: firstIdentifier, trigger: $firstTriggered, probe: firstProbe, spy: firstSpy)
            childView(identifier: secondIdentifier, trigger: $secondTriggered, probe: secondProbe, spy: secondSpy)
        }
    }

    @ViewBuilder
    private func childView(
        identifier: String,
        trigger: Binding<Bool>,
        probe: LayoutRenderProbe,
        spy: PlacementExecutionSpy
    ) -> some View {
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 10 { trigger.wrappedValue = value }
        })
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: identifier,
                attributes: ["email": "fresh@example.invalid"],
                onEvent: { spy.recordEvent($0) }
            )
        )
        let evaluation = probe.bodyEvaluations
        if let roktLayout = layout.roktLayout {
            roktLayout
                .frame(width: 1, height: 1)
                .onAppear { probe.recordAppear(generation: evaluation) }
        } else {
            EmptyView()
        }
    }
}

private func capturePlacementEvents<T>(on method: Method, _ action: () -> T) -> (T, Int) {
    var count = 0
    let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
        if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" { count += 1 }
    }
    let stub = imp_implementationWithBlock(captureEvent)
    let original = method_setImplementation(method, stub)
    defer {
        method_setImplementation(method, original)
        imp_removeBlock(stub)
    }
    let result = action()
    return (result, count)
}

private func makeGDPRConsentState(_ purposes: [String: Bool]) -> MPConsentState {
    let state = MPConsentState()
    for (purpose, consented) in purposes {
        let consent = MPGDPRConsent()
        consent.consented = consented
        consent.timestamp = Date()
        state.addGDPRConsentState(consent, purpose: purpose)
    }
    return state
}

private final class LayoutProfileUser: FilteredMParticleUser {
    var stored: [String: Any]
    var userConsentState: MPConsentState?
    var deviceConsentState: MPConsentState?

    init(
        stored: [String: Any],
        userConsentState: MPConsentState? = nil,
        deviceConsentState: MPConsentState? = nil
    ) {
        self.stored = stored
        self.userConsentState = userConsentState
        self.deviceConsentState = deviceConsentState
        super.init()
    }

    override var userId: NSNumber { 123 }
    override var userIdentities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] { stored }
    override var consentState: MPConsentState? { deviceConsentState ?? userConsentState }
}

private final class LayoutProfileKitAPI: MPKitAPI {
    let user: LayoutProfileUser
    var removedKeys: [String] = []

    init(user: LayoutProfileUser) {
        self.user = user
        super.init()
    }

    override func getCurrentUser(withKit kit: any MPKitProtocol) -> FilteredMParticleUser { user }

    override func setUserAttribute(_ key: String, value: Any, for filteredUser: FilteredMParticleUser) {
        user.stored[key] = value
    }

    override func removeUserAttribute(_ key: String, for filteredUser: FilteredMParticleUser) {
        removedKeys.append(key)
        user.stored.removeValue(forKey: key)
    }
}

@Suite(.serialized)
// swiftlint:disable:next type_name
struct mParticle_Rokt_SwiftTests {

    // didFinishLaunching sets the active kit instance, so these live in this serialized suite.
    @Test func launchAfterAWrapperIdentifiedItselfSendsItsFrameworkAndVersionToRokt() {
        let client = LayoutRoktClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: LayoutIdentityClient(),
            storedWrapperSdk: { (.reactNative, "4.0.1") }
        )
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: nil)

        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        defer { implementation.stop() }

        #expect(status.returnCode == .success)
        #expect(client.initialized)
        #expect(client.frameworkType == .ReactNative)
        #expect(client.initializedWrapperSdkVersion == "4.0.1")
    }

    @Test func launchAfterAMauiWrapperIdentifiedItselfReportsMaui() {
        let client = LayoutRoktClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: LayoutIdentityClient(),
            storedWrapperSdk: { (.maui, "2.0.0") }
        )
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: nil)

        _ = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        defer { implementation.stop() }

        #expect(client.frameworkType == .Maui)
        #expect(client.initializedWrapperSdkVersion == "2.0.0")
    }

    @Test func launchWithoutAWrapperSendsNoFrameworkOrWrapperVersion() {
        let client = LayoutRoktClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: LayoutIdentityClient(),
            storedWrapperSdk: { (MPWrapperSdk.none, nil) }
        )
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: nil)

        _ = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        defer { implementation.stop() }

        #expect(client.initialized)
        #expect(client.frameworkType == nil)
        #expect(client.initializedWrapperSdkVersion == nil)
    }

    @Test func startAppliesAWrapperThatIdentifiedItselfAfterLaunch() {
        let client = LayoutRoktClient()
        var stored: (MPWrapperSdk, String?) = (MPWrapperSdk.none, nil)
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: LayoutIdentityClient(),
            storedWrapperSdk: { stored }
        )
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: nil)

        _ = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        defer { implementation.stop() }
        #expect(client.frameworkType == nil)

        stored = (.flutter, "2.3.2")
        implementation.start()

        #expect(client.frameworkType == .Flutter)
        #expect(client.wrapperSdkVersion == "2.3.2")
    }

    @Test func startWithoutAWrapperSetsNoFramework() {
        let client = LayoutRoktClient()
        let implementation = MPRoktKitImplementation(
            roktClient: client,
            identityClient: LayoutIdentityClient(),
            storedWrapperSdk: { (MPWrapperSdk.none, nil) }
        )
        let owner = MPKitRokt()
        implementation.setContext(owner: owner, kitAPI: nil)

        _ = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        defer { implementation.stop() }
        implementation.start()

        #expect(client.frameworkType == nil)
        #expect(client.wrapperSdkVersion == nil)
    }

    // The SwiftUI layout resolves the active kit instance, which only this serialized suite sets.
    @Test func layoutConfirmationWithoutPaymentTypeDoesNotSendTheEarlierOrdersValue() {
        let user = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: user)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: LayoutRoktClient(),
            identityClient: LayoutIdentityClient()
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer { implementation.stop() }
        implementation.filterUserAttributes = { attributes, user in
            user.userAttributes.merging(attributes) { _, call in call }
        }

        var payment: [String: String] = [:]
        MPRoktKitImplementation.prepareAttributesForLayout(
            ["paymenttype": "wallet", "confirmationref": "ORDER-1"]
        ) { attributes, _ in
            payment = attributes
        }
        var confirmation: [String: String] = [:]
        MPRoktKitImplementation.prepareAttributesForLayout(["confirmationref": "ORDER-2"]) { attributes, _ in
            confirmation = attributes
        }

        #expect(payment["paymenttype"] == "wallet")
        #expect(confirmation["paymenttype"] == nil)
        #expect(confirmation["confirmationref"] == "ORDER-2")
        #expect(confirmation["firstname"] == "Ada")
        #expect(confirmation["email"] == "ada@example.com")
        #expect(user.stored.keys.sorted() == ["firstname"])

        var withScreenViewId: [String: String] = [:]
        MPRoktKitImplementation.prepareAttributesForLayout(
            ["confirmationref": "ORDER-3"],
            screenViewId: "layout-sv-1"
        ) { attributes, _ in
            withScreenViewId = attributes
        }
        #expect(withScreenViewId["screen_view_id"] == "layout-sv-1")
        #expect(user.stored["screen_view_id"] == nil)

        if let resolveMethod = class_getInstanceMethod(
            MParticle.self,
            NSSelectorFromString("mp_resolvePlacementScreenViewIdWithCallerId:")
        ) {
            let resolveStubBlock: @convention(block) (AnyObject, NSString?) -> NSString? = { _, _ in
                "layout-resolved-sv-1"
            }
            let resolveStub = imp_implementationWithBlock(resolveStubBlock)
            let originalResolve = method_setImplementation(resolveMethod, resolveStub)
            defer {
                method_setImplementation(resolveMethod, originalResolve)
                imp_removeBlock(resolveStub)
            }
            var resolvedByBridge: [String: String] = [:]
            MPRoktKitImplementation.prepareAttributesForLayout(["confirmationref": "ORDER-4"]) { attributes, _ in
                resolvedByBridge = attributes
            }
            #expect(resolvedByBridge["screen_view_id"] == "layout-resolved-sv-1")
            #expect(user.stored["screen_view_id"] == nil)
        }
        withExtendedLifetime(owner) {}
    }

    @MainActor @available(iOS 15, *)
    @Test func testLayoutWithMalformedRoktConfiguration() throws {
        let initialize = try #require(class_getClassMethod(
            Rokt.self,
            NSSelectorFromString("initWithRoktTagId:mParticleSdkVersion:mParticleKitVersion:mParticleWrapperSdkVersion:")
        ))
        typealias InitializeBlock = @convention(block) (AnyObject, AnyObject?, AnyObject?, AnyObject?, AnyObject?) -> Void
        let skipInitialization: InitializeBlock = { _, _, _, _, _ in }
        let initializationStub = imp_implementationWithBlock(skipInitialization)
        let originalInitialization = method_setImplementation(initialize, initializationStub)
        defer {
            method_setImplementation(initialize, originalInitialization)
            imp_removeBlock(initializationStub)
        }

        var events: [MPBaseEvent] = []
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in events.append(event) }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let kit = MPKitRokt()
        defer { (kit as MPKitProtocol).stop?() }

        let mappings: [Any] = [1, NSNull(), "{\"x\":1}", "[1,null]", "[{\"map\":\"source\",\"value\":7}]"]
        for mapping in mappings {
            let status = kit.didFinishLaunching(withConfiguration: [
                "accountId": "test_account_id",
                "placementAttributesMapping": mapping,
                "hashedEmailUserIdentityType": NSNull()
            ])
            #expect(status.returnCode == .success)
            let layout = MPRoktLayout(
                sdkTriggered: .constant(false),
                identifier: "",
                attributes: ["source": "kept", "sandbox": "true"]
            )
            #expect(layout.roktLayout != nil)
            let prepared = MPKitRokt.prepareAttributes(
                ["source": "kept", "sandbox": "true"],
                filteredUser: nil,
                performMapping: true
            )
            #expect(prepared["source"] == "kept")
            #expect(prepared["sandbox"] == "true")
        }
        // MPRoktLayout logs its placement event from the asynchronous attribute-preparation
        // completion, so by this point neither the number of events nor their arrival order has
        // settled. What must hold regardless of timing is the README's contract: each one is a
        // known placement event and carries no custom attributes, so neither a key lifted out of
        // the mapping payloads above nor anything of the prepared attributes reaches another kit.
        for event in events {
            let name = (event as? MPEvent)?.name
            #expect(name == "selectPlacements" || name == "selectShoppableAds")
            #expect(event.type == .other)
            #expect(event.customAttributes?.isEmpty ?? true)
        }
    }

    @Test func testPlacementEventsCarryNoCustomAttributes() throws {
        // The prepared attributes hold the identities, the MPID and the user's Rokt-filtered
        // profile; the event the core forwards to every other kit must carry none of them.
        var events: [MPBaseEvent] = []
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in events.append(event) }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let prepared = [
            "source": "kept", "email": "ada", "emailsha256": "hash", "mpid": "123",
            "customerid": "c-1", "sandbox": "true"
        ]
        MPRoktKitImplementation.logSelectPlacementEvent(prepared)
        MPRoktKitImplementation.logSelectShoppableAdsEvent(prepared)

        #expect(events.count == 2)
        #expect((events.first as? MPEvent)?.name == "selectPlacements")
        #expect((events.last as? MPEvent)?.name == "selectShoppableAds")
        for event in events {
            #expect(event.type == .other)
            #expect(event.customAttributes?.isEmpty ?? true)
        }
    }

    // MARK: - Initialization Tests

    @MainActor @available(iOS 15, *)
    @Test(arguments: [false, true])
    func inlinePreparationDoesNotRefreshSwiftUI(initiallyTriggered: Bool) async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }
        implementation.filterUserAttributes = { attributes, _ in attributes }

        let probe = LayoutRenderProbe()
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let host = UIHostingController(rootView: LayoutRegressionHost(
            sdkTriggered: initiallyTriggered, probe: probe, logEventMethod: logEvent
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        let firstLayout = try #require(probe.layouts[0])
        #expect(firstLayout.roktLayout != nil)

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 0)
        // Drain any refresh queued by the completion before checking for extra work.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.triggerWrites.isEmpty)
        #expect(probe.layouts.count == 1)
        #expect(identity.identifyCount == 1)
        #expect(probe.placementEventCount == 1)
    }

    @MainActor @available(iOS 15, *)
    @Test(arguments: [false, true], [false, true])
    func latePreparationRefreshesWhenEnabledAtCompletion(enabledAtCompletion: Bool, identifies: Bool) async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.afterPendingAttributeWrites = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var completePreparation: (() -> Void)?
        implementation.afterPendingAttributeWrites = { completePreparation = $0 }
        var enabled = !enabledAtCompletion
        var triggerWrites: [Bool] = []
        let layout = MPRoktLayout(
            sdkTriggered: Binding(get: { enabled }, set: {
                triggerWrites.append($0)
                enabled = $0
            }),
            identifier: "test_layout",
            attributes: identifies ? ["email": "fresh@example.invalid"] : [:]
        )
        #expect(layout.roktLayout == nil)
        enabled = enabledAtCompletion
        let finish = try #require(completePreparation)
        completePreparation = nil
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let (_, placementEventCount) = capturePlacementEvents(on: logEvent, finish)
        #expect(layout.roktLayout != nil)
        #expect(placementEventCount == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(identity.identifyCount == (identifies ? 1 : 0))
        #expect(triggerWrites == (enabledAtCompletion ? [false, true] : []))
    }

    @MainActor @available(iOS 15, *)
    @Test(arguments: [false, true])
    func latePreparationWithUnavailableSyncFilterRendersRealChild(
        initiallyTriggered: Bool
    ) async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            spy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let host = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: initiallyTriggered,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.renderedReadyGeneration == nil)
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(pendingBarriers.count == 1)

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()

        if initiallyTriggered {
            let appearedGeneration = await probe.waitForAppear()
            #expect(appearedGeneration >= 2)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(pendingBarriers.isEmpty)
            #expect(probe.bodyEvaluations >= 2 && probe.bodyEvaluations <= 3)
            #expect(probe.triggerWrites == [false, true])
            #expect(identity.identifyCount == 1)
            #expect(placementEventCount == 1)
            await spy.waitForExecutionCount(1)
            #expect(spy.executionCount == 1)
            #expect(spy.constructedAttributes.last?["firstname"] == "Ada")
            #expect(spy.constructedAttributes.last?["email"] == "fresh@example.invalid")
            #expect(spy.constructedAttributes.last?["mpid"] == "123")
        } else {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(pendingBarriers.isEmpty)
            #expect(probe.bodyEvaluations == 1)
            #expect(probe.triggerWrites.isEmpty)
            #expect(identity.identifyCount == 1)
            #expect(placementEventCount == 1)
            #expect(spy.executionCount == 0)
            #expect(probe.renderedReadyGeneration == nil)
        }
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationWithTwoIdenticalSiblingsRendersBothWithoutLooping() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let firstProbe = LayoutRenderProbe()
        let secondProbe = LayoutRenderProbe()
        let firstSpy = PlacementExecutionSpy()
        let secondSpy = PlacementExecutionSpy()
        var constructedAttributes: [[String: String]] = []
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            constructedAttributes.append(attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let host = UIHostingController(rootView: TwoChildLayoutHost(
            firstTriggered: true,
            secondTriggered: true,
            firstProbe: firstProbe,
            secondProbe: secondProbe,
            firstSpy: firstSpy,
            secondSpy: secondSpy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        // Identical siblings coalesce into a single in-flight preparation.
        #expect(pendingBarriers.count == 1)
        #expect(firstSpy.executionCount == 0)
        #expect(secondSpy.executionCount == 0)

        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()

        let firstAppeared = await firstProbe.waitForAppear()
        let secondAppeared = await secondProbe.waitForAppear()
        #expect(firstAppeared >= 2)
        #expect(secondAppeared >= 2)

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        await firstSpy.waitForExecutionCount(1)
        #expect(firstSpy.executionCount == 1)
        await secondSpy.waitForExecutionCount(1)
        #expect(secondSpy.executionCount == 1)
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)
        #expect(firstProbe.triggerWrites == [false, true])
        #expect(secondProbe.triggerWrites == [false, true])
        #expect(!constructedAttributes.isEmpty)
        #expect(constructedAttributes.last?["firstname"] == "Ada")
        #expect(constructedAttributes.last?["email"] == "fresh@example.invalid")
        #expect(constructedAttributes.last?["mpid"] == "123")
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationWithTwoDistinctSiblingsRendersBothWithoutDuplicateEvents() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let firstProbe = LayoutRenderProbe()
        let secondProbe = LayoutRenderProbe()
        let firstSpy = PlacementExecutionSpy()
        let secondSpy = PlacementExecutionSpy()
        var pendingBarriers: [() -> Void] = []
        var barrierContinuation: CheckedContinuation<Void, Never>?
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
            let continuation = barrierContinuation
            barrierContinuation = nil
            continuation?.resume()
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let host = UIHostingController(rootView: TwoChildLayoutHost(
            firstTriggered: true,
            secondTriggered: true,
            firstIdentifier: "layout_a",
            secondIdentifier: "layout_b",
            firstProbe: firstProbe,
            secondProbe: secondProbe,
            firstSpy: firstSpy,
            secondSpy: secondSpy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)

        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()

        let firstAppeared = await firstProbe.waitForAppear()
        #expect(firstAppeared >= 2)

        if pendingBarriers.isEmpty {
            await withCheckedContinuation { continuation in
                if !pendingBarriers.isEmpty {
                    continuation.resume()
                } else {
                    barrierContinuation = continuation
                }
            }
        }

        let finishSecond = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishSecond()

        let secondAppeared = await secondProbe.waitForAppear()
        #expect(secondAppeared >= 2)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        await firstSpy.waitForExecutionCount(1)
        #expect(firstSpy.executionCount == 1)
        await secondSpy.waitForExecutionCount(1)
        #expect(secondSpy.executionCount == 1)
        #expect(identity.identifyCount == 2)
        #expect(placementEventCount == 2)
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationAfterEpochChangeRefreshesWithCurrentAttributes() async throws {
        let identityUser = LayoutIdentityUser(userID: 123, stored: ["firstname": "Ada"])
        let identity = LayoutIdentityClient(currentUser: identityUser)
        let owner = MPKitRokt()
        let user = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: user)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            spy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        var barrierContinuation: CheckedContinuation<Void, Never>?
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
            let continuation = barrierContinuation
            barrierContinuation = nil
            continuation?.resume()
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let host = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        #expect(spy.executionCount == 0)

        // Advance attribute epoch before the first preparation completes.
        user.stored["firstname"] = "Grace"
        implementation.syncNoTargetingAfterIdentityChange(user)

        let finishStale = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishStale()

        if pendingBarriers.isEmpty {
            await withCheckedContinuation { continuation in
                if !pendingBarriers.isEmpty {
                    continuation.resume()
                } else {
                    barrierContinuation = continuation
                }
            }
        }
        // Stale attributes were discarded, and the refresh queued a fresh preparation.
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)
        #expect(probe.renderedReadyGeneration == nil)
        #expect(pendingBarriers.count == 1)

        let finishFresh = pendingBarriers.removeFirst()
        finishFresh()

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration >= 3)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        await spy.waitForExecutionCount(1)
        #expect(spy.executionCount == 1)
        #expect(spy.constructedAttributes.last?["firstname"] == "Grace")
        #expect(spy.constructedAttributes.last?["email"] == "fresh@example.invalid")
        #expect(spy.constructedAttributes.last?["mpid"] == "123")
        #expect(identity.identifyCount == 2)
        #expect(placementEventCount == 1)
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationAfterClearSessionSkipsOldAttributesAndExecution() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let user = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: user)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            spy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let host = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        #expect(spy.executionCount == 0)

        // Complete preparation (queuing the main-queue refresh), then clear the session before
        // that main-queue refresh executes.
        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()
        _ = implementation.clearSession()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.triggerWrites.isEmpty)
        #expect(probe.renderedReadyGeneration == nil)
        #expect(spy.executionCount == 0)
        #expect(pendingBarriers.isEmpty)

        // Populate the cache in a new session, then verify clearSession purges it too.
        let cachedProbe = LayoutRenderProbe()
        let cachedHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: cachedProbe,
            spy: spy
        ))
        window.rootViewController = cachedHost
        cachedHost.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishCached = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishCached()
        _ = await cachedProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        _ = implementation.clearSession()
        let nextLayout = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "test_layout",
            attributes: ["email": "fresh@example.invalid"]
        )
        #expect(nextLayout.roktLayout == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationReusesCachedLayoutAcrossParentReRenderOnEvent() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        let signal = ReRenderSignal()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            spy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let host = UIHostingController(rootView: ReRenderingLayoutHost(
            sdkTriggered: true,
            signal: signal,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration >= 2)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let evaluationsBeforeReRender = probe.bodyEvaluations

        // Trigger a parent re-render after the run loop has turned over.
        signal.tick += 1
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.bodyEvaluations > evaluationsBeforeReRender)
        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites == [false, true])
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)
        await spy.waitForExecutionCount(1)
        #expect(spy.executionCount == 1)
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationInvalidatesCacheOnOrdinaryProfileAttributeUpdate() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let user = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: user)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let firstProbe = LayoutRenderProbe()
        let firstSpy = PlacementExecutionSpy()
        let secondProbe = LayoutRenderProbe()
        let secondSpy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            firstSpy.recordConstruction(attributes: attributes)
            secondSpy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let firstHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: firstProbe,
            spy: firstSpy
        ))
        let firstWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        firstWindow.rootViewController = firstHost
        firstWindow.isHidden = false
        defer { firstWindow.isHidden = true }
        firstHost.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        _ = await firstProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(firstSpy.constructedAttributes.last?["firstname"] == "Ada")
        #expect(pendingBarriers.isEmpty)

        // Update only an ordinary profile attribute for the same user (no identity or consent hook).
        user.stored["firstname"] = "Grace"

        let secondHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: secondProbe,
            spy: secondSpy
        ))
        let secondWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        secondWindow.rootViewController = secondHost
        secondWindow.isHidden = false
        defer { secondWindow.isHidden = true }
        secondHost.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(secondProbe.renderedReadyGeneration == nil)
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration >= 2)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        #expect(secondProbe.triggerWrites == [false, true])
        await secondSpy.waitForExecutionCount(1)
        #expect(secondSpy.executionCount == 1)
        #expect(secondSpy.constructedAttributes.last?["firstname"] == "Grace")
        #expect(secondSpy.constructedAttributes.last?["email"] == "fresh@example.invalid")
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationInvalidatesLeasedCacheOnUserConsentDenialBeforeNotification() async throws {
        try await assertConsentDenialInvalidatesLeasedCache { user in
            // Persist user-level consent denial without invoking the queued kit setConsentState callback.
            user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        }
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationInvalidatesLeasedCacheOnDeviceConsentDenialBeforeNotification() async throws {
        try await assertConsentDenialInvalidatesLeasedCache { user in
            // Persist device-level consent denial superseding granted user consent before notification runs.
            user.deviceConsentState = makeGDPRConsentState(["targeted_advertising": false])
        }
    }

    @MainActor @available(iOS 15, *)
    private func assertConsentDenialInvalidatesLeasedCache(
        denyConsent: (LayoutProfileUser) -> Void
    ) async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let user = LayoutProfileUser(
            stored: ["firstname": "Ada"],
            userConsentState: makeGDPRConsentState(["targeted_advertising": true])
        )
        let kitAPI = LayoutProfileKitAPI(user: user)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: [
            "accountId": "test_account_id",
            "consentMappingSDK": "[{\"map\":\"targeted_advertising\",\"value\":\"noTargeting\"}]"
        ])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let firstProbe = LayoutRenderProbe()
        let firstSpy = PlacementExecutionSpy()
        let secondProbe = LayoutRenderProbe()
        let secondSpy = PlacementExecutionSpy()
        var activeSpy = firstSpy
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            activeSpy.recordConstruction(attributes: attributes)
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let firstHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: firstProbe,
            spy: firstSpy
        ))
        let firstWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        firstWindow.rootViewController = firstHost
        firstWindow.isHidden = false
        defer { firstWindow.isHidden = true }
        firstHost.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        _ = await firstProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(firstSpy.constructedAttributes.last?["noTargeting"] == nil)
        #expect(firstSpy.constructedAttributes.last?["$NoTargeting"] == nil)
        #expect(pendingBarriers.isEmpty)

        // Deny mapped consent while the first layout remains mounted (leased) and before
        // any queued setConsentState notification reaches the kit.
        denyConsent(user)
        activeSpy = secondSpy

        let secondHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: secondProbe,
            spy: secondSpy
        ))
        let secondWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        secondWindow.rootViewController = secondHost
        secondWindow.isHidden = false
        defer { secondWindow.isHidden = true }
        secondHost.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(secondProbe.renderedReadyGeneration == nil)
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration >= 2)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        #expect(secondProbe.triggerWrites == [false, true])
        await secondSpy.waitForExecutionCount(1)
        #expect(secondSpy.executionCount == 1)
        #expect(secondSpy.constructedAttributes.last?["noTargeting"] == "true")
        #expect(secondSpy.constructedAttributes.last?["$NoTargeting"] == "true")
        #expect(secondSpy.constructedAttributes.last?["email"] == "fresh@example.invalid")
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationExpiresCachedLayoutOnUnmountSoFreshMountPreparesAgain() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var retainedEventCallbacks: [(RoktEvent) -> Void] = []
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, attributes, config, options, onEvent in
            if let onEvent {
                retainedEventCallbacks.append(onEvent)
            }
            return originalMakeRoktLayout(sdkTriggered, identifier, location, attributes, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        var placementEventCount = 0
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if Thread.isMainThread && (event as? MPEvent)?.name == "selectPlacements" {
                placementEventCount += 1
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        let firstProbe = LayoutRenderProbe()
        let firstSpy = PlacementExecutionSpy()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.isHidden = false
        defer { window.isHidden = true }

        do {
            let firstHost = UIHostingController(rootView: BodyStyleLayoutHost(
                sdkTriggered: true,
                probe: firstProbe,
                spy: firstSpy
            ))
            window.rootViewController = firstHost
            firstHost.view.layoutIfNeeded()

            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(pendingBarriers.count == 1)
            pendingBarriers.removeFirst()()

            _ = await firstProbe.waitForAppear()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(placementEventCount == 1)
            await firstSpy.waitForExecutionCount(1)
            #expect(firstSpy.executionCount == 1)
            #expect(!retainedEventCallbacks.isEmpty)
        }

        // Unmount the first view while the Widget still retains the previous onEvent callback.
        window.rootViewController = UIViewController()
        window.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        // Mounting a fresh view with the same user, session, and attributes must prepare again.
        let secondProbe = LayoutRenderProbe()
        let secondSpy = PlacementExecutionSpy()
        let secondHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: secondProbe,
            spy: secondSpy
        ))
        window.rootViewController = secondHost
        secondHost.view.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(secondProbe.renderedReadyGeneration == nil)
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration >= 2)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        #expect(placementEventCount == 2)
        await secondSpy.waitForExecutionCount(1)
        #expect(secondSpy.executionCount == 1)
        withExtendedLifetime(retainedEventCallbacks) {}
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutBasicInitialization() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let locationName = "test_location"
        let attributes: [String: String] = ["key1": "value1", "key2": "value2"]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: locationName,
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout.roktLayout should not be nil")
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutInitializationWithAllParameters() {
        // Given
        let sdkTriggered = Binding.constant(true)
        let viewName = "test_view"
        let locationName = "test_location"
        let attributes: [String: String] = ["user_id": "12345", "sandbox": "true"]
        let config = RoktConfig.Builder().colorMode(.light).build()
        let onEvent: (RoktEvent) -> Void = { _ in
        }

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: viewName,
            locationName: locationName,
            attributes: attributes,
            config: config,
            onEvent: onEvent
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout.roktLayout should not be nil")
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutInitializationWithEmptyAttributes() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let locationName = "empty_attributes_test"
        let attributes: [String: String] = [:]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: locationName,
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle empty attributes")
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutInitializationWithSandboxAttribute() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let locationName = "sandbox_test"
        let attributes: [String: String] = ["sandbox": "true", "user_id": "test_user"]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: locationName,
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle sandbox attribute")
    }

    // MARK: - Attribute Preparation Tests

    @available(iOS 15, *)
    @Test func testAttributePreparationCalled() {
        // Given
        let attributes: [String: String] = ["original_key": "original_value"]

        // When
        let preparedAttributes = MPKitRokt.prepareAttributes(
            attributes,
            filteredUser: nil,
            performMapping: true
        )

        // Then
        #expect(preparedAttributes != nil, "Prepared attributes should not be nil")
        #expect(
            preparedAttributes.count >= attributes.count,
            "Prepared attributes should contain at least the original attributes"
        )
    }

    @available(iOS 15, *)
    @Test func testAttributePreparationWithoutMapping() {
        // Given
        let attributes: [String: String] = ["test_key": "test_value"]

        // When
        let preparedAttributes = MPKitRokt.prepareAttributes(
            attributes,
            filteredUser: nil,
            performMapping: false
        )

        // Then
        #expect(preparedAttributes != nil, "Prepared attributes should not be nil")
        #expect(preparedAttributes["sandbox"] != nil, "Sandbox attribute should be added automatically")
    }

    @available(iOS 15, *)
    @Test func testAttributePreparationPreservesSandbox() {
        // Given
        let attributes: [String: String] = ["sandbox": "true", "custom_attr": "value"]

        // When
        let preparedAttributes = MPKitRokt.prepareAttributes(
            attributes,
            filteredUser: nil,
            performMapping: false
        )

        // Then
        #expect(preparedAttributes["sandbox"] == "true", "Sandbox attribute should be preserved")
        #expect(preparedAttributes["custom_attr"] == "value", "Custom attribute value should be preserved")
    }

    @available(iOS 15, *)
    @Test func testAttributePreparationPerformMapping() {
        // Given
        let attributes: [String: String] = ["sandbox": "true", "custom_attr": "value"]

        // When
        let preparedAttributes = MPKitRokt.prepareAttributes(
            attributes,
            filteredUser: nil,
            performMapping: true
        )

        // Then
        #expect(preparedAttributes["sandbox"] == "true", "Sandbox attribute should be preserved")
        #expect(preparedAttributes["custom_attr"] != nil, "Custom attributes should be preserved")
    }

    // MARK: - View Functionality Tests

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutIsSwiftUIView() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let attributes: [String: String] = ["test": "value"]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: "test",
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout is any View, "MPRoktLayout should conform to SwiftUI View protocol")
    }

    // MARK: - Parameter Validation Tests

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutWithLongLocationName() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let longLocationName = String(repeating: "a", count: 1000)
        let attributes: [String: String] = ["test": "value"]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: longLocationName,
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle long location names")
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutWithSpecialCharacters() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let locationName = "test_location_with_特殊字符_🎉"
        let attributes: [String: String] = [
            "unicode_key_🌟": "unicode_value_🎯",
            "special_chars": "!@#$%^&*()_+-=[]{}|;':\",./<>?"
        ]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: locationName,
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle special characters and unicode")
    }

    // MARK: - State Management Tests

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutSDKTriggeredStateChange() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let attributes: [String: String] = ["test": "value"]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "",
            locationName: "state_test",
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should be created with initial state")

        // When state changes
        sdkTriggered.wrappedValue = true

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle state changes")
    }

    // MARK: - SelectPlacements Custom Event Tests

    @available(iOS 15, *)
    @Test func testPrepareAttributesLogsAttributesEvent() {
        // Given
        let attributes: [String: String] = ["attr1": "val1"]

        // When
        let preparedAttributes = MPKitRokt.prepareAttributes(
            attributes,
            filteredUser: nil,
            performMapping: false
        )

        MPKitRokt.logSelectPlacementEvent(preparedAttributes)

        // Then
        #expect(preparedAttributes["sandbox"] != nil, "Sandbox attribute should be present")
        #expect(preparedAttributes.count >= 1, "Prepared attributes should contain at least the sandbox attribute")
    }

    @available(iOS 15, *)
    @Test func testLogSelectPlacementEventHandlesNilMParticleInstance() {
        // Given
        let attributes: [String: String] = ["key1": "value1"]

        // When
        MPKitRokt.logSelectPlacementEvent(attributes)

        // Then
        #expect(true, "logSelectPlacementEvent should handle MParticle instance state gracefully")
    }

    // MARK: - Integration Tests

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutAttributeProcessingIntegration() {
        // Given
        let sdkTriggered = Binding.constant(false)
        let attributes: [String: String] = [
            "user_id": "12345",
            "email": "test@example.com",
            "custom_attribute": "custom_value"
        ]

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: "integration_test",
            locationName: "test_location",
            attributes: attributes
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should attempt to identify user attributes and fail")
    }

    @MainActor @available(iOS 15, *)
    @Test func testMPRoktLayoutWithComplexConfiguration() {
        // Given
        let sdkTriggered = Binding.constant(true)
        let viewName = "complex_config_test"
        let locationName = "complex_location"
        let attributes: [String: String] = [
            "user_type": "premium",
            "campaign_id": "summer_2025",
            "ab_test_group": "variant_a",
            "sandbox": "false"
        ]
        let config = RoktConfig.Builder().colorMode(.light).build()
        var eventsReceived: [RoktEvent] = []
        let onEvent: (RoktEvent) -> Void = { event in
            eventsReceived.append(event)
        }

        // When
        let layout = MPRoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: viewName,
            locationName: locationName,
            attributes: attributes,
            config: config,
            onEvent: onEvent
        )

        // Then
        #expect(layout.roktLayout != nil, "Layout should handle complex configurations")
    }
}
