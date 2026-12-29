import Foundation
@testable import mParticle_Apple_SDK_Swift

class MPUserDefaultsConnectorMock: MPUserDefaultsConnectorProtocol {
    var logger = MPLog(logLevel: .warning)

    var deferredKitConfiguration: [[AnyHashable: Any]]?

    var prepareKitConfigurationsHandler: (([[AnyHashable: Any]]?) -> [Any]?)?
    var configureKitsHandler: (([[AnyHashable: Any]]?, [Any]?) -> Void)?

    func configureKits(_ kitConfigurations: [[AnyHashable: Any]]?) {
        configureKitsHandler?(kitConfigurations, nil)
    }

    func prepareKitConfigurations(_ kitConfigurations: [[AnyHashable: Any]]?) -> [Any]? {
        if let handler = prepareKitConfigurationsHandler {
            return handler(kitConfigurations)
        }
        return nil
    }

    func configureKits(
        _ kitConfigurations: [[AnyHashable: Any]]?,
        preparedConfigurations: [Any]?
    ) {
        configureKitsHandler?(kitConfigurations, preparedConfigurations)
    }

    var configureCustomModulesCustomModuleSettingsParams: [[AnyHashable: Any]]?
    func configureCustomModules(_ customModuleSettings: [[AnyHashable: Any]]?) {
        configureCustomModulesCustomModuleSettingsParams = customModuleSettings
    }

    func configureRampPercentage(_ rampPercentage: NSNumber?) {
    }

    func configureTriggers(_ triggerDictionary: [AnyHashable: Any]?) {
    }

    func configureAliasMaxWindow(_ aliasMaxWindow: NSNumber?) {
    }

    var configureDataBlockingHandler: (([AnyHashable: Any]?) -> Void)?
    func configureDataBlocking(_ blockSettings: [AnyHashable: Any]?) {
        configureDataBlockingHandler?(blockSettings)
    }

    var initialConfigRequestDidFinishCalled = false
    var initialConfigRequestDidFinishHandler: (() -> Void)?
    func initialConfigRequestDidFinish() {
        initialConfigRequestDidFinishCalled = true
        initialConfigRequestDidFinishHandler?()
    }

    var userIdValue: NSNumber? = 1
    func userId() -> NSNumber? {
        return userIdValue
    }

    func setAllowASR(_ allowASR: Bool) {
    }

    func setEnableAudienceAPI(_ enableAudienceAPI: Bool) {
    }

    var enableAutoLogPageViewValues: [Bool] = []
    var autoScreenEvents: [Int] = []
    @discardableResult
    func handleAutoScreenEvent(_ event: Int, object: AnyObject?) -> Bool {
        autoScreenEvents.append(event)
        if event == 5 || event == 6 {
            enableAutoLogPageViewValues.append(event == 6)
        }
        return false
    }

    func setExceptionHandlingMode(_ exceptionHandlingMode: String?) {
    }

    func setSessionTimeout(_ sessionTimeout: TimeInterval) {
    }

    func setPushNotificationMode(_ pushNotificationMode: String) {
    }

    func setCrashMaxPLReportLength(_ crashMaxPLReportLength: NSNumber) {
    }

    func isAppExtension() -> Bool {
        return false
    }

    func registerForRemoteNotifications() {
    }

    func unregisterForRemoteNotifications() {
    }

    var canCreateConfigurationReturnValue = false

    func canCreateConfiguration() -> Bool {
        return canCreateConfigurationReturnValue
    }

    func mpId() -> NSNumber {
        1
    }

    var consumerInfo = MPConsumerInfoPRIVATE()

    func fetchOrCreateConsumerInfo() -> MPConsumerInfoPRIVATE {
        consumerInfo
    }

    var clearAdvertiserIdForAllUsersCalled = false

    func clearAdvertiserIdForAllUsers() {
        clearAdvertiserIdForAllUsersCalled = true
    }

    var configMaxAgeSecondsReturnValue: NSNumber?

    func configMaxAgeSeconds() -> NSNumber? {
        configMaxAgeSecondsReturnValue
    }

    var compressConfigurationStorageReturnValue = false

    func compressConfigurationStorage() -> Bool {
        compressConfigurationStorageReturnValue
    }
}
