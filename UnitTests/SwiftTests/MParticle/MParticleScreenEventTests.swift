import XCTest
import mParticle_Apple_SDK

final class MParticleScreenEventTests: MParticleTestBase {
    private final class DeferredMessageExecutor: ExecutorMock {
        var pendingMessageBlocks: [() -> Void] = []

        override func execute(onMessage block: (() -> Void)!) {
            executeOnMessageQueueAsync = true
            pendingMessageBlocks.append(block)
        }
    }
    
    func test_logScreenEvent_blocksEvent_whenFilterReturnsNil() {
        mparticle.logScreenEvent(event)
        
        XCTAssertTrue(executor.executeOnMessageQueueAsync)
        
        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, event.name)
        XCTAssertEqual(backendController.logScreenEventParam?.type, event.type)
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes as? [String: String], keyValueDict)
        XCTAssertNotNil(backendController.logScreenCompletionHandler)
        
        backendController.logScreenCompletionHandler?(event, .success)
        
        assertReceivedMessage("Blocked screen event from kits", event: event)
    }
    
    func test_logScreenEvent_executesFullFlow_whenFilterReturnsEvent() {
        dataPlanFilter.transformEventForScreenEventReturnValue = event
        
        mparticle.logScreenEvent(event)
        
        XCTAssertTrue(executor.executeOnMessageQueueAsync)
        
        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, event.name)
        XCTAssertEqual(backendController.logScreenEventParam?.type, event.type)
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes as? [String: String], keyValueDict)
        XCTAssertNotNil(backendController.logScreenCompletionHandler)
        
        backendController.logScreenCompletionHandler?(event, .success)
        
        assertReceivedMessage("Logged screen event", event: event)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventCalled)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventScreenEventParam === event)
        XCTAssertTrue(executor.executeOnMainAsync)
        XCTAssertTrue(kitContainer.forwardSDKCallCalled)
        XCTAssertEqual(kitContainer.forwardSDKCallSelectorParam?.description, "logScreen:")
        XCTAssertTrue(kitContainer.forwardSDKCallEventParam === event)
        XCTAssertNil(kitContainer.forwardSDKCallParametersParam)
        XCTAssertEqual(kitContainer.forwardSDKCallMessageTypeParam, .screenView)
        XCTAssertNil(kitContainer.forwardSDKCallUserInfoParam)
    }

    func test_logScreenEvent_snapshotsAttributesBeforeMessageQueueRuns() {
        let deferredExecutor = DeferredMessageExecutor()
        mparticle.setExecutor(deferredExecutor)
        state.mintOrAdoptScreenViewIdHandler = { $0 }

        let screenEvent = MPEvent(name: "Checkout", type: .navigation)!
        screenEvent.customAttributes = [
            "screen_view_id": "screen-id-A",
            "step": "initial"
        ]

        mparticle.logScreenEvent(screenEvent)

        screenEvent.customAttributes = ["screen_view_id": "screen-id-B", "step": "replaced"]

        XCTAssertEqual(deferredExecutor.pendingMessageBlocks.count, 1)
        deferredExecutor.pendingMessageBlocks.first?()

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenViewIdParam, "screen-id-A")
        XCTAssertEqual(
            backendController.logScreenEventParam?.customAttributes?["screen_view_id"] as? String,
            "screen-id-A"
        )
        XCTAssertEqual(
            backendController.logScreenEventParam?.customAttributes?["step"] as? String,
            "initial"
        )
    }
    
    func test_logScreen_logsError_andReturns_whenScreenNameIsEmpty() {
        mparticle.logScreen("", eventInfo: event.customAttributes)
        
        assertReceivedMessage("Screen name is required.")
        XCTAssertFalse(backendController.eventWithNameCalled)
        XCTAssertFalse(executor.executeOnMessageQueueAsync)
        XCTAssertFalse(backendController.logScreenCalled)
    }
    
    func test_logScreen_callsLogScreenEvent_whenEventExists() {
        backendController.eventWithNameReturnValue = event
        dataPlanFilter.transformEventForScreenEventReturnValue = event
        
        mparticle.logScreen(event.name, eventInfo: event.customAttributes)
        
        XCTAssertTrue(backendController.eventWithNameCalled)
        XCTAssertEqual(backendController.eventWithNameEventNameParam, testName)
        
        XCTAssertTrue(executor.executeOnMessageQueueAsync)
        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertNotNil(backendController.logScreenCompletionHandler)
        backendController.logScreenCompletionHandler!(event, .success)
        
        assertReceivedMessage("Logged screen event", event: event)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventCalled)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventScreenEventParam === event)
        XCTAssertTrue(executor.executeOnMainAsync)
        XCTAssertTrue(kitContainer.forwardSDKCallCalled)
        XCTAssertEqual(kitContainer.forwardSDKCallSelectorParam?.description, "logScreen:")
        XCTAssertTrue(kitContainer.forwardSDKCallEventParam === event)
        XCTAssertNil(kitContainer.forwardSDKCallParametersParam)
        XCTAssertEqual(kitContainer.forwardSDKCallMessageTypeParam, .screenView)
        XCTAssertNil(kitContainer.forwardSDKCallUserInfoParam)
    }
    
    func test_logScreen_createsNavigationEvent_whenNoExistingEventFound() {
        backendController.eventWithNameReturnValue = nil
        let mockMPNavEvent = MPEvent(name: testName, type: .navigation)!
        mockMPNavEvent.customAttributes = keyValueDict
        mockMPNavEvent.shouldUploadEvent = true
        
        dataPlanFilter.transformEventForScreenEventReturnValue = mockMPNavEvent
        
        mparticle.logScreen(testName, eventInfo: keyValueDict, shouldUploadEvent: true)
        
        XCTAssertTrue(backendController.eventWithNameCalled)
        XCTAssertEqual(backendController.eventWithNameEventNameParam, testName)
        
        XCTAssertTrue(executor.executeOnMessageQueueAsync)
        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertNotNil(backendController.logScreenCompletionHandler)
        backendController.logScreenCompletionHandler!(mockMPNavEvent, .success)
        
        assertReceivedMessage("Logged screen event", event: mockMPNavEvent)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventCalled)
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventScreenEventParam === mockMPNavEvent)
        XCTAssertTrue(executor.executeOnMainAsync)
        XCTAssertTrue(kitContainer.forwardSDKCallCalled)
        XCTAssertEqual(kitContainer.forwardSDKCallSelectorParam?.description, "logScreen:")
        XCTAssertTrue(kitContainer.forwardSDKCallEventParam === mockMPNavEvent)
        XCTAssertNil(kitContainer.forwardSDKCallParametersParam)
        XCTAssertEqual(kitContainer.forwardSDKCallMessageTypeParam, .screenView)
        XCTAssertNil(kitContainer.forwardSDKCallUserInfoParam)
    }
    
    func test_logScreenCallback_logsMessage_whenDataFilterIsNil() {
        mparticle.dataPlanFilter = nil
        XCTAssertNil(mparticle.dataPlanFilter)
        mparticle.logScreenCallback(event, execStatus: .success)
        
        assertReceivedMessage("Logged screen event", event: event)
    }
    
    func test_logScreenCallback_blocksEvent_whenFilterReturnsNil() {
        mparticle.logScreenCallback(event, execStatus: .success)
        
        XCTAssertTrue(dataPlanFilter.transformEventForScreenEventCalled)
        XCTAssertEqual(dataPlanFilter.transformEventForScreenEventScreenEventParam, event)
        
        assertReceivedMessage("Blocked screen event from kits", event: event)
        
    }

    func test_logScreenEvent_nativeManualCallLatchesManualScreenLogging() {
        state.optOut = false

        mparticle.logScreenEvent(event)

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 1)
        XCTAssertTrue(state.isManualScreenLoggingLatched())
    }

#if os(iOS)
    func test_handleWebviewCommand_bridgePageViewDoesNotLatchManualScreenLogging() {
        state.optOut = false

        let dictionary: [String: Any] = [
            "EventDataType": 3,
            "EventName": "WebViewPage",
            "EventCategory": MPEventType.navigation.rawValue
        ]
        mparticle.handleWebviewCommand("logEvent", dictionary: dictionary)

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, "WebViewPage")
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 0)
        XCTAssertFalse(state.isManualScreenLoggingLatched())
    }
#endif

    func test_logAutomaticScreen_doesNotLatchManualScreenLogging() {
        state.optOut = false

        mparticle.mp_logAutomaticScreen("AutoHome", attributes: nil, completion: nil)

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, "AutoHome")
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 0)
        XCTAssertFalse(state.isManualScreenLoggingLatched())
    }

    func test_logAutomaticScreen_passesResolvedControllerForScreenViewIdBinding() {
        state.optOut = false
        let controller = UIViewController()

        mparticle.mp_logAutomaticScreen(
            "AutoHome",
            attributes: nil,
            controller: controller,
            scene: nil,
            completion: nil
        )

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertTrue(state.mintOrAdoptScreenViewIdControllerParam === controller)
        XCTAssertNil(state.mintOrAdoptScreenViewIdSceneParam)
    }

    func test_logSwiftUIClaimScreen_preservesCustomAttributesWithoutAutoFlagAndBindsController() {
        state.optOut = false
        let controller = UIViewController()

        _ = mparticle.mp_logSwiftUIClaimScreen(
            "Product",
            attributes: ["sku": "sku-42"],
            controller: controller,
            scene: nil,
            completion: nil
        )

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, "Product")
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes?["sku"] as? String, "sku-42")
        XCTAssertNil(backendController.logScreenEventParam?.customAttributes?["is_auto_page_view"])
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 0)
        XCTAssertFalse(state.isManualScreenLoggingLatched())
        XCTAssertTrue(state.mintOrAdoptScreenViewIdControllerParam === controller)
        XCTAssertNil(state.mintOrAdoptScreenViewIdSceneParam)
    }

    func test_logWrapperScreen_setsAutoPageViewAndDoesNotLatchManualScreenLogging() {
        state.optOut = false
        let controller = UIViewController()

        mparticle.mp_logWrapperScreen(
            "/product/:id",
            attributes: ["category": "shoes"],
            controller: controller,
            scene: nil,
            completion: nil
        )

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.name, "/product/:id")
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes?["is_auto_page_view"] as? String, "true")
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes?["category"] as? String, "shoes")
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 0)
        XCTAssertFalse(state.isManualScreenLoggingLatched())
        XCTAssertTrue(state.mintOrAdoptScreenViewIdControllerParam === controller)
        XCTAssertNil(state.mintOrAdoptScreenViewIdSceneParam)
    }

    func test_logWrapperScreen_dropsOverLimitAttributeAndPreservesAutoPageViewMarker() {
        state.optOut = false
        let controller = UIViewController()
        let overLimitValue = String(repeating: "a", count: 4097)

        mparticle.mp_logWrapperScreen(
            "/product/:id",
            attributes: [
                "category": "shoes",
                "too_long": overLimitValue
            ],
            controller: controller,
            scene: nil,
            completion: nil
        )

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes?["is_auto_page_view"] as? String, "true")
        XCTAssertEqual(backendController.logScreenEventParam?.customAttributes?["category"] as? String, "shoes")
        XCTAssertNil(backendController.logScreenEventParam?.customAttributes?["too_long"])
    }

    func test_logWrapperScreen_debugLogDoesNotLeakSyntheticAttributeValue() {
        state.optOut = false
        let previousLevel = mparticle.logLevel
        let previousLogger = mparticle.customLogger
        defer {
            mparticle.logLevel = previousLevel
            mparticle.customLogger = previousLogger
        }

        var loggedMessages: [String] = []
        mparticle.logLevel = .debug
        mparticle.customLogger = { message in
            loggedMessages.append(message)
        }

        let syntheticValue = "synthetic-attr-value-must-not-log"
        mparticle.mp_logWrapperScreen(
            "/profile",
            attributes: ["synthetic_key": syntheticValue],
            controller: UIViewController(),
            scene: nil,
            completion: nil
        )

        XCTAssertTrue(backendController.logScreenCalled)
        if let loggedEvent = backendController.logScreenEventParam {
            backendController.logScreenCompletionHandler?(loggedEvent, .success)
        }
        XCTAssertTrue(
            loggedMessages.contains { $0.contains("Logged wrapper screen event") },
            "Expected bounded wrapper screen debug log entry"
        )
        XCTAssertFalse(
            loggedMessages.contains { $0.contains(syntheticValue) },
            "Wrapper screen debug logging must not emit attribute values"
        )
    }

    func test_logScreenEvent_optedOutNativeManualCallDoesNotLatchManualScreenLogging() {
        state.optOut = true

        mparticle.logScreenEvent(event)

        XCTAssertTrue(backendController.logScreenCalled)
        XCTAssertEqual(state.recordNativeManualScreenLoggingCallCount, 0)
        XCTAssertFalse(state.isManualScreenLoggingLatched())
    }
}
