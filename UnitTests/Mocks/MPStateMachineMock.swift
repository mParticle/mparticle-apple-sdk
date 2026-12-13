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

    func mintOrAdoptScreenViewId(callerId: String?) -> String? {
        mintOrAdoptScreenViewIdHandler?(callerId)
    }
    func clearScreenViewIdForNonUploadedScreen() {}
    func resolvePlacementScreenViewId(callerId: String?) -> String? { nil }
    func screenViewIdGeneration() -> UInt64 { 0 }
    func withScopedPlacementScreenViewId(_ screenViewId: String?, perform block: () -> Void) { block() }
    func currentScopedPlacementScreenViewId() -> String? { nil }
    func clearScreenViewIds() {}
    func reconcileScreenViewIdsOnSessionStart() {}
}
