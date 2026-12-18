import XCTest
import mParticle_Apple_SDK
internal import mParticle_Apple_SDK_Swift

class MPStateMachineMock: NSObject, MPStateMachineProtocolPRIVATE {
    var optOut: Bool = false

    var logLevel: UInt = 0

    var consumerInfo: MPConsumerInfoPRIVATE = .init()

    var automaticSessionTracking: Bool = false
    var collectCustomModulePreferences: Bool = true
    var customModulePreferenceKeys: [String]?

    var currentSession: MPSessionPRIVATE?

    var attAuthorizationStatus: NSNumber?

    var attAuthorizationTimestamp: NSNumber?

    var apiKey: String = "apiKey"

    var secret: String = "secret"

    var mintOrAdoptScreenViewIdHandler: ((String?) -> String?)?
    var mintOrAdoptScreenViewIdControllerParam: UIViewController?
    var mintOrAdoptScreenViewIdSceneParam: UIScene?

    func mintOrAdoptScreenViewId(callerId: String?) -> String? {
        mintOrAdoptScreenViewIdHandler?(callerId)
    }
    func mintOrAdoptScreenViewId(callerId: String?, controller: UIViewController?, scene: UIScene?) -> String? {
        mintOrAdoptScreenViewIdControllerParam = controller
        mintOrAdoptScreenViewIdSceneParam = scene
        return mintOrAdoptScreenViewIdHandler?(callerId)
    }
    func clearScreenViewIdForNonUploadedScreen() {}
    func resolvePlacementScreenViewId(callerId: String?) -> String? { nil }
    func screenViewIdGeneration() -> UInt64 { 0 }
    func withScopedPlacementScreenViewId(_ screenViewId: String?, perform block: () -> Void) { block() }
    func currentScopedPlacementScreenViewId() -> String? { nil }
    func clearScreenViewIds() {}
    func reconcileScreenViewIdsOnSessionStart() {}
    var enableAutoLogPageView: Bool = false
    var isManualScreenLoggingLatchedReturnValue: Bool = false
    var recordNativeManualScreenLoggingCallCount: Int = 0
    func isManualScreenLoggingLatched() -> Bool { isManualScreenLoggingLatchedReturnValue }
    func recordNativeManualScreenLogging() {
        recordNativeManualScreenLoggingCallCount += 1
        isManualScreenLoggingLatchedReturnValue = true
    }
}
