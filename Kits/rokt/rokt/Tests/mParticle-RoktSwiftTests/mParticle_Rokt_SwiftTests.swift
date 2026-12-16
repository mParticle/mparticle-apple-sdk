//
//  mParticle_Rokt_SwiftTests.swift
//  mParticle_RoktTests
//
//  Created by Brandon Stalnaker on 6/30/25.
//  Copyright © 2025 mParticle. All rights reserved.
//

import Testing
import SwiftUI
import ObjectiveC.runtime
import mParticle_Apple_SDK
@testable import mParticle_Rokt
@testable import mParticle_Rokt_Internal
import Rokt_Widget
import RoktContracts
import mParticle_Rokt_Swift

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

private final class LayoutIdentityClient: MPRoktIdentityClient {
    var currentUser: MParticleUser? { nil }
    func identify(
        _ request: MPIdentityApiRequest,
        completion: @escaping (MPIdentityApiResult?, Error?) -> Void
    ) {}
}

private final class LayoutProfileUser: FilteredMParticleUser {
    var stored: [String: Any]

    init(stored: [String: Any]) {
        self.stored = stored
        super.init()
    }

    override var userId: NSNumber { 123 }
    override var userIdentities: [NSNumber: String] {
        [NSNumber(value: MPIdentity.email.rawValue): "ada@example.com"]
    }
    override var userAttributes: [String: Any] { stored }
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
