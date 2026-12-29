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
    let email: String?
    var stored: [String: Any]

    init(userID: NSNumber = 123, email: String? = "ada@example.com", stored: [String: Any] = [:]) {
        testUserID = userID
        self.email = email
        self.stored = stored
        super.init()
    }

    override var userId: NSNumber { testUserID }
    override var identities: [NSNumber: String] {
        guard let email else { return [:] }
        return [NSNumber(value: MPIdentity.email.rawValue): email]
    }
    override var userAttributes: [String: Any] {
        get { stored }
        set { stored = newValue }
    }
}

private final class LayoutIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser?
    private(set) var identifyCount = 0
    var onIdentify: ((MPIdentityApiRequest, @escaping (MPIdentityApiResult?, Error?) -> Void) -> Void)?

    init(currentUser: MParticleUser? = nil) {
        self.currentUser = currentUser
    }

    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {
        identifyCount += 1
        if let onIdentify {
            onIdentify(request, completion)
        }
        // Otherwise leave the reply pending so a second layout would identify again.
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

    func waitForExecution(count: Int) async -> Int {
        await waitForExecutionCount(count)
        return currentExecutionCount()
    }

    private func currentExecutionCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return executionCount
    }
}

@available(iOS 15, *)
@MainActor
private final class LayoutRenderProbe {
    var triggerWrites: [Bool] = []
    var renderedReadyGeneration: Int?
    var bodyEvaluations = 0
    var nilLayoutEvaluations = 0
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
        if layout.roktLayout == nil {
            nilLayoutEvaluations += 1
        }
        return layout
    }
}

@available(iOS 15, *)
@MainActor
private struct LayoutRegressionHost: View {
    @State var sdkTriggered: Bool
    let probe: LayoutRenderProbe

    var body: some View {
        let trigger = $sdkTriggered
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 2 { trigger.wrappedValue = value }
        })
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: ["email": "fresh@example.invalid"]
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
private final class TriggerController: ObservableObject {
    @Published var isTriggered: Bool

    init(isTriggered: Bool) {
        self.isTriggered = isTriggered
    }
}

@available(iOS 15, *)
@MainActor
private final class MutableAttributesController: ObservableObject {
    @Published var attributes: [String: String]

    init(attributes: [String: String]) {
        self.attributes = attributes
    }
}

@available(iOS 15, *)
@MainActor
private struct MutableAttributesLayoutHost: View {
    @State var sdkTriggered: Bool
    @ObservedObject var controller: MutableAttributesController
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
                attributes: controller.attributes,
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
private struct TriggeredLayoutHost: View {
    @ObservedObject var trigger: TriggerController
    let attributes: [String: String]
    let probe: LayoutRenderProbe
    let spy: PlacementExecutionSpy

    var body: some View {
        let binding = Binding(get: { trigger.isTriggered }, set: { [weak probe, weak trigger] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 10 { trigger?.isTriggered = value }
        })
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: attributes,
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
private struct PerRenderAttributesLayoutHost: View {
    @State var sdkTriggered: Bool
    @ObservedObject var signal: ReRenderSignal
    let probe: LayoutRenderProbe
    let spy: PlacementExecutionSpy
    let onRequestID: (String) -> Void

    var body: some View {
        let trigger = $sdkTriggered
        let binding = Binding(get: { trigger.wrappedValue }, set: { [weak probe] value in
            guard let probe else { return }
            probe.triggerWrites.append(value)
            if probe.triggerWrites.count <= 30 { trigger.wrappedValue = value }
        })
        let requestID = nextRequestID()
        let layout = probe.recordBodyEvaluation(
            MPRoktLayout(
                sdkTriggered: binding,
                identifier: "test_layout",
                attributes: [
                    "email": "fresh@example.invalid",
                    "requestid": requestID
                ],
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

    private func nextRequestID() -> String {
        let requestID = UUID().uuidString
        onRequestID(requestID)
        return requestID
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
    private let storedUserID: NSNumber

    init(
        stored: [String: Any],
        userConsentState: MPConsentState? = nil,
        deviceConsentState: MPConsentState? = nil,
        userID: NSNumber = 123
    ) {
        self.stored = stored
        self.userConsentState = userConsentState
        self.deviceConsentState = deviceConsentState
        self.storedUserID = userID
        super.init()
    }

    override var userId: NSNumber { storedUserID }
    override var userIdentities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] { stored }
    override var consentState: MPConsentState? { deviceConsentState ?? userConsentState }
}

private final class LayoutProfileKitAPI: MPKitAPI {
    let user: LayoutProfileUser
    private let currentUserProvider: (() -> LayoutProfileUser)?
    var removedKeys: [String] = []

    init(user: LayoutProfileUser, currentUserProvider: (() -> LayoutProfileUser)? = nil) {
        self.user = user
        self.currentUserProvider = currentUserProvider
        super.init()
    }

    override func getCurrentUser(withKit kit: any MPKitProtocol) -> FilteredMParticleUser {
        currentUserProvider?() ?? user
    }

    override func setUserAttribute(_ key: String, value: Any, for filteredUser: FilteredMParticleUser) {
        (filteredUser as? LayoutProfileUser ?? user).stored[key] = value
    }

    override func removeUserAttribute(_ key: String, for filteredUser: FilteredMParticleUser) {
        removedKeys.append(key)
        (filteredUser as? LayoutProfileUser ?? user).stored.removeValue(forKey: key)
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

    private static func withEarlyPlacementDeferralBridge<T>(
        shouldDefer: Bool,
        resolve: @escaping (
            String?,
            @escaping (MPRoktKitImplementation.EarlyPlacementScreenViewIdResult) -> Void
        ) -> Void,
        body: () throws -> T
    ) rethrows -> T {
        let originalShouldDefer = MPRoktKitImplementation.shouldDeferEarlyPlacementBridge
        let originalResolve = MPRoktKitImplementation.resolveEarlyPlacementScreenViewIdBridge
        MPRoktKitImplementation.shouldDeferEarlyPlacementBridge = { _ in shouldDefer }
        MPRoktKitImplementation.resolveEarlyPlacementScreenViewIdBridge = resolve
        defer {
            MPRoktKitImplementation.shouldDeferEarlyPlacementBridge = originalShouldDefer
            MPRoktKitImplementation.resolveEarlyPlacementScreenViewIdBridge = originalResolve
        }
        return try body()
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutWaitPreservesOfferAndPageIdAcrossUserChangeAndDropsOnWorkspaceOrOptOut() throws {
        let anon = LayoutIdentityUser(userID: 123, email: nil)
        let userA = LayoutIdentityUser(userID: 101, email: "old@example.invalid")
        let userB = LayoutIdentityUser(userID: 202, email: "new@example.invalid")
        let sameUser = LayoutIdentityUser(userID: 456, email: "ada@example.com")
        let identity = LayoutIdentityClient(currentUser: userA)
        let profileUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: LayoutRoktClient(),
            identityClient: identity
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let wasOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = wasOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }
        MParticle.sharedInstance().optOut = false
        implementation.filterUserAttributes = { attributes, user in
            user.userAttributes.merging(attributes) { _, call in call }
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        typealias EarlyCompletion = (MPRoktKitImplementation.EarlyPlacementScreenViewIdResult) -> Void
        var capturedCompletions: [EarlyCompletion] = []

        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: true,
            resolve: { _, completion in
                capturedCompletions.append(completion)
            },
            body: {
                let layout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_layout",
                    attributes: ["confirmationref": "ORDER-20"]
                )
                _ = layout
                let preparer = try #require(capturedPreparer)

                // 1. Workspace change during the wait completes with nil.
                var workspaceChangeResult: [String: String]? = ["sentinel": "1"]
                var workspaceChangeCompleted = false
                preparer { result in
                    workspaceChangeResult = result
                    workspaceChangeCompleted = true
                }
                try #require(capturedCompletions.count == 1)
                _ = implementation.clearSession()
                capturedCompletions[0](.resolved("layout-stale-sv-1"))
                #expect(workspaceChangeCompleted)
                #expect(workspaceChangeResult == nil)

                // 2. Opt-out during the wait completes with nil.
                var optOutResult: [String: String]? = ["sentinel": "1"]
                var optOutCompleted = false
                let optOutLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_optout_layout",
                    attributes: ["confirmationref": "ORDER-20B"]
                )
                _ = optOutLayout
                let optOutPreparer = try #require(capturedPreparer)
                optOutPreparer { result in
                    optOutResult = result
                    optOutCompleted = true
                }
                try #require(capturedCompletions.count == 2)
                MParticle.sharedInstance().optOut = true
                capturedCompletions[1](.resolved("layout-optout-sv-2"))
                #expect(optOutCompleted)
                #expect(optOutResult == nil)

                // 3. Opt-out and back in before callback discards the preparation when core cancels.
                MParticle.sharedInstance().optOut = false
                var optOutBounceResult: [String: String]? = ["sentinel": "1"]
                var optOutBounceCompleted = false
                let optOutBounceLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_optout_bounce_layout",
                    attributes: ["confirmationref": "ORDER-20C"]
                )
                _ = optOutBounceLayout
                let optOutBouncePreparer = try #require(capturedPreparer)
                optOutBouncePreparer { result in
                    optOutBounceResult = result
                    optOutBounceCompleted = true
                }
                try #require(capturedCompletions.count == 3)
                MParticle.sharedInstance().optOut = true
                MParticle.sharedInstance().optOut = false
                capturedCompletions[2](.cancelled)
                #expect(optOutBounceCompleted)
                #expect(optOutBounceResult == nil)

                // 4. Switching between two known accounts during the wait completes with nil.
                let switchLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_account_switch_layout",
                    attributes: ["confirmationref": "ORDER-20D"]
                )
                _ = switchLayout
                let switchPreparer = try #require(capturedPreparer)
                var switchResults: [[String: String]?] = []
                switchPreparer { switchResults.append($0) }
                try #require(capturedCompletions.count == 4)
                identity.currentUser = userB
                capturedCompletions[3](.resolved("layout-deferred-sv-3"))
                try #require(switchResults.count == 1)
                #expect(switchResults[0] == nil)

                // 5. Anonymous sign-in during the wait prepares again for the signed-in user
                // while reusing the original page ID without starting another lookup.
                identity.currentUser = anon
                let anonSignInLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_anon_signin_layout",
                    attributes: ["confirmationref": "ORDER-20E"]
                )
                _ = anonSignInLayout
                let anonSignInPreparer = try #require(capturedPreparer)
                var anonSignInResults: [[String: String]?] = []
                anonSignInPreparer { anonSignInResults.append($0) }
                try #require(capturedCompletions.count == 5)
                identity.currentUser = userB
                capturedCompletions[4](.resolved("layout-deferred-sv-4"))
                #expect(capturedCompletions.count == 5)
                #expect(anonSignInResults.count == 1)
                #expect(anonSignInResults.first??["screen_view_id"] == "layout-deferred-sv-4")
                #expect(profileUser.stored["screen_view_id"] == nil)

                // 6. Same-person identify during the wait prepares again and keeps the offer
                // and original page ID without starting another lookup.
                identity.currentUser = anon
                let samePersonLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_same_person_layout",
                    attributes: ["email": "ada@example.com", "confirmationref": "ORDER-20F"]
                )
                _ = samePersonLayout
                let samePersonPreparer = try #require(capturedPreparer)
                var samePersonResults: [[String: String]?] = []
                samePersonPreparer { samePersonResults.append($0) }
                try #require(capturedCompletions.count == 6)
                identity.currentUser = sameUser
                capturedCompletions[5](.resolved("layout-deferred-sv-5"))
                #expect(capturedCompletions.count == 6)
                #expect(samePersonResults.count == 1)
                #expect(samePersonResults.first??["screen_view_id"] == "layout-deferred-sv-5")
                #expect(profileUser.stored["screen_view_id"] == nil)

                // 7. A layout without attributes has no owner, so any user change prepares again
                // with the new user's profile and reuses the original page ID without another lookup.
                let anonProfileUser = LayoutProfileUser(
                    stored: ["firstname": "AnonFirst", "anon_only": "yes"],
                    userID: 123
                )
                let userBProfileUser = LayoutProfileUser(
                    stored: ["firstname": "NewFirst"],
                    userID: 202
                )
                let emptyKitAPI = LayoutProfileKitAPI(user: anonProfileUser) {
                    identity.currentUser === userB ? userBProfileUser : anonProfileUser
                }
                implementation.setContext(owner: owner, kitAPI: emptyKitAPI)
                defer {
                    implementation.setContext(owner: owner, kitAPI: kitAPI)
                    withExtendedLifetime(emptyKitAPI) {}
                }
                identity.currentUser = anon
                let emptyLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "deferred_empty_attributes_layout",
                    attributes: [:]
                )
                _ = emptyLayout
                let emptyPreparer = try #require(capturedPreparer)
                var emptyResults: [[String: String]?] = []
                emptyPreparer { emptyResults.append($0) }
                try #require(capturedCompletions.count == 7)
                identity.currentUser = userB
                capturedCompletions[6](.resolved("layout-deferred-sv-6"))
                #expect(capturedCompletions.count == 7)
                #expect(emptyResults.count == 1)
                #expect(emptyResults.first??["screen_view_id"] == "layout-deferred-sv-6")
                #expect(emptyResults.first??["firstname"] == "NewFirst")
                #expect(emptyResults.first??["anon_only"] == nil)
                #expect(anonProfileUser.stored["screen_view_id"] == nil)
                #expect(userBProfileUser.stored["screen_view_id"] == nil)
            }
        )
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutWaitRetriesWhenConsentOrProfilePrivacyChangesDuringWait() throws {
        let user = LayoutProfileUser(
            stored: ["firstname": "Ada"],
            userConsentState: makeGDPRConsentState(["targeted_advertising": true])
        )
        let kitAPI = LayoutProfileKitAPI(user: user)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(
            roktClient: LayoutRoktClient(),
            identityClient: LayoutIdentityClient()
        )
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: [
            "accountId": "test_account_id",
            "consentMappingSDK": "[{\"map\":\"targeted_advertising\",\"value\":\"noTargeting\"}]"
        ])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let wasOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = wasOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }
        MParticle.sharedInstance().optOut = false
        implementation.filterUserAttributes = { attributes, filteredUser in
            filteredUser.userAttributes.merging(attributes) { _, call in call }
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        typealias EarlyCompletion = (MPRoktKitImplementation.EarlyPlacementScreenViewIdResult) -> Void
        var capturedCompletions: [EarlyCompletion] = []

        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: true,
            resolve: { _, completion in
                capturedCompletions.append(completion)
            },
            body: {
                // 1. Denying a mapped targeting purpose while pending retries with noTargeting=true
                // and keeps the original page ID without starting another lookup.
                let consentLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "consent_change_layout",
                    attributes: ["confirmationref": "ORDER-24A"]
                )
                _ = consentLayout
                let consentPreparer = try #require(capturedPreparer)
                var consentResults: [[String: String]?] = []
                consentPreparer { consentResults.append($0) }
                try #require(capturedCompletions.count == 1)
                user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
                capturedCompletions[0](.resolved("layout-consent-sv-1"))
                #expect(capturedCompletions.count == 1)
                #expect(consentResults.count == 1)
                #expect(consentResults.first??["noTargeting"] == "true")
                #expect(consentResults.first??["screen_view_id"] == "layout-consent-sv-1")

                // 2. Profile privacy change while pending retries with noFunctional=true
                // without starting another lookup.
                let profileLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "profile_privacy_change_layout",
                    attributes: ["confirmationref": "ORDER-24B"]
                )
                _ = profileLayout
                let profilePreparer = try #require(capturedPreparer)
                var profileResults: [[String: String]?] = []
                profilePreparer { profileResults.append($0) }
                try #require(capturedCompletions.count == 2)
                user.stored["noFunctional"] = "true"
                capturedCompletions[1](.resolved("layout-profile-sv-1"))
                #expect(capturedCompletions.count == 2)
                #expect(profileResults.count == 1)
                #expect(profileResults.first??["noFunctional"] == "true")
                #expect(profileResults.first??["screen_view_id"] == "layout-profile-sv-1")

                // 3. Removing an ordinary profile field while pending retries so the removed value
                // is absent from the delivered offer.
                user.stored = ["firstname": "Ada"]
                let removedFieldLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "profile_removed_field_layout",
                    attributes: ["confirmationref": "ORDER-24C"]
                )
                _ = removedFieldLayout
                let removedFieldPreparer = try #require(capturedPreparer)
                var removedFieldResults: [[String: String]?] = []
                removedFieldPreparer { removedFieldResults.append($0) }
                try #require(capturedCompletions.count == 3)
                user.stored.removeValue(forKey: "firstname")
                capturedCompletions[2](.resolved("layout-profile-removed-sv-1"))
                #expect(capturedCompletions.count == 3)
                #expect(removedFieldResults.count == 1)
                #expect(removedFieldResults.first??["firstname"] == nil)
                #expect(removedFieldResults.first??["screen_view_id"] == "layout-profile-removed-sv-1")

                // 4. Consent change when the first lookup times out with nil retries immediately
                // without starting a second wait or reading a later visible controller.
                user.stored = ["firstname": "Ada"]
                user.userConsentState = makeGDPRConsentState(["targeted_advertising": true])
                let timeoutConsentLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "consent_timeout_layout",
                    attributes: ["confirmationref": "ORDER-24D"]
                )
                _ = timeoutConsentLayout
                let timeoutConsentPreparer = try #require(capturedPreparer)
                var timeoutConsentResults: [[String: String]?] = []
                timeoutConsentPreparer { timeoutConsentResults.append($0) }
                try #require(capturedCompletions.count == 4)
                user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
                capturedCompletions[3](.resolved(nil))
                #expect(capturedCompletions.count == 4)
                #expect(timeoutConsentResults.count == 1)
                #expect(timeoutConsentResults.first??["noTargeting"] == "true")
                #expect(timeoutConsentResults.first??["screen_view_id"] == nil)

                // 5. Rebuilding after a consent change reapplies connection filters to the bound
                // page ID without starting another lookup.
                user.stored = ["firstname": "Ada"]
                user.userConsentState = makeGDPRConsentState(["targeted_advertising": true])
                let filteredRetryLayout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "consent_filtered_retry_layout",
                    attributes: ["confirmationref": "ORDER-24E"]
                )
                _ = filteredRetryLayout
                let filteredRetryPreparer = try #require(capturedPreparer)
                var filteredRetryResults: [[String: String]?] = []
                filteredRetryPreparer { filteredRetryResults.append($0) }
                try #require(capturedCompletions.count == 5)
                user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
                implementation.filterUserAttributes = { attributes, filteredUser in
                    filteredUser.userAttributes
                        .merging(attributes) { _, call in call }
                        .filter { $0.key != "screen_view_id" }
                }
                capturedCompletions[4](.resolved("layout-consent-filtered-sv-1"))
                #expect(capturedCompletions.count == 5)
                #expect(filteredRetryResults.count == 1)
                #expect(filteredRetryResults.first??["noTargeting"] == "true")
                #expect(filteredRetryResults.first??["screen_view_id"] == nil)
            }
        )
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutRetryForTheSameUserRepeatsNoWritesOrIdentifyAndKeepsTheBoundPageId() throws {
        let user = LayoutProfileUser(stored: ["plan": "old"])
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(email: "old@example.invalid"))
        let kitAPI = LayoutProfileKitAPI(user: user)
        let owner = MPKitRokt()
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let wasOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = wasOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }
        MParticle.sharedInstance().optOut = false
        implementation.filterUserAttributes = { attributes, filteredUser in
            filteredUser.userAttributes.merging(attributes) { _, call in call }
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        typealias EarlyCompletion = (MPRoktKitImplementation.EarlyPlacementScreenViewIdResult) -> Void
        var capturedCompletions: [EarlyCompletion] = []

        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: true,
            resolve: { _, completion in
                capturedCompletions.append(completion)
            },
            body: {
                // 1. The app removes a value that the layout passed and changes another field while
                // the email identify is pending: the offer is built again, but nothing is saved again
                // and the identify is not repeated.
                let layout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "same_user_retry_layout",
                    attributes: ["email": "ada@example.com", "firstname": "Ada"]
                )
                _ = layout
                let preparer = try #require(capturedPreparer)
                var results: [[String: String]?] = []
                preparer { results.append($0) }
                try #require(capturedCompletions.count == 1)
                #expect(identity.identifyCount == 1)
                #expect(user.stored["firstname"] as? String == "Ada")
                user.stored = ["plan": "new"]
                capturedCompletions[0](.resolved("layout-same-user-sv-1"))
                #expect(capturedCompletions.count == 1)
                #expect(results.count == 1)
                #expect(results.first??["plan"] == "new")
                #expect(results.first??["firstname"] == "Ada")
                #expect(results.first??["email"] == "ada@example.com")
                #expect(results.first??["screen_view_id"] == "layout-same-user-sv-1")
                #expect(user.stored["firstname"] == nil)
                #expect(identity.identifyCount == 1)

                // 2. A mapping that arrives during the wait cannot replace the result of the lookup.
                for boundId in ["layout-same-user-sv-2", nil] {
                    implementation.configuration = ["accountId": "test_account_id"]
                    results = []
                    capturedCompletions = []
                    let mappedLayout = MPRoktLayout(
                        sdkTriggered: .constant(true),
                        identifier: "mapping_change_layout",
                        attributes: ["page": "caller-page-1"]
                    )
                    _ = mappedLayout
                    let mappedPreparer = try #require(capturedPreparer)
                    mappedPreparer { results.append($0) }
                    try #require(capturedCompletions.count == 1)
                    implementation.configuration = [
                        "accountId": "test_account_id",
                        "placementAttributesMapping": "[{\"map\":\"page\",\"value\":\"screen_view_id\"}]"
                    ]
                    user.stored["plan"] = "changed \(boundId ?? "timeout")"
                    capturedCompletions[0](.resolved(boundId))
                    #expect(capturedCompletions.count == 1)
                    #expect(results.count == 1)
                    #expect(results.first != nil)
                    #expect(results.first??["plan"] == "changed \(boundId ?? "timeout")")
                    #expect(results.first??["screen_view_id"] == boundId)
                }
            }
        )
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutWaitOmitsScreenViewIdWhenBlockedByConnectionFilter() throws {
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
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let wasOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = wasOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }
        MParticle.sharedInstance().optOut = false
        implementation.filterUserAttributes = { attributes, filteredUser in
            filteredUser.userAttributes
                .merging(attributes) { _, call in call }
                .filter { $0.key != "screen_view_id" }
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        var earlyWaitCount = 0
        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: true,
            resolve: { _, completion in
                earlyWaitCount += 1
                completion(.resolved("should-not-wait"))
            },
            body: {
                let layout = MPRoktLayout(
                    sdkTriggered: .constant(true),
                    identifier: "filtered_layout",
                    attributes: ["confirmationref": "ORDER-21"]
                )
                _ = layout
                let preparer = try #require(capturedPreparer)

                var result: [String: String]?
                preparer { result = $0 }
                #expect(earlyWaitCount == 0)
                #expect(result != nil)
                #expect(result?["confirmationref"] == "ORDER-21")
                #expect(result?["screen_view_id"] == nil)
                #expect(user.stored["screen_view_id"] == nil)
            }
        )
    }

    @Test func layoutPreparationReplacesPendingIdWhenResolvedNilAndKeepsExplicitId() throws {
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
        implementation.filterUserAttributes = { attributes, filteredUser in
            filteredUser.userAttributes.merging(attributes) { _, call in call }
        }

        var earlyCallCount = 0
        var nextResult: MPRoktKitImplementation.EarlyPlacementScreenViewIdResult = .resolved(nil)
        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: true,
            resolve: { callerId, completion in
                earlyCallCount += 1
                #expect(callerId == nil)
                completion(nextResult)
            },
            body: {
                var prepared: [String: String] = [:]
                MPRoktKitImplementation.prepareAttributesForLayout(["confirmationref": "ORDER-22"]) { attributes, _ in
                    prepared = attributes
                }
                #expect(MPRoktKitImplementation.needsLayoutScreenViewIdWait(prepared))
                var finished: [String: String]?
                MPRoktKitImplementation.finishLayoutScreenViewId(prepared) { finished = $0 }
                #expect(earlyCallCount == 1)
                #expect(finished != nil)
                #expect(finished?["screen_view_id"] == nil)

                nextResult = .cancelled
                var cancelledFinished: [String: String]? = ["sentinel": "1"]
                MPRoktKitImplementation.finishLayoutScreenViewId(prepared) { cancelledFinished = $0 }
                #expect(earlyCallCount == 2)
                #expect(cancelledFinished == nil)

                var explicitPrepared: [String: String] = [:]
                MPRoktKitImplementation.prepareAttributesForLayout(
                    ["confirmationref": "ORDER-23"],
                    screenViewId: "layout-explicit-sv-1"
                ) { attributes, _ in
                    explicitPrepared = attributes
                }
                #expect(!MPRoktKitImplementation.needsLayoutScreenViewIdWait(explicitPrepared))
                var explicitFinished: [String: String]?
                MPRoktKitImplementation.finishLayoutScreenViewId(explicitPrepared) { explicitFinished = $0 }
                #expect(earlyCallCount == 2)
                #expect(explicitFinished?["screen_view_id"] == "layout-explicit-sv-1")
            }
        )

        // Older core fallback: absent selectors do not defer and strip the placeholder without cancelling.
        let olderCore = NSObject()
        #expect(!MPRoktKitImplementation.defaultShouldDeferEarlyPlacement(on: olderCore, callerId: nil))
        var fallbackResult: MPRoktKitImplementation.EarlyPlacementScreenViewIdResult?
        MPRoktKitImplementation.defaultResolveEarlyPlacementScreenViewId(on: olderCore, callerId: nil) { result in
            fallbackResult = result
        }
        if case let .resolved(id) = fallbackResult {
            #expect(id == nil)
        } else {
            Issue.record("Expected ordinary missing ID fallback on older core without selectors")
        }

        try Self.withEarlyPlacementDeferralBridge(
            shouldDefer: false,
            resolve: { _, completion in
                Issue.record("Did not expect async early placement wait when deferral is off")
                completion(.cancelled)
            },
            body: {
                var syncPrepared: [String: String] = [:]
                var syncCompleted = false
                MPRoktKitImplementation.prepareAttributesForLayout(["confirmationref": "ORDER-24"]) { attributes, _ in
                    syncCompleted = true
                    syncPrepared = attributes
                }
                #expect(syncCompleted)
                #expect(syncPrepared["confirmationref"] == "ORDER-24")
                #expect(!MPRoktKitImplementation.needsLayoutScreenViewIdWait(syncPrepared))
            }
        )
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

        let host = UIHostingController(rootView: LayoutRegressionHost(
            sdkTriggered: initiallyTriggered, probe: probe
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        #expect(probe.bodyEvaluations == 1)
        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.triggerWrites.isEmpty)
        #expect(probe.bodyEvaluations == 1)
        #expect(identity.identifyCount == (initiallyTriggered ? 1 : 0))
        #expect(placementEventCount == (initiallyTriggered ? 1 : 0))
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

        var pendingBarriers: [() -> Void] = []
        implementation.afterPendingAttributeWrites = { pendingBarriers.append($0) }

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

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        let trigger = TriggerController(isTriggered: !enabledAtCompletion)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: identifies ? ["email": "fresh@example.invalid"] : [:],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        trigger.isTriggered = enabledAtCompletion
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        // Placement execution can land a few main-queue turns after preparation completes.
        if enabledAtCompletion {
            await spy.waitForExecutionCount(1)
        }
        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(placementEventCount == (enabledAtCompletion ? 1 : 0))
        #expect(spy.executionCount == (enabledAtCompletion ? 1 : 0))
        #expect(identity.identifyCount == (identifies ? 1 : 0))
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)
        #expect(probe.triggerWrites.isEmpty)

        if initiallyTriggered {
            #expect(pendingBarriers.count == 1)
            let finish = try #require(pendingBarriers.first)
            pendingBarriers.removeFirst()
            finish()

            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            // Placement execution can land a few main-queue turns after preparation completes.
            await spy.waitForExecutionCount(1)
            #expect(pendingBarriers.isEmpty)
            #expect(probe.bodyEvaluations == 1)
            #expect(probe.triggerWrites.isEmpty)
            #expect(identity.identifyCount == 1)
            #expect(placementEventCount == 1)
            #expect(spy.executionCount == 1)
            #expect(spy.constructedAttributes.last?["firstname"] == "Ada")
            #expect(spy.constructedAttributes.last?["email"] == "fresh@example.invalid")
            #expect(spy.constructedAttributes.last?["mpid"] == "123")
        } else {
            #expect(pendingBarriers.isEmpty)
            #expect(probe.bodyEvaluations == 1)
            #expect(probe.triggerWrites.isEmpty)
            #expect(identity.identifyCount == 0)
            #expect(placementEventCount == 0)
            #expect(spy.executionCount == 0)
        }
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationWithPerRenderAttributesDoesNotLoopAndRendersOnce() async throws {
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
        var renderedRequestIDs: [String] = []
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = nil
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

        let host = UIHostingController(rootView: PerRenderAttributesLayoutHost(
            sdkTriggered: true,
            signal: signal,
            probe: probe,
            spy: spy,
            onRequestID: { renderedRequestIDs.append($0) }
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)

        // Force a parent re-render with a fresh per-render UUID while preparation is still pending.
        let evaluationsBeforePendingReRender = probe.bodyEvaluations
        signal.tick += 1
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.bodyEvaluations > evaluationsBeforePendingReRender)
        #expect(renderedRequestIDs.count >= 2)
        #expect(pendingBarriers.count == 1)
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        await spy.waitForExecutionCount(1)

        // Force another parent re-render after execution completes.
        signal.tick += 1
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.bodyEvaluations >= 3)
        #expect(Set(renderedRequestIDs).count == renderedRequestIDs.count)
        #expect(probe.renderedReadyGeneration != nil)
        #expect(probe.triggerWrites.isEmpty)
        #expect(pendingBarriers.isEmpty)
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)
        #expect(spy.executionCount == 1)
        #expect(spy.constructedAttributes.count == 1)
        #expect(spy.constructedAttributes.first?["firstname"] == "Ada")
        #expect(spy.constructedAttributes.first?["email"] == "fresh@example.invalid")
        #expect(spy.constructedAttributes.first?["requestid"] == renderedRequestIDs.first)
    }

    @MainActor @available(iOS 15, *)
    @Test func deferredPreparationDoesNotReuseAttributesAcrossConsentOptOutWhileUntriggered() async throws {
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

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let trigger = TriggerController(isTriggered: false)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.isEmpty)
        #expect(identity.identifyCount == 0)
        #expect(placementEventCount == 0)

        // Opt out of consent while mounted and untriggered, then enable sdkTriggered.
        user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        trigger.isTriggered = true
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        let finishOptOut = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishOptOut()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        // Placement execution can land a few main-queue turns after preparation completes.
        await spy.waitForExecutionCount(1)
        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)
        #expect(spy.executionCount == 1)
        #expect(spy.constructedAttributes.last?["noTargeting"] == "true")
        #expect(spy.constructedAttributes.last?["$NoTargeting"] == "true")
    }

    @MainActor @available(iOS 15, *)
    @Test func deferredPreparationAllowsSetSessionBeforeFirstTrigger() async throws {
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = nil
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let trigger = TriggerController(isTriggered: false)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.isEmpty)

        // Setting a session while untriggered advances workspaceEpoch; first trigger must still work.
        _ = implementation.setSessionID("session-1")
        trigger.isTriggered = true
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()
        let observedExecutions = await spy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(observedExecutions == 1)
        #expect(spy.constructedAttributes.last?["firstname"] == "Ada")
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        constructedAttributes.append(attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let firstAppeared = await firstProbe.waitForAppear()
        let secondAppeared = await secondProbe.waitForAppear()
        #expect(firstAppeared == 1)
        #expect(secondAppeared == 1)

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        #expect(firstSpy.executionCount == 0)
        #expect(secondSpy.executionCount == 0)

        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()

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
        #expect(identity.identifyCount == 2)
        #expect(placementEventCount == 2)
        #expect(firstProbe.triggerWrites.isEmpty)
        #expect(secondProbe.triggerWrites.isEmpty)
        #expect(constructedAttributes.count == 2)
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
        #expect(firstAppeared == 1)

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
        #expect(secondAppeared == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(pendingBarriers.isEmpty)
        #expect(firstProbe.triggerWrites.isEmpty)
        #expect(secondProbe.triggerWrites.isEmpty)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 1)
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
        // Stale attributes were discarded, and deferred preparation queued a fresh pass.
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)
        #expect(pendingBarriers.count == 1)

        let finishFresh = pendingBarriers.removeFirst()
        finishFresh()

        let observedExecutions = await spy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(observedExecutions == 1)
        #expect(spy.constructedAttributes.last?["firstname"] == "Grace")
        #expect(spy.constructedAttributes.last?["email"] == "fresh@example.invalid")
        #expect(spy.constructedAttributes.last?["mpid"] == "123")
        #expect(identity.identifyCount == 2)
        #expect(placementEventCount == 1)
    }

    @MainActor @available(iOS 15, *)
    @Test func latePreparationRefreshesWhenParentAddsNoTargetingWhilePending() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let user = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: user)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: [
            "accountId": "test_account_id",
            "placementAttributesMapping": "[{\"map\":\"custom_opt_out\",\"value\":\"noTargeting\"}]"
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

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let controller = MutableAttributesController(attributes: [
            "email": "fresh@example.invalid",
            "requestid": "req-initial"
        ])
        let host = UIHostingController(rootView: MutableAttributesLayoutHost(
            sdkTriggered: true,
            controller: controller,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        #expect(spy.executionCount == 0)

        // Parent supplies a dashboard-mapped opt-out while preparation is still pending.
        controller.attributes = [
            "email": "fresh@example.invalid",
            "requestid": "req-updated",
            "custom_opt_out": "true"
        ]
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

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

        // The stale preparation without the opt-out is discarded and a fresh opted-out pass is queued.
        #expect(spy.executionCount == 0)
        #expect(placementEventCount == 0)
        #expect(pendingBarriers.count == 1)

        let finishOptOut = pendingBarriers.removeFirst()
        finishOptOut()
        let observedExecutions = await spy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.triggerWrites.isEmpty)
        #expect(observedExecutions == 1)
        #expect(placementEventCount == 1)
        #expect(spy.constructedAttributes.last?["noTargeting"] == "true")
        #expect(spy.constructedAttributes.last?["$NoTargeting"] == "true")
    }

    @MainActor @available(iOS 15, *)
    @Test func repeatTriggerWithoutStateChangeReusesPreparedAttributesWithoutNewIdentifyOrEvent() async throws {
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

        let trigger = TriggerController(isTriggered: true)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()
        let firstExecutions = await spy.waitForExecution(count: 1)

        #expect(firstExecutions == 1)
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)

        // Disable and re-enable sdkTriggered with nothing changed: reuses cached attributes with no
        // new identify or selectPlacements event.
        trigger.isTriggered = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.nilLayoutEvaluations == 0)

        trigger.isTriggered = true
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let secondExecutions = await spy.waitForExecution(count: 2)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.nilLayoutEvaluations == 0)
        #expect(probe.triggerWrites.isEmpty)
        #expect(secondExecutions == 2)
        #expect(identity.identifyCount == 1)
        #expect(placementEventCount == 1)
    }

    @MainActor @available(iOS 15, *)
    @Test func repeatTriggerAfterConsentDenialRepreparesWithOptOutAttributes() async throws {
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

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let trigger = TriggerController(isTriggered: true)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()
        let firstExecutions = await spy.waitForExecution(count: 1)

        #expect(firstExecutions == 1)
        #expect(placementEventCount == 1)
        #expect(spy.constructedAttributes.last?["noTargeting"] == nil)

        // Disable trigger, deny mapped consent, then re-enable without unmounting.
        trigger.isTriggered = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.nilLayoutEvaluations == 0)

        user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        implementation.syncNoTargetingAfterConsentChange()

        trigger.isTriggered = true
        while pendingBarriers.isEmpty {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        let finishSecond = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishSecond()
        let secondExecutions = await spy.waitForExecution(count: 2)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.nilLayoutEvaluations == 0)
        #expect(probe.triggerWrites.isEmpty)
        #expect(secondExecutions == 2)
        #expect(placementEventCount == 2)
        #expect(spy.constructedAttributes.count == 2)
        #expect(spy.constructedAttributes.last?["noTargeting"] == "true")
        #expect(spy.constructedAttributes.last?["$NoTargeting"] == "true")
    }

    @MainActor @available(iOS 15, *)
    @Test func constantBindingReShowExecutesFreshAttributesAndLogsTwoEvents() async throws {
        struct ConstantTriggerHost: View {
            @ObservedObject var trigger: TriggerController
            let probe: LayoutRenderProbe
            let spy: PlacementExecutionSpy

            var body: some View {
                let layout = probe.recordBodyEvaluation(
                    MPRoktLayout(
                        sdkTriggered: .constant(trigger.isTriggered),
                        identifier: "constant_trigger_layout",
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

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let trigger = TriggerController(isTriggered: true)
        let host = UIHostingController(rootView: ConstantTriggerHost(
            trigger: trigger,
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()
        let firstExecutions = await spy.waitForExecution(count: 1)
        #expect(firstExecutions == 1)
        #expect(placementEventCount == 1)
        #expect(spy.constructedAttributes.last?["noTargeting"] == nil)

        trigger.isTriggered = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.nilLayoutEvaluations == 0)

        user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        implementation.syncNoTargetingAfterConsentChange()

        trigger.isTriggered = true
        while pendingBarriers.isEmpty {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        let finishSecond = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishSecond()
        let secondExecutions = await spy.waitForExecution(count: 2)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.nilLayoutEvaluations == 0)
        #expect(secondExecutions == 2)
        #expect(placementEventCount == 2)
        #expect(spy.constructedAttributes.count == 2)
        #expect(spy.constructedAttributes.last?["noTargeting"] == "true")
        #expect(spy.constructedAttributes.last?["$NoTargeting"] == "true")
    }

    @MainActor @available(iOS 15, *)
    @Test func siblingConsentDenialClosesAndRepreparesVisibleAndHiddenSiblings() async throws {
        struct DualSiblingHost: View {
            @ObservedObject var triggerA: TriggerController
            @ObservedObject var triggerB: TriggerController
            let probeA: LayoutRenderProbe
            let probeB: LayoutRenderProbe
            let spyA: PlacementExecutionSpy
            let spyB: PlacementExecutionSpy

            var body: some View {
                VStack {
                    let layoutA = probeA.recordBodyEvaluation(
                        MPRoktLayout(
                            sdkTriggered: .constant(triggerA.isTriggered),
                            identifier: "shared_sibling_layout",
                            locationName: "SharedSlot",
                            attributes: ["email": "a@example.invalid", "orderId": "order-a"],
                            onEvent: { spyA.recordEvent($0) }
                        )
                    )
                    let evalA = probeA.bodyEvaluations
                    if let roktLayoutA = layoutA.roktLayout {
                        roktLayoutA
                            .frame(width: 1, height: 1)
                            .onAppear { probeA.recordAppear(generation: evalA) }
                    }

                    let layoutB = probeB.recordBodyEvaluation(
                        MPRoktLayout(
                            sdkTriggered: .constant(triggerB.isTriggered),
                            identifier: "shared_sibling_layout",
                            locationName: "SharedSlot",
                            attributes: ["email": "b@example.invalid", "orderId": "order-b"],
                            onEvent: { spyB.recordEvent($0) }
                        )
                    )
                    let evalB = probeB.bodyEvaluations
                    if let roktLayoutB = layoutB.roktLayout {
                        roktLayoutB
                            .frame(width: 1, height: 1)
                            .onAppear { probeB.recordAppear(generation: evalB) }
                    }
                }
            }
        }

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

        let probeA = LayoutRenderProbe()
        let probeB = LayoutRenderProbe()
        let spyA = PlacementExecutionSpy()
        let spyB = PlacementExecutionSpy()
        var constructedByOrder: [String: [[String: String]]] = [:]
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes, let orderId = attributes["orderId"] {
                        constructedByOrder[orderId, default: []].append(attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let triggerA = TriggerController(isTriggered: true)
        let triggerB = TriggerController(isTriggered: true)
        let host = UIHostingController(rootView: DualSiblingHost(
            triggerA: triggerA,
            triggerB: triggerB,
            probeA: probeA,
            probeB: probeB,
            spyA: spyA,
            spyB: spyB
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probeA.waitForAppear()
        _ = await probeB.waitForAppear()
        while spyA.executionCount < 1 || spyB.executionCount < 1 {
            while !pendingBarriers.isEmpty {
                pendingBarriers.removeFirst()()
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        #expect(spyA.executionCount == 1)
        #expect(spyB.executionCount == 1)

        // Hide sibling B while sibling A stays mounted and triggered, then deny consent.
        triggerB.isTriggered = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        user.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        implementation.syncNoTargetingAfterConsentChange()

        // Re-showing sibling B re-evaluates the host with the denied consent token: both the
        // visible sibling A and the re-shown sibling B invalidate and prepare opted-out attributes.
        triggerB.isTriggered = true
        while spyA.executionCount < 2 || spyB.executionCount < 2 {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            while !pendingBarriers.isEmpty {
                pendingBarriers.removeFirst()()
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        #expect(spyA.executionCount == 2)
        #expect(spyB.executionCount == 2)
        #expect(probeA.nilLayoutEvaluations == 0)
        #expect(probeB.nilLayoutEvaluations == 0)
        #expect(probeA.triggerWrites.isEmpty)
        #expect(probeB.triggerWrites.isEmpty)
        #expect(constructedByOrder["order-a"]?.last?["noTargeting"] == "true")
        #expect(constructedByOrder["order-a"]?.last?["$NoTargeting"] == "true")
        #expect(constructedByOrder["order-b"]?.last?["noTargeting"] == "true")
        #expect(constructedByOrder["order-b"]?.last?["$NoTargeting"] == "true")
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenStaysStableAcrossKitOwnIdentifyAndChangesOnUserSwitchOrConsent() async throws {
        let anonUser = LayoutIdentityUser(userID: 100, email: nil)
        let userB = LayoutIdentityUser(userID: 200, email: "new@example.invalid")
        let userC = LayoutIdentityUser(userID: 300, email: "other@example.invalid")
        let identity = LayoutIdentityClient(currentUser: anonUser)
        identity.onIdentify = { [weak identity] _, completion in
            identity?.currentUser = userB
            completion(nil, nil)
        }
        let owner = MPKitRokt()
        let profileUser = LayoutProfileUser(
            stored: ["firstname": "Ada"],
            userConsentState: makeGDPRConsentState(["targeted_advertising": true])
        )
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: [
            "accountId": "test_account_id",
            "consentMappingSDK": "[{\"map\":\"targeted_advertising\",\"value\":\"noTargeting\"}]"
        ])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let tokenBeforeIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-1"]
        )
        let siblingTokenBeforeIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "req-1"]
        )

        // The kit's own anonymous-to-identified identify moves currentUser 100 -> 200 without
        // changing the identifying layout's token, while invalidating other mounted layouts.
        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "req-1"]
            ) { _, _ in
                continuation.resume()
            }
        }
        let tokenAfterKitIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-2"]
        )
        let siblingTokenAfterKitIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "req-2"]
        )
        #expect(tokenAfterKitIdentify == tokenBeforeIdentify)
        #expect(siblingTokenAfterKitIdentify != siblingTokenBeforeIdentify)

        // Denying mapped consent changes the token.
        profileUser.userConsentState = makeGDPRConsentState(["targeted_advertising": false])
        let tokenAfterConsentDenial = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-3"]
        )
        #expect(tokenAfterConsentDenial != tokenAfterKitIdentify)

        // External user switch and logout each change the token.
        identity.currentUser = userC
        let tokenAfterUserSwitch = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-4"]
        )
        #expect(tokenAfterUserSwitch != tokenAfterConsentDenial)

        identity.currentUser = nil
        let tokenAfterLogout = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-5"]
        )
        #expect(tokenAfterLogout != tokenAfterUserSwitch)
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenChangesOnlyWhenTheSessionIDChanges() throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 100, email: nil))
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
        func token() -> MPRoktKitImplementation.LayoutInvalidationToken {
            MPRoktKitImplementation.layoutInvalidationToken(for: [:])
        }

        _ = implementation.setSession(sessionID: "session-1", sessionToken: "token-1", expiresAt: 4_102_444_800_000)
        let firstSession = token()

        // A refreshed token for the same session keeps layouts on screen.
        _ = implementation.setSession(sessionID: "session-1", sessionToken: "token-2", expiresAt: 4_102_444_800_000)
        #expect(token() == firstSession)
        _ = implementation.setSessionID("session-1")
        #expect(token() == firstSession)

        _ = implementation.setSession(sessionID: "session-2", sessionToken: "token-3", expiresAt: 4_102_444_800_000)
        let secondSession = token()
        #expect(secondSession != firstSession)

        _ = implementation.setSessionID("session-3")
        let thirdSession = token()
        #expect(thirdSession != secondSession)

        _ = implementation.clearSession()
        let cleared = token()
        #expect(cleared != thirdSession)

        // After a clear, handing back the earlier id starts a new session.
        _ = implementation.setSessionID("session-3")
        #expect(token() != cleared)
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenStaysStableWhenRenderRunsBeforeKitIdentifyCompletion() async throws {
        let anonUser = LayoutIdentityUser(userID: 100, email: nil)
        let userB = LayoutIdentityUser(userID: 200, email: "new@example.invalid")
        let userC = LayoutIdentityUser(userID: 300, email: "other@example.invalid")
        let identity = LayoutIdentityClient(currentUser: anonUser)
        var pendingCompletion: ((MPIdentityApiResult?, Error?) -> Void)?
        identity.onIdentify = { [weak identity] _, completion in
            // Mirrors core setting currentUser on the message queue before dispatching completion.
            identity?.currentUser = userB
            pendingCompletion = completion
        }
        let owner = MPKitRokt()
        let profileUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let tokenBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-1"]
        )
        let siblingBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "req-1"]
        )

        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "req-1"]
            ) { _, _ in
                continuation.resume()
            }
        }

        // Render happens after currentUser changed to 200 and before identify completion runs.
        let tokenMidIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-2"]
        )
        let siblingMidIdentify = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "req-2"]
        )
        #expect(tokenMidIdentify == tokenBefore)
        #expect(siblingMidIdentify != siblingBefore)

        // Completion runs after the render: token stays stable, and a later switch still bumps.
        let identifyResult = MPIdentityApiResult()
        identifyResult.user = userB
        identifyResult.previousUser = anonUser
        pendingCompletion?(identifyResult, nil)
        let tokenAfterCompletion = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-3"]
        )
        #expect(tokenAfterCompletion == tokenBefore)

        identity.currentUser = userC
        let tokenAfterSwitch = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "req-4"]
        )
        #expect(tokenAfterSwitch != tokenAfterCompletion)
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenStaysStableAcrossConcurrentAnonymousLayoutIdentifiesForSameEmail() async throws {
        let anonUser = LayoutIdentityUser(userID: 100, email: nil)
        let userB = LayoutIdentityUser(userID: 200, email: "new@example.invalid")
        let userC = LayoutIdentityUser(userID: 300, email: "other@example.invalid")
        let identity = LayoutIdentityClient(currentUser: anonUser)
        var pendingCompletions: [(MPIdentityApiResult?, Error?) -> Void] = []
        identity.onIdentify = { _, completion in
            pendingCompletions.append(completion)
        }
        let owner = MPKitRokt()
        let profileUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let tokenBefore1 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-1"]
        )
        let tokenBefore2 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-2"]
        )
        let siblingBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "sibling"]
        )

        // Two layouts prepare concurrently while currentUser is still anonymous MPID 100.
        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "layout-1"]
            ) { _, _ in
                continuation.resume()
            }
        }
        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "layout-2"]
            ) { _, _ in
                continuation.resume()
            }
        }
        #expect(pendingCompletions.count == 2)

        // Identify #1 moves currentUser from anon 100 to user 200 with email new@example.invalid.
        identity.currentUser = userB
        let result1 = MPIdentityApiResult()
        result1.user = userB
        result1.previousUser = anonUser
        pendingCompletions[0](result1, nil)

        // Identify #2 lands with previousUser = user 200 (now holding only the expected email).
        let result2 = MPIdentityApiResult()
        result2.user = userB
        result2.previousUser = userB
        pendingCompletions[1](result2, nil)

        let tokenAfter1 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-1"]
        )
        let tokenAfter2 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-2"]
        )
        let siblingAfter = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["requestid": "sibling"]
        )
        #expect(tokenAfter1 == tokenBefore1)
        #expect(tokenAfter2 == tokenBefore2)
        #expect(siblingAfter != siblingBefore)

        // A later external user switch still invalidates both layouts.
        identity.currentUser = userC
        let tokenAfterSwitch1 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-1"]
        )
        let tokenAfterSwitch2 = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-2"]
        )
        #expect(tokenAfterSwitch1 != tokenAfter1)
        #expect(tokenAfterSwitch2 != tokenAfter2)
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenBumpsWhenConcurrentIdentifyReportsDifferentPreviousAccount() async throws {
        let anonUser = LayoutIdentityUser(userID: 100, email: nil)
        let differentKnownUser = LayoutIdentityUser(userID: 150, email: "other@example.invalid")
        let userB = LayoutIdentityUser(userID: 200, email: "new@example.invalid")
        let identity = LayoutIdentityClient(currentUser: anonUser)
        var pendingCompletions: [(MPIdentityApiResult?, Error?) -> Void] = []
        identity.onIdentify = { _, completion in
            pendingCompletions.append(completion)
        }
        let owner = MPKitRokt()
        let profileUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        let tokenBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-1"]
        )

        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "layout-1"]
            ) { _, _ in
                continuation.resume()
            }
        }
        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid", "requestid": "layout-2"]
            ) { _, _ in
                continuation.resume()
            }
        }
        #expect(pendingCompletions.count == 2)

        identity.currentUser = userB
        let result1 = MPIdentityApiResult()
        result1.user = userB
        result1.previousUser = anonUser
        pendingCompletions[0](result1, nil)

        // If the second completion reports a different known account as previousUser, do not keep absorbing.
        let result2 = MPIdentityApiResult()
        result2.user = userB
        result2.previousUser = differentKnownUser
        pendingCompletions[1](result2, nil)

        let tokenAfter = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid", "requestid": "layout-1"]
        )
        #expect(tokenAfter != tokenBefore)
    }

    @MainActor @available(iOS 15, *)
    @Test func invalidationTokenBumpsOnKnownAccountIdentifyAndImperativeIdentify() async throws {
        let userA = LayoutIdentityUser(userID: 100, email: "old@example.invalid")
        let userB = LayoutIdentityUser(userID: 200, email: "new@example.invalid")
        let anonUser = LayoutIdentityUser(userID: 300, email: nil)
        let userD = LayoutIdentityUser(userID: 400, email: "imp@example.invalid")
        let identity = LayoutIdentityClient(currentUser: userA)
        let owner = MPKitRokt()
        let profileUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI = LayoutProfileKitAPI(user: profileUser)
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        // Known-account -> known-account identify from a layout invalidates mounted layouts.
        identity.onIdentify = { [weak identity] _, completion in
            identity?.currentUser = userB
            completion(nil, nil)
        }
        let knownLayoutBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid"]
        )
        let knownSiblingBefore = MPRoktKitImplementation.layoutInvalidationToken(for: [:])
        await withCheckedContinuation { continuation in
            MPRoktKitImplementation.prepareAttributesForLayout(
                ["email": "new@example.invalid"]
            ) { _, _ in
                continuation.resume()
            }
        }
        let knownLayoutAfter = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "new@example.invalid"]
        )
        let knownSiblingAfter = MPRoktKitImplementation.layoutInvalidationToken(for: [:])
        #expect(knownLayoutAfter != knownLayoutBefore)
        #expect(knownSiblingAfter != knownSiblingBefore)

        // Imperative selectPlacements identify from an anonymous user also invalidates layouts.
        identity.currentUser = anonUser
        let impLayoutBefore = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "imp@example.invalid"]
        )
        await withCheckedContinuation { continuation in
            identity.onIdentify = { [weak identity] _, completion in
                identity?.currentUser = userD
                completion(nil, nil)
                continuation.resume()
            }
            _ = implementation.selectPlacements(
                identifier: "Cart",
                attributes: ["email": "imp@example.invalid"],
                embeddedViews: nil,
                config: nil,
                onEvent: nil,
                filteredUser: profileUser,
                options: nil,
                screenViewId: nil
            )
        }
        let impLayoutAfter = MPRoktKitImplementation.layoutInvalidationToken(
            for: ["email": "imp@example.invalid"]
        )
        #expect(impLayoutAfter != impLayoutBefore)
    }

    @MainActor @available(iOS 15, *)
    @Test func sessionChangeWhileHiddenRepreparesFreshAttributesOnNextTrigger() async throws {
        let identity = LayoutIdentityClient()
        let owner1 = MPKitRokt()
        let user1 = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPI1 = LayoutProfileKitAPI(user: user1)
        let implementation1 = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation1.setContext(owner: owner1, kitAPI: kitAPI1)
        let status1 = implementation1.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status1.returnCode == .success)

        let owner2 = MPKitRokt()
        let user2 = LayoutProfileUser(stored: ["firstname": "Grace"])
        let kitAPI2 = LayoutProfileKitAPI(user: user2)
        let implementation2 = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation2.setContext(owner: owner2, kitAPI: kitAPI2)

        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation1.afterPendingAttributeWrites = nil
            implementation1.filterUserAttributes = nil
            implementation2.afterPendingAttributeWrites = nil
            implementation2.filterUserAttributes = nil
            implementation1.stop()
            implementation2.stop()
            withExtendedLifetime((owner1, kitAPI1, owner2, kitAPI2)) {}
        }

        let probe = LayoutRenderProbe()
        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation1.filterUserAttributes = { _, _ in nil }
        implementation1.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }
        implementation2.filterUserAttributes = { _, _ in nil }
        implementation2.afterPendingAttributeWrites = { completion in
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

        let trigger = TriggerController(isTriggered: true)
        let host = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: trigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: probe,
            spy: spy
        ))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        host.view.layoutIfNeeded()

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()
        let firstExecutions = await spy.waitForExecution(count: 1)
        #expect(firstExecutions == 1)
        #expect(placementEventCount == 1)
        #expect(spy.constructedAttributes.last?["firstname"] == "Ada")

        // Hide the placement, switch workspace/session while hidden, then re-trigger.
        trigger.isTriggered = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(probe.nilLayoutEvaluations == 0)

        implementation1.stop()
        let status2 = implementation2.didFinishLaunching(configuration: ["accountId": "test_account_id_2"])
        #expect(status2.returnCode == .success)

        trigger.isTriggered = true
        while pendingBarriers.isEmpty {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        let finishSecond = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishSecond()
        let secondExecutions = await spy.waitForExecution(count: 2)

        #expect(pendingBarriers.isEmpty)
        #expect(probe.nilLayoutEvaluations == 0)
        #expect(probe.triggerWrites.isEmpty)
        #expect(secondExecutions == 2)
        #expect(placementEventCount == 2)
        #expect(spy.constructedAttributes.count == 2)
        #expect(spy.constructedAttributes.last?["firstname"] == "Grace")
    }

    @MainActor @available(iOS 15, *)
    @Test func stoppingWorkspaceACancelsPendingPreparationInAWithoutCancellingWorkspaceB() async throws {
        let identity = LayoutIdentityClient()
        let ownerA = MPKitRokt()
        let userA = LayoutProfileUser(stored: ["firstname": "Ada"])
        let kitAPIA = LayoutProfileKitAPI(user: userA)
        let implementationA = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementationA.setContext(owner: ownerA, kitAPI: kitAPIA)
        let statusA = implementationA.didFinishLaunching(configuration: ["accountId": "workspace_a"])
        #expect(statusA.returnCode == .success)

        let ownerB = MPKitRokt()
        let userB = LayoutProfileUser(stored: ["firstname": "Grace"])
        let kitAPIB = LayoutProfileKitAPI(user: userB)
        let implementationB = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementationB.setContext(owner: ownerB, kitAPI: kitAPIB)

        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementationA.afterPendingAttributeWrites = nil
            implementationA.filterUserAttributes = nil
            implementationB.afterPendingAttributeWrites = nil
            implementationB.filterUserAttributes = nil
            implementationA.stop()
            implementationB.stop()
            withExtendedLifetime((ownerA, kitAPIA, ownerB, kitAPIB)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        var pendingBarriersA: [() -> Void] = []
        implementationA.filterUserAttributes = { _, _ in nil }
        implementationA.afterPendingAttributeWrites = { completion in
            pendingBarriersA.append(completion)
        }

        var pendingBarriersB: [() -> Void] = []
        implementationB.filterUserAttributes = { _, _ in nil }
        implementationB.afterPendingAttributeWrites = { completion in
            pendingBarriersB.append(completion)
        }

        let layoutA = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "workspace_a_layout",
            attributes: [:]
        )
        _ = layoutA
        let preparerA = try #require(capturedPreparer)

        var resultA: [String: String]? = ["sentinel": "pending"]
        var completedACount = 0
        preparerA { attributes in
            resultA = attributes
            completedACount += 1
        }
        #expect(pendingBarriersA.count == 1)
        #expect(completedACount == 0)

        // Advance workspace A's epoch range while its preparation is still held, then switch to workspace B.
        _ = implementationA.setSessionID("session-a")

        let statusB = implementationB.didFinishLaunching(configuration: ["accountId": "workspace_b"])
        #expect(statusB.returnCode == .success)

        capturedPreparer = nil
        let layoutB = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "workspace_b_layout",
            attributes: [:]
        )
        _ = layoutB
        let preparerB = try #require(capturedPreparer)

        var resultB: [String: String]?
        var completedBCount = 0
        preparerB { attributes in
            resultB = attributes
            completedBCount += 1
        }
        #expect(pendingBarriersB.count == 1)
        #expect(completedBCount == 0)

        // Stopping workspace A completes A's pending preparation with nil and leaves B pending.
        implementationA.stop()
        #expect(completedACount == 1)
        #expect(resultA == nil)
        #expect(completedBCount == 0)

        // Releasing B's barrier completes B with workspace B's attributes; releasing A's stale barrier is a no-op.
        let finishB = try #require(pendingBarriersB.first)
        pendingBarriersB.removeFirst()
        finishB()
        #expect(completedBCount == 1)
        #expect(resultB?["firstname"] == "Grace")

        let finishA = try #require(pendingBarriersA.first)
        pendingBarriersA.removeFirst()
        finishA()
        #expect(completedACount == 1)
        #expect(resultA == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func retainedLayoutDoesNotReplayCapturedAttributesAfterAccountSwitch() async throws {
        let userA = LayoutIdentityUser(userID: 123, stored: ["firstname": "Ada"])
        let userB = LayoutIdentityUser(userID: 456, stored: ["firstname": "Grace"])
        let identity = LayoutIdentityClient(currentUser: userA)
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        let retainedWithAttrs = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "account_switch_layout",
            attributes: ["email": "usera@example.invalid"]
        )
        _ = retainedWithAttrs
        let attrPreparer = try #require(capturedPreparer)

        // Switch from user A (123) to user B (456) and re-trigger the retained layout.
        identity.currentUser = userB
        let attrResult: [String: String]? = await withCheckedContinuation { continuation in
            attrPreparer { attributes in
                continuation.resume(returning: attributes)
            }
        }
        #expect(attrResult == nil)
        #expect(identity.identifyCount == 0)

        // Empty-attribute retained layouts remain user-independent and still prepare after switching.
        capturedPreparer = nil
        identity.currentUser = userA
        let retainedEmpty = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "account_switch_empty_layout",
            attributes: [:]
        )
        _ = retainedEmpty
        let emptyPreparer = try #require(capturedPreparer)

        identity.currentUser = userB
        let emptyResult: [String: String]? = await withCheckedContinuation { continuation in
            emptyPreparer { attributes in
                continuation.resume(returning: attributes)
            }
        }
        #expect(emptyResult != nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutDeferredPreparationPreservesStoredAttributeWhenCallerPassesEmpty() async throws {
        let identity = LayoutIdentityClient(
            currentUser: LayoutIdentityUser(userID: 123, stored: ["tier": "gold"])
        )
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["tier": "gold"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        implementation.filterUserAttributes = { attributes, user in
            user.userAttributes.merging(attributes) { _, call in call }
        }
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }

        let layout = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "blank_tier_layout",
            attributes: ["tier": ""]
        )
        _ = layout
        let preparer = try #require(capturedPreparer)

        let prepared: [String: String]? = await withCheckedContinuation { continuation in
            preparer { attributes in
                continuation.resume(returning: attributes)
            }
        }

        #expect(prepared?["tier"] == "gold")
    }

    @MainActor @available(iOS 15, *)
    @Test func retainedLayoutStillPreparesAfterItsOwnIdentifyChangesTheMPID() async throws {
        let anonymous = LayoutIdentityUser(userID: 123, email: nil, stored: ["firstname": "Ada"])
        let identity = LayoutIdentityClient(currentUser: anonymous)
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: ["firstname": "Ada"]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        let retained = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "own_identify_layout",
            attributes: ["email": "ada@example.com"]
        )
        _ = retained
        let preparer = try #require(capturedPreparer)

        // First show identifies in the background; that identify resolves to a new MPID that holds
        // the email this layout passed, and the next show must still prepare.
        #expect(await prepare(preparer) != nil)
        #expect(identity.identifyCount == 1)
        identity.currentUser = LayoutIdentityUser(userID: 456, email: "ada@example.com", stored: ["firstname": "Ada"])
        #expect(await prepare(preparer) != nil)

        // A different known account must still not receive this layout's attributes.
        identity.currentUser = LayoutIdentityUser(userID: 789, email: "grace@example.com")
        #expect(await prepare(preparer) == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func retainedLayoutWithoutEmailFollowsLoginOnlyFromAnAnonymousMount() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 123, email: nil))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        let anonymousMount = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "anonymous_mount_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = anonymousMount
        let anonymousPreparer = try #require(capturedPreparer)
        identity.currentUser = LayoutIdentityUser(userID: 456, email: "ada@example.com")
        #expect(await prepare(anonymousPreparer) != nil)
        #expect(await prepare(anonymousPreparer) != nil)

        // Once account A has received them, a later switch to account B must not.
        identity.currentUser = LayoutIdentityUser(userID: 789, email: "grace@example.com")
        #expect(await prepare(anonymousPreparer) == nil)
        identity.currentUser = LayoutIdentityUser(userID: 456, email: "ada@example.com")
        #expect(await prepare(anonymousPreparer) != nil)

        capturedPreparer = nil
        let knownMount = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "known_mount_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = knownMount
        let knownPreparer = try #require(capturedPreparer)
        identity.currentUser = LayoutIdentityUser(userID: 789, email: "grace@example.com")
        #expect(await prepare(knownPreparer) == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func optedOutLayoutSkipsPreparationAndCompletesWithNil() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 123, email: nil))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let originalOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = originalOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        let layout = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "opted_out_layout",
            attributes: ["email": "ada@example.com"]
        )
        _ = layout
        let preparer = try #require(capturedPreparer)

        MParticle.sharedInstance().optOut = true
        #expect(await prepare(preparer) == nil)
        #expect(identity.identifyCount == 0)

        MParticle.sharedInstance().optOut = false
        #expect(await prepare(preparer) != nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func layoutOptedOutDuringAttributePreparationCompletesWithNil() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 123, email: "ada@example.com"))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let originalOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = originalOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.afterPendingAttributeWrites = nil
            implementation.filterUserAttributes = nil
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = nil
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let layout = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "opt_out_mid_prepare_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = layout
        let preparer = try #require(capturedPreparer)

        MParticle.sharedInstance().optOut = false
        var prepared: [String: String]? = ["sentinel": "1"]
        var completed = false
        preparer { attributes in
            prepared = attributes
            completed = true
        }
        let finish = try #require(pendingBarriers.first)
        MParticle.sharedInstance().optOut = true
        finish()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(completed)
        #expect(prepared == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func preparedLayoutOptedOutBeforeRetriggerDisablesTriggeredBinding() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 123, email: "ada@example.com"))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        let originalOptOut = MParticle.sharedInstance().optOut
        defer {
            MParticle.sharedInstance().optOut = originalOptOut
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedSdkTriggered: Binding<Bool>?
        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedSdkTriggered = sdkTriggered
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        var isTriggered = true
        let layout = MPRoktLayout(
            sdkTriggered: Binding(get: { isTriggered }, set: { isTriggered = $0 }),
            identifier: "prepared_then_opted_out_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = layout
        let sdkTriggered = try #require(capturedSdkTriggered)
        let preparer = try #require(capturedPreparer)

        MParticle.sharedInstance().optOut = false
        #expect(sdkTriggered.wrappedValue)
        #expect(await prepare(preparer) != nil)

        MParticle.sharedInstance().optOut = true
        #expect(!sdkTriggered.wrappedValue)
        isTriggered = false
        isTriggered = true
        #expect(!sdkTriggered.wrappedValue)
        #expect(await prepare(preparer) == nil)

        sdkTriggered.wrappedValue = false
        #expect(!isTriggered)
        sdkTriggered.wrappedValue = true
        #expect(isTriggered)
        #expect(!sdkTriggered.wrappedValue)

        MParticle.sharedInstance().optOut = false
        #expect(sdkTriggered.wrappedValue)
    }

    @MainActor @available(iOS 15, *)
    @Test func retainedLayoutCreatedBeforeTheKitIsActiveBindsToItsFirstPreparedUser() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 456, email: "ada@example.com"))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        // Mounted before the kit is active, so no user is known yet.
        let earlyMount = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "early_mount_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = earlyMount
        let preparer = try #require(capturedPreparer)

        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        #expect(await prepare(preparer) != nil)

        identity.currentUser = LayoutIdentityUser(userID: 789, email: "grace@example.com")
        #expect(await prepare(preparer) == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func retainedLayoutBecomesKnownWhenItsUserSignsInWithoutChangingTheMPID() async throws {
        let identity = LayoutIdentityClient(currentUser: LayoutIdentityUser(userID: 123, email: nil))
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        func prepare(_ preparer: (@escaping ([String: String]?) -> Void) -> Void) async -> [String: String]? {
            await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        let layout = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "same_mpid_login_layout",
            attributes: ["cartvalue": "10"]
        )
        _ = layout
        let preparer = try #require(capturedPreparer)
        #expect(await prepare(preparer) != nil)

        // The same MPID gains a known identity, so this is now a known account.
        identity.currentUser = LayoutIdentityUser(userID: 123, email: "ada@example.com")
        #expect(await prepare(preparer) != nil)

        identity.currentUser = LayoutIdentityUser(userID: 789, email: "grace@example.com")
        #expect(await prepare(preparer) == nil)
    }

    @MainActor @available(iOS 15, *)
    @Test func queuedRefreshCancelledBehindARunningRequestIsNotLogged() async throws {
        let identity = LayoutIdentityClient()
        let owner = MPKitRokt()
        let kitAPI = LayoutProfileKitAPI(user: LayoutProfileUser(stored: [:]))
        let implementation = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: identity)
        implementation.setContext(owner: owner, kitAPI: kitAPI)
        let status = implementation.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        let originalMakeRoktLayout = MPRoktLayout.makeRoktLayout
        defer {
            MPRoktLayout.makeRoktLayout = originalMakeRoktLayout
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var loggedAttributes: [[String: String]] = []
        let logEvent = try #require(class_getInstanceMethod(MParticle.self, NSSelectorFromString("logEvent:")))
        let captureEvent: @convention(block) (AnyObject, MPBaseEvent) -> Void = { _, event in
            if let event = event as? MPEvent, event.name == "selectPlacements" {
                loggedAttributes.append((event.customAttributes as? [String: String]) ?? [:])
            }
        }
        let eventStub = imp_implementationWithBlock(captureEvent)
        let originalLogEvent = method_setImplementation(logEvent, eventStub)
        defer {
            method_setImplementation(logEvent, originalLogEvent)
            imp_removeBlock(eventStub)
        }

        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        var capturedOnEvent: ((RoktEvent) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedPreparer = prepare
            capturedOnEvent = onEvent
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
        }
        let retained = MPRoktLayout(
            sdkTriggered: .constant(true),
            identifier: "queued_refresh_layout",
            attributes: ["requestid": "req"]
        )
        _ = retained
        let preparer = try #require(capturedPreparer)
        let onEvent = try #require(capturedOnEvent)
        func prepare() async {
            let _: [String: String]? = await withCheckedContinuation { continuation in
                preparer { continuation.resume(returning: $0) }
            }
        }

        // Request A is prepared and starts running.
        await prepare()
        onEvent(RoktEvent.ShowLoadingIndicator())
        #expect(loggedAttributes.count == 1)

        // Request B is prepared after a re-trigger but is queued behind A and then cancelled;
        // A's late completion and failure must not log B's attributes.
        await prepare()
        onEvent(RoktEvent.HideLoadingIndicator())
        onEvent(RoktEvent.PlacementFailure(identifier: nil))
        #expect(loggedAttributes.count == 1)

        // A later request that does start is logged once; a request rejected before starting is
        // logged as its own attempt.
        await prepare()
        onEvent(RoktEvent.ShowLoadingIndicator())
        onEvent(RoktEvent.PlacementReady(identifier: nil))
        onEvent(RoktEvent.HideLoadingIndicator())
        #expect(loggedAttributes.count == 2)
        await prepare()
        onEvent(RoktEvent.HideLoadingIndicator())
        onEvent(RoktEvent.PlacementFailure(identifier: nil))
        #expect(loggedAttributes.count == 3)
    }

    @MainActor @available(iOS 15, *)
    @Test func remountAfterAttributeChangePreparesFreshAttributes() async throws {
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

        let spy = PlacementExecutionSpy()
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
        }
        var pendingBarriers: [() -> Void] = []
        implementation.filterUserAttributes = { _, _ in nil }
        implementation.afterPendingAttributeWrites = { completion in
            pendingBarriers.append(completion)
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.isHidden = false
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }

        let firstProbe = LayoutRenderProbe()
        let firstTrigger = TriggerController(isTriggered: true)
        let firstHost = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: firstTrigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: firstProbe,
            spy: spy
        ))
        window.rootViewController = firstHost
        firstHost.view.layoutIfNeeded()

        _ = await firstProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFirst = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFirst()
        let firstExecutions = await spy.waitForExecution(count: 1)
        #expect(firstExecutions == 1)
        #expect(spy.constructedAttributes.last?["firstname"] == "Ada")

        // Unmount the first screen, change a user attribute, then remount with sdkTriggered=false -> true.
        window.rootViewController = nil
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        user.stored["firstname"] = "Grace"
        implementation.syncNoTargetingAfterIdentityChange(user)

        let secondProbe = LayoutRenderProbe()
        let secondTrigger = TriggerController(isTriggered: false)
        let secondHost = UIHostingController(rootView: TriggeredLayoutHost(
            trigger: secondTrigger,
            attributes: ["email": "fresh@example.invalid"],
            probe: secondProbe,
            spy: spy
        ))
        window.rootViewController = secondHost
        secondHost.view.layoutIfNeeded()
        _ = await secondProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        secondTrigger.isTriggered = true
        secondHost.view.setNeedsLayout()
        secondHost.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        let finishSecond = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishSecond()
        let secondExecutions = await spy.waitForExecution(count: 2)

        #expect(pendingBarriers.isEmpty)
        #expect(secondExecutions == 2)
        #expect(spy.constructedAttributes.last?["firstname"] == "Grace")
    }

    @MainActor @available(iOS 15, *)
    @Test func loadingIndicatorAfterPlacementReadyDoesNotLogDuplicateSelectPlacementsEvent() async throws {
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
            implementation.stop()
            withExtendedLifetime((owner, kitAPI)) {}
        }

        var capturedOnEvent: ((RoktEvent) -> Void)?
        var capturedPreparer: ((@escaping ([String: String]?) -> Void) -> Void)?
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            capturedOnEvent = onEvent
            capturedPreparer = prepare
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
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

        var isTriggered = true
        let binding = Binding(get: { isTriggered }, set: { isTriggered = $0 })
        let layout = MPRoktLayout(
            sdkTriggered: binding,
            identifier: "purchase_layout",
            attributes: ["email": "fresh@example.invalid"]
        )
        #expect(layout.roktLayout != nil)
        let onEvent = try #require(capturedOnEvent)
        // The SDK only executes after preparation completes, so prepare before delivering events.
        let preparer = try #require(capturedPreparer)
        let _: [String: String]? = await withCheckedContinuation { continuation in
            preparer { continuation.resume(returning: $0) }
        }

        // Initial placement load followed by a forward-payment purchase loading indicator pair.
        onEvent(RoktEvent.ShowLoadingIndicator())
        onEvent(RoktEvent.HideLoadingIndicator())
        onEvent(RoktEvent.PlacementReady(identifier: "purchase_layout"))
        onEvent(RoktEvent.ShowLoadingIndicator())
        onEvent(RoktEvent.HideLoadingIndicator())

        #expect(placementEventCount == 1)

        // A subsequent trigger render creates a fresh attempt handler that logs the next placement.
        isTriggered = true
        let retriggeredLayout = MPRoktLayout(
            sdkTriggered: binding,
            identifier: "purchase_layout",
            attributes: ["email": "fresh@example.invalid"]
        )
        #expect(retriggeredLayout.roktLayout != nil)
        let secondOnEvent = try #require(capturedOnEvent)
        let secondPreparer = try #require(capturedPreparer)
        let _: [String: String]? = await withCheckedContinuation { continuation in
            secondPreparer { continuation.resume(returning: $0) }
        }

        secondOnEvent(RoktEvent.ShowLoadingIndicator())
        #expect(placementEventCount == 2)
    }

    @Test func inactiveImplementationSyncDoesNotAdvanceActiveAttributeEpoch() {
        let activeOwner = MPKitRokt()
        let activeUser = LayoutProfileUser(stored: ["firstname": "Ada"])
        let activeKitAPI = LayoutProfileKitAPI(user: activeUser)
        let activeImpl = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: LayoutIdentityClient())
        activeImpl.setContext(owner: activeOwner, kitAPI: activeKitAPI)
        let status = activeImpl.didFinishLaunching(configuration: ["accountId": "test_account_id"])
        #expect(status.returnCode == .success)
        defer {
            activeImpl.stop()
            withExtendedLifetime((activeOwner, activeKitAPI)) {}
        }

        let epochBefore = MPRoktKitImplementation.activeLayoutState().attributeEpoch

        let inactiveIdentityUser = LayoutIdentityUser(userID: 123, stored: [:])
        let inactiveIdentity = LayoutIdentityClient(currentUser: inactiveIdentityUser)
        let inactiveUser = LayoutProfileUser(stored: [:])
        let inactiveKitAPI = LayoutProfileKitAPI(user: inactiveUser)
        let inactiveOwner = MPKitRokt()
        let inactiveImpl = MPRoktKitImplementation(roktClient: LayoutRoktClient(), identityClient: inactiveIdentity)
        inactiveImpl.setContext(owner: inactiveOwner, kitAPI: inactiveKitAPI)
        inactiveImpl.configuration = [
            "accountId": "other_account",
            "consentMappingSDK": "[{\"map\":\"targeted_advertising\",\"value\":\"noTargeting\"}]"
        ]
        inactiveImpl.syncNoTargetingAfterIdentityChange(inactiveUser)
        inactiveImpl.syncNoTargetingAfterConsentChange()
        withExtendedLifetime((inactiveOwner, inactiveKitAPI)) {}

        #expect(MPRoktKitImplementation.activeLayoutState().attributeEpoch == epochBefore)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        _ = await probe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        #expect(spy.executionCount == 0)

        // Clear the session while preparation is still in flight so the stale completion is dropped.
        _ = implementation.clearSession()
        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(probe.triggerWrites.isEmpty)
        #expect(spy.executionCount == 0)
        #expect(spy.constructedAttributes.isEmpty)
        #expect(pendingBarriers.isEmpty)

        // Mount a fresh host in the new session and verify it prepares and executes cleanly.
        let freshProbe = LayoutRenderProbe()
        let freshHost = UIHostingController(rootView: BodyStyleLayoutHost(
            sdkTriggered: true,
            probe: freshProbe,
            spy: spy
        ))
        window.rootViewController = freshHost
        freshHost.view.layoutIfNeeded()
        _ = await freshProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        let finishFresh = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finishFresh()
        let observedExecutions = await spy.waitForExecution(count: 1)
        #expect(observedExecutions == 1)
        #expect(freshProbe.triggerWrites.isEmpty)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        spy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        let appearedGeneration = await probe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)

        let finish = try #require(pendingBarriers.first)
        pendingBarriers.removeFirst()
        finish()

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
        #expect(probe.triggerWrites.isEmpty)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        firstSpy.recordConstruction(attributes: attributes)
                        secondSpy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        _ = await firstProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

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

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let observedExecutions = await secondSpy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(secondProbe.triggerWrites.isEmpty)
        #expect(observedExecutions == 1)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            originalMakeRoktLayout(sdkTriggered, identifier, location, token, { completion in
                prepare { attributes in
                    if let attributes {
                        activeSpy.recordConstruction(attributes: attributes)
                    }
                    completion(attributes)
                }
            }, config, options, onEvent)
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

        _ = await firstProbe.waitForAppear()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(firstSpy.constructedAttributes.last?["noTargeting"] == nil)
        #expect(firstSpy.constructedAttributes.last?["$NoTargeting"] == nil)
        #expect(pendingBarriers.isEmpty)

        // Deny mapped consent while the first layout remains mounted and before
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

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let observedExecutions = await secondSpy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(secondProbe.triggerWrites.isEmpty)
        #expect(observedExecutions == 1)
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
        MPRoktLayout.makeRoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
            if let onEvent {
                retainedEventCallbacks.append(onEvent)
            }
            return originalMakeRoktLayout(
                sdkTriggered, identifier, location, token, prepare, config, options, onEvent
            )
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

            _ = await firstProbe.waitForAppear()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(pendingBarriers.count == 1)
            pendingBarriers.removeFirst()()

            let firstExecutions = await firstSpy.waitForExecution(count: 1)
            #expect(placementEventCount == 1)
            #expect(firstExecutions == 1)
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

        let appearedGeneration = await secondProbe.waitForAppear()
        #expect(appearedGeneration == 1)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(pendingBarriers.count == 1)
        pendingBarriers.removeFirst()()

        let secondExecutions = await secondSpy.waitForExecution(count: 1)

        #expect(pendingBarriers.isEmpty)
        #expect(secondProbe.triggerWrites.isEmpty)
        #expect(placementEventCount == 2)
        #expect(secondExecutions == 1)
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
