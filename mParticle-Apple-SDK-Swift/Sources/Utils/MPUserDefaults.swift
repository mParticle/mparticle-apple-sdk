import Foundation

private var userDefaults: MPUserDefaults?
private var sharedGroupID: String?
private let userDefaultsQueue = DispatchQueue(label: "com.mparticle.userdefaults")
private let NSUserDefaultsPrefix = "mParticle::"
private let userSpecificKeys = ["lud", /* kMPAppLastUseDateKey */
                                "lc", /* kMPAppLaunchCountKey */
                                "lcu", /* kMPAppLaunchCountSinceUpgradeKey */
                                "ua", /* kMPUserAttributeKey */
                                "ui", /* kMPUserIdentityArrayKey */
                                "ck", /* kMPRemoteConfigCookiesKey */
                                "ltv", /* kMPLifeTimeValueKey */
                                "is_ephemeral", /* kMPIsEphemeralKey */
                                "is_logged_in", /* kMPIsLoggedInKey */
                                "last_date_used", /* kMPLastIdentifiedDate  */
                                "consent_state", /* kMPConsentStateKey  */
                                "fsu", /* kMPFirstSeenUser */
                                "lsu" /* kMPLastSeenUser */ ]
private let kMPUserIdentitySharedGroupIdentifier = "sgi"
private let kMResponseConfigurationKey = "responseConfiguration"
private let kMResponseConfigurationMigrationKey = "responseConfigurationMigrated"
private let kMResponseConfigurationCompressedKey = "responseConfigurationCompressed"
private let kMPLastUploadSettingsPrefixedKey =
    "\(NSUserDefaultsPrefix)\(Miscellaneous.kMPLastUploadSettingsUserDefaultsKey)"

@objc
public protocol MPUserDefaultsProtocol {
    func setMPObject(_ value: Any?, forKey key: String, userId: NSNumber)
    func synchronize()
}

@objc public class MPUserDefaults: NSObject, MPUserDefaultsProtocol {
    private let connector: MPUserDefaultsConnectorProtocol
    private let configGenerationLock = NSLock()
    private var configurationGenerationValue: UInt64 = 0
    private var initialConfigRequestTokenValue: UInt64 = 0
    private var activeInitialConfigRequestToken: UInt64 = 0

    @objc public var configurationGeneration: UInt64 {
        configGenerationLock.lock()
        defer { configGenerationLock.unlock() }
        return configurationGenerationValue
    }

    @objc public func advanceConfigurationGeneration() {
        configGenerationLock.lock()
        configurationGenerationValue &+= 1
        configGenerationLock.unlock()
    }

    func beginInitialConfigRequest() -> UInt64 {
        configGenerationLock.lock()
        initialConfigRequestTokenValue &+= 1
        if initialConfigRequestTokenValue == 0 {
            initialConfigRequestTokenValue = 1
        }
        let token = initialConfigRequestTokenValue
        activeInitialConfigRequestToken = token
        configGenerationLock.unlock()
        return token
    }

    func endInitialConfigRequest(token: UInt64) -> Bool {
        configGenerationLock.lock()
        defer { configGenerationLock.unlock() }
        guard activeInitialConfigRequestToken == token else {
            return false
        }
        activeInitialConfigRequestToken = 0
        return true
    }

    @objc public var isInitialConfigRequestInFlight: Bool {
        get {
            configGenerationLock.lock()
            defer { configGenerationLock.unlock() }
            return activeInitialConfigRequestToken != 0
        }
        set {
            configGenerationLock.lock()
            if newValue {
                if activeInitialConfigRequestToken == 0 {
                    initialConfigRequestTokenValue &+= 1
                    if initialConfigRequestTokenValue == 0 {
                        initialConfigRequestTokenValue = 1
                    }
                    activeInitialConfigRequestToken = initialConfigRequestTokenValue
                }
            } else {
                activeInitialConfigRequestToken = 0
            }
            configGenerationLock.unlock()
        }
    }

    @objc public init(connector: MPUserDefaultsConnectorProtocol) {
        self.connector = connector
    }

    @objc public class func standardUserDefaults(connector: MPUserDefaultsConnectorProtocol) -> MPUserDefaults {
        return userDefaultsQueue.sync {
            if userDefaults == nil {
                userDefaults = MPUserDefaults(connector: connector)
            }
            return userDefaults!
        }
    }

    // The instance a previous standardUserDefaults(connector:) call created, or nil before the
    // first one. Types inside this module cannot build the connector themselves, since it lives in
    // the Objective-C module, so this is how they reach the same instance the SDK is already using.
    @objc public class func cached() -> MPUserDefaults? {
        userDefaultsQueue.sync { userDefaults }
    }

    @objc public class func storedMpId() -> NSNumber {
        userDefaultsQueue.sync {
            if let mpId = userDefaults?["mpid"] as? NSNumber {
                return mpId
            }
            if let mpId = UserDefaults.standard.object(forKey: globalKeyForKey("mpid")) as? NSNumber {
                return mpId
            }
            return 0
        }
    }

    @objc public func mpObject(forKey key: String, userId: NSNumber) -> Any? {
        let prefixedKey = MPUserDefaults.prefixedKey(key, userId: userId)
        if prefixedKey == kMPLastUploadSettingsPrefixedKey {
            // The standard search list can include suites added by the app.
            guard let domain = Bundle.main.bundleIdentifier else { return nil }
            return UserDefaults.standard.persistentDomain(forName: domain)?[prefixedKey]
        }

        var mpObject = customUserDefaults().object(forKey: prefixedKey)
        if mpObject == nil {
            mpObject = UserDefaults.standard.object(forKey: prefixedKey)
        }
        return mpObject
    }

    @objc public func setMPObject(_ value: Any?, forKey key: String, userId: NSNumber) {
        let prefixedKey = MPUserDefaults.prefixedKey(key, userId: userId)

        UserDefaults.standard.set(value, forKey: prefixedKey)
        if let sharedGroupID {
            let groupDefaults = UserDefaults(suiteName: sharedGroupID)
            if prefixedKey == kMPLastUploadSettingsPrefixedKey {
                groupDefaults?.removeObject(forKey: prefixedKey)
            } else {
                groupDefaults?.set(value, forKey: prefixedKey)
            }
        }
    }

    @objc public func removeMPObject(forKey key: String, userId: NSNumber) {
        let prefixedKey = MPUserDefaults.prefixedKey(key, userId: userId)

        UserDefaults.standard.removeObject(forKey: prefixedKey)
        if let sharedGroupID {
            UserDefaults(suiteName: sharedGroupID)?.removeObject(forKey: prefixedKey)
        }
    }

    @objc public func removeMPObject(forKey key: String) {
        removeMPObject(forKey: key, userId: connector.mpId())
    }

    @objc public subscript(key: String) -> Any? {
        get {
            if key == "mpid" {
                return mpObject(forKey: key, userId: 0)
            }
            return mpObject(forKey: key, userId: connector.mpId())
        }
        set {
            if let obj = newValue {
                if key == "mpid" {
                    setMPObject(obj, forKey: key, userId: 0)
                } else {
                    setMPObject(obj, forKey: key, userId: connector.mpId())
                }
            } else {
                removeMPObject(forKey: key, userId: connector.mpId())
            }
        }
    }

    @objc public func synchronize() {
        UserDefaults.standard.synchronize()
        if sharedGroupID != nil {
            UserDefaults(suiteName: sharedGroupID)?.synchronize()
        }
    }

    @objc public func setSharedGroupIdentifier(_ groupIdentifier: String?) {
        let storedGroupID = mpObject(
            forKey: kMPUserIdentitySharedGroupIdentifier,
            userId: connector.mpId()
        ) as? String

        if storedGroupID == groupIdentifier {
            if let groupIdentifier, !groupIdentifier.isEmpty {
                UserDefaults(suiteName: groupIdentifier)?.removeObject(forKey: kMPLastUploadSettingsPrefixedKey)
            }
        } else if let groupIdentifier = groupIdentifier, !groupIdentifier.isEmpty {
            migrateToSharedGroupIdentifier(groupIdentifier: groupIdentifier)
        } else {
            migrateFromSharedGroupIdentifier()
        }
    }

    @objc public func migrateToSharedGroupIdentifier(groupIdentifier: String) {
        let standardUserDefaults = UserDefaults.standard
        let groupUserDefaults = UserDefaults(suiteName: groupIdentifier)

        let prefixedKey =
            MPUserDefaults.prefixedKey(kMPUserIdentitySharedGroupIdentifier, userId: connector.mpId())
        standardUserDefaults.set(groupIdentifier, forKey: prefixedKey)
        groupUserDefaults?.set(groupIdentifier, forKey: prefixedKey)

        let predicate = NSPredicate(format: "SELF CONTAINS %@", NSUserDefaultsPrefix)
        let mParticleKeys = UserDefaults.standard.dictionaryRepresentation().keys.filter { predicate.evaluate(with: $0) }

        for key in mParticleKeys where key != kMPLastUploadSettingsPrefixedKey {
            groupUserDefaults?.set(standardUserDefaults.object(forKey: key), forKey: key)
        }
        groupUserDefaults?.removeObject(forKey: kMPLastUploadSettingsPrefixedKey)

        if let compressedFlag = standardUserDefaults.object(forKey: kMResponseConfigurationCompressedKey) {
            groupUserDefaults?.set(compressedFlag, forKey: kMResponseConfigurationCompressedKey)
        }

        sharedGroupID = groupIdentifier
    }

    @objc public func migrateFromSharedGroupIdentifier() {
        let standardUserDefaults = UserDefaults.standard
        let resolvedGroupID = sharedGroupID ?? (mpObject(
            forKey: kMPUserIdentitySharedGroupIdentifier,
            userId: connector.mpId()
        ) as? String)
        let groupUserDefaults = resolvedGroupID.flatMap { $0.isEmpty ? nil : UserDefaults(suiteName: $0) }

        let predicate = NSPredicate(format: "SELF CONTAINS %@", NSUserDefaultsPrefix)
        let mParticleKeys = UserDefaults.standard.dictionaryRepresentation().keys.filter { predicate.evaluate(with: $0) }

        for key in mParticleKeys {
            groupUserDefaults?.removeObject(forKey: key)
        }
        groupUserDefaults?.removeObject(forKey: kMPLastUploadSettingsPrefixedKey)

        let prefixedKey =
            MPUserDefaults.prefixedKey(kMPUserIdentitySharedGroupIdentifier, userId: connector.mpId())
        standardUserDefaults.removeObject(forKey: prefixedKey)
        groupUserDefaults?.removeObject(forKey: prefixedKey)
        groupUserDefaults?.removeObject(forKey: kMResponseConfigurationCompressedKey)
        sharedGroupID = nil
    }

    private static let configurationAllowedClasses: [AnyClass] = [
        NSDictionary.self,
        NSArray.self,
        NSString.self,
        NSNumber.self,
        NSDate.self,
        NSData.self,
        NSURL.self,
        NSNull.self // Required for null values from JSON
    ]

    @objc public func getConfiguration() -> [AnyHashable: Any]? {
        guard let userID = connector.userId() else { return nil }

        if UserDefaults.standard.object(forKey: kMResponseConfigurationMigrationKey) == nil {
            migrateConfiguration()
        }

        migrateConfigurationCompression()

        guard let nsDict = unarchivedConfigurationDictionary(forUserID: userID) else {
            return nil
        }

        // Manually convert NSDictionary to Swift Dictionary
        var swiftDict: [AnyHashable: Any] = [:]
        nsDict.enumerateKeysAndObjects { key, value, _ in
            if let hashableKey = key as? AnyHashable {
                swiftDict[hashableKey] = value
            }
        }
        return swiftDict
    }

    /// Returns whether a raw configuration entry is stored without running migrations or unarchiving.
    @objc public func hasCachedConfiguration() -> Bool {
        guard let userID = connector.userId() else { return false }
        return mpObject(forKey: kMResponseConfigurationKey, userId: userID) != nil
    }

    /// Reads the persisted `AutoLogPageView` flag without running migrations or writes.
    /// Returns `nil` when no cached configuration can be read.
    @objc public func cachedAutoLogPageViewFlag() -> NSNumber? {
        guard let userID = connector.userId() else { return nil }
        guard let nsDict = unarchivedConfigurationDictionary(forUserID: userID) else {
            return nil
        }
        // NSDictionary does not expose .isEmpty in Swift/Foundation.
        // swiftformat:disable:next isEmpty
        if nsDict.count == 0 {
            return NSNumber(value: false)
        }
        let remoteConfigFlags = nsDict[RemoteConfig.kMPRemoteConfigFlagsKey] as? NSDictionary
        let flag = remoteConfigFlags?[RemoteConfig.kMPRemoteConfigAutoLogPageViewKey] as? String
        return NSNumber(value: flag == "True")
    }

    private func unarchivedConfigurationDictionary(forUserID userID: NSNumber) -> NSDictionary? {
        guard let configurationData = mpObject(forKey: kMResponseConfigurationKey, userId: userID) as? Data else {
            return nil
        }

        // Content sniff is the source of truth; the persisted flag can be stale or missing.
        let isCompressed = MPZipPRIVATE.isGzipCompressedData(configurationData)
        guard let archivedConfigurationData = Self.archivedConfigurationData(
            from: configurationData,
            isCompressed: isCompressed,
            logger: connector.logger
        ) else {
            return nil
        }

        do {
            return try NSKeyedUnarchiver.unarchivedObject(
                ofClasses: Self.configurationAllowedClasses,
                from: archivedConfigurationData
            ) as? NSDictionary
        } catch {
            connector.logger.error("Failed to unarchive configuration: \(error)")
            return nil
        }
    }

    @objc public func getKitConfigurations() -> [Any]? {
        return getConfiguration()?[RemoteConfig.kMPRemoteConfigKitsKey] as? [Any]
    }

    @objc public func setConfiguration(
        _ responseConfiguration: [AnyHashable: Any],
        eTag: String,
        requestTimestamp: TimeInterval,
        currentAge: TimeInterval,
        maxAge: NSNumber?
    ) {
        do {
            let configurationData = try NSKeyedArchiver.archivedData(
                withRootObject: responseConfiguration,
                requiringSecureCoding: true
            )
            let storedConfigurationData = Self.storedConfigurationData(
                from: configurationData,
                compress: connector.compressConfigurationStorage(),
                logger: connector.logger
            )
            let userID = connector.userId() ?? 0

            setMPObject(eTag, forKey: Miscellaneous.kMPHTTPETagHeaderKey, userId: userID)
            setMPObject(storedConfigurationData, forKey: kMResponseConfigurationKey, userId: userID)
            setConfigurationCompressedFlag(MPZipPRIVATE.isGzipCompressedData(storedConfigurationData))
            // Age is how long the response sat in a cache, so only a finite, positive value moves the
            // provisioned time back. Anything else is ignored, as a missing header already is.
            let age = currentAge.isFinite && currentAge > 0 ? currentAge : 0
            setMPObject(requestTimestamp - age, forKey: Miscellaneous.kMPConfigProvisionedTimestampKey, userId: userID)
            setMPObject(maxAge, forKey: Miscellaneous.kMPConfigMaxAgeHeaderKey, userId: userID)
        } catch {
            connector.logger.error("Failed to archive configuration: \(error)")
        }
    }

    @objc public func migrateConfiguration() {
        guard let userID = connector.userId() else { return }
        let eTag = mpObject(forKey: Miscellaneous.kMPHTTPETagHeaderKey, userId: userID) as? String

        let fileManager = FileManager.default
        guard let cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let stateMachineURL = cachesURL.appendingPathComponent("StateMachine")
        let configurationURL = stateMachineURL.appendingPathComponent("RequestConfig.cfg")
        let configuration = mpObject(forKey: kMResponseConfigurationKey, userId: userID)

        if fileManager.fileExists(atPath: configurationURL.path) {
            do {
                try fileManager.removeItem(at: configurationURL)
            } catch {
                connector.logger.error("Failed to remove old configuration file: \(error)")
            }
            deleteConfiguration()
            connector.logger.debug("Configuration Migration Complete")
        } else if (eTag != nil && configuration == nil) || (eTag == nil && configuration != nil) {
            deleteConfiguration()
            connector.logger.debug("Configuration Migration Complete")
        }

        UserDefaults.standard.set(1, forKey: kMResponseConfigurationMigrationKey)
    }

    @objc public func migrateConfigurationCompression() {
        guard let userID = connector.userId() else { return }
        guard let storedData = mpObject(forKey: kMResponseConfigurationKey, userId: userID) as? Data else { return }

        let shouldCompress = connector.compressConfigurationStorage()
        let isGzipData = MPZipPRIVATE.isGzipCompressedData(storedData)

        if shouldCompress, !isGzipData {
            let compressedData = Self.storedConfigurationData(
                from: storedData,
                compress: true,
                logger: connector.logger
            )
            setMPObject(compressedData, forKey: kMResponseConfigurationKey, userId: userID)
            setConfigurationCompressedFlag(MPZipPRIVATE.isGzipCompressedData(compressedData))
            connector.logger.debug("Configuration compression migration complete")
        } else if !shouldCompress, isGzipData {
            guard let decompressedData = MPZipPRIVATE.decompressedData(from: storedData) else {
                connector.logger.error("Failed to decompress configuration during migration")
                return
            }
            setMPObject(decompressedData, forKey: kMResponseConfigurationKey, userId: userID)
            setConfigurationCompressedFlag(false)
            connector.logger.debug("Configuration decompression migration complete")
        } else if isStoredConfigurationCompressed() != isGzipData {
            // Reconcile a missing/stale flag with the actual blob (e.g. crash mid-write,
            // or an older SDK rewrite that left uncompressed data behind a true flag).
            setConfigurationCompressedFlag(isGzipData)
        }
    }

    @objc public func deleteConfiguration() {
        advanceConfigurationGeneration()
        removeMPObject(forKey: kMResponseConfigurationKey)
        removeMPObject(forKey: Miscellaneous.kMPHTTPETagHeaderKey)
        removeMPObject(forKey: Miscellaneous.kMPConfigProvisionedTimestampKey)
        removeMPObject(forKey: Miscellaneous.kMPConfigMaxAgeHeaderKey)
        removeMPObject(forKey: Miscellaneous.kMPConfigParameters)
        removeConfigurationCompressedFlag()

        connector.logger.debug("Configuration Deleted")
    }

    @objc public func resetDefaults() {
        advanceConfigurationGeneration()
        // Reset upload settings through their app-local path, not the merged defaults search list.
        removeLastUploadSettings()

        let dict = UserDefaults.standard.dictionaryRepresentation()
        let predicate = NSPredicate(format: "SELF CONTAINS %@", NSUserDefaultsPrefix)
        let mParticleKeys = dict.keys.filter { $0 != kMPLastUploadSettingsPrefixedKey && predicate.evaluate(with: $0) }

        // Clear the compression flag while both defaults domains are still available.
        removeConfigurationCompressedFlag()

        if sharedGroupID != nil {
            setSharedGroupIdentifier(nil)
        }

        for key in mParticleKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }

        userDefaultsQueue.sync {
            userDefaults = nil
        }

        UserDefaults.standard.synchronize()
    }

    @objc public func isExistingUserId(_ userId: NSNumber) -> Bool {
        let dateLastIdentified = mpObject(forKey: Miscellaneous.kMPLastIdentifiedDate, userId: userId)

        return dateLastIdentified != nil
    }

    @objc public func userIDsInUserDefaults() -> [NSNumber] {
        let keyArray = customUserDefaults().dictionaryRepresentation().keys

        var uniqueUserIDs: [NSNumber] = []
        for key in keyArray where customUserDefaults().object(forKey: key) != nil {
            let keyComponents = key.components(separatedBy: "::")
            if keyComponents.count == 3 {
                let UserID = NSNumber(value: Int64(keyComponents[1]) ?? 0)
                uniqueUserIDs.append(UserID)
            }
        }

        return uniqueUserIDs
    }

    @objc public func isConfigurationExpired() -> Bool {
        var isConfigurationExpired = true

        let configProvisioned = mpObject(
            forKey: Miscellaneous.kMPConfigProvisionedTimestampKey,
            userId: connector.mpId()
        ) as? NSNumber
        let maxAge = mpObject(forKey: Miscellaneous.kMPConfigMaxAgeHeaderKey, userId: connector.mpId())

        if let configProvisioned = configProvisioned {
            let intervalConfigProvisioned = configProvisioned.doubleValue
            let intervalNow = Date().timeIntervalSince1970
            let delta = intervalNow - intervalConfigProvisioned
            var expirationAge = Miscellaneous.CONFIG_REQUESTS_DEFAULT_EXPIRATION_AGE
            if let maxAge = maxAge as? NSNumber {
                expirationAge = min(maxAge.doubleValue, Miscellaneous.CONFIG_REQUESTS_MAX_EXPIRATION_AGE)
            }
            // A provisioned time in the future, from a clock set back or a value stored before the Age
            // check in setConfiguration, would otherwise never expire.
            isConfigurationExpired = !(delta >= 0 && delta <= expirationAge)
        }

        return isConfigurationExpired
    }

    @objc public func setSideloadedKitsCount(_ sideloadedKitsCount: UInt) {
        setMPObject(sideloadedKitsCount, forKey: Miscellaneous.MPSideloadedKitsCountUserDefaultsKey, userId: 0)
    }

    @objc public func sideloadedKitsCount() -> UInt {
        mpObject(forKey: Miscellaneous.MPSideloadedKitsCountUserDefaultsKey, userId: 0) as? UInt ?? 0
    }

    /// Upload settings for this app's pending messages, stored only in the app's own defaults.
    @objc public func lastUploadSettingsData() -> Data? {
        return mpObject(forKey: Miscellaneous.kMPLastUploadSettingsUserDefaultsKey, userId: 0) as? Data
    }

    @objc public func setLastUploadSettingsData(_ lastUploadSettingsData: Data) {
        setMPObject(lastUploadSettingsData, forKey: Miscellaneous.kMPLastUploadSettingsUserDefaultsKey, userId: 0)
    }

    @objc public func removeLastUploadSettings() {
        removeMPObject(forKey: Miscellaneous.kMPLastUploadSettingsUserDefaultsKey, userId: 0)
    }

    @objc public class func isOlderThanConfigMaxAgeSeconds() -> Bool {
        var shouldConfigurationBeDeleted = false

        let defaults = userDefaultsQueue.sync { userDefaults }

        if let defaults = defaults {
            let configProvisioned = defaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber
            let maxAgeSeconds = defaults.connector.configMaxAgeSeconds()

            if let configProvisioned = configProvisioned, let maxAgeSeconds = maxAgeSeconds, maxAgeSeconds.doubleValue > 0 {
                let intervalConfigProvisioned: TimeInterval = configProvisioned.doubleValue
                shouldConfigurationBeDeleted = (Date().timeIntervalSince1970 - intervalConfigProvisioned) > maxAgeSeconds
                    .doubleValue
            }

            if shouldConfigurationBeDeleted {
                defaults.deleteConfiguration()
            }
        }
        return shouldConfigurationBeDeleted
    }

    @objc public class func stringFromDeviceToken(_ deviceToken: Data) -> String? {
        if deviceToken.isEmpty { return nil }

        return deviceToken.map { String(format: "%02x", $0) }.joined()
    }

    @objc public class func restore() -> MPResponseConfig? {
        let defaults = userDefaultsQueue.sync { userDefaults }

        if let defaults = defaults {
            if let configuration = defaults.getConfiguration(), defaults.connector.canCreateConfiguration() {
                let responseConfig = MPResponseConfig(
                    configuration: configuration,
                    connector: defaults.connector
                )

                return responseConfig
            }
        }

        return nil
    }

    @objc public class func deleteConfig() {
        let defaults = userDefaultsQueue.sync { userDefaults }
        defaults?.deleteConfiguration()
    }

    // Private Methods
    private class func globalKeyForKey(_ keyName: String) -> String {
        return "\(NSUserDefaultsPrefix)\(keyName)"
    }

    private class func userKeyForKey(_ keyName: String, userId: NSNumber) -> String {
        return "\(NSUserDefaultsPrefix)\(userId)::\(keyName)"
    }

    private class func prefixedKey(_ keyName: String, userId: NSNumber) -> String {
        var prefixedKey: String?
        if userSpecificKeys.contains(keyName) {
            prefixedKey = userKeyForKey(keyName, userId: userId)
        } else {
            prefixedKey = globalKeyForKey(keyName)
        }
        return prefixedKey ?? ""
    }

    private func customUserDefaults() -> UserDefaults {
        if let sharedGroupID = sharedGroupID {
            return UserDefaults(suiteName: sharedGroupID) ?? .standard
        } else {
            return .standard
        }
    }

    private func activeSharedGroupIdentifier() -> String? {
        if let sharedGroupID = sharedGroupID {
            return sharedGroupID
        }

        return mpObject(
            forKey: kMPUserIdentitySharedGroupIdentifier,
            userId: connector.mpId()
        ) as? String
    }

    private func setConfigurationCompressedFlag(_ isCompressed: Bool) {
        // Absent key means uncompressed. When compression is disabled, do not create an
        // explicit `false` marker unless the key already exists (e.g. after opting out).
        if !isCompressed,
           !hasConfigurationCompressedFlag(),
           !connector.compressConfigurationStorage() {
            return
        }

        UserDefaults.standard.set(isCompressed, forKey: kMResponseConfigurationCompressedKey)
        if let groupID = activeSharedGroupIdentifier() {
            UserDefaults(suiteName: groupID)?.set(isCompressed, forKey: kMResponseConfigurationCompressedKey)
        }
    }

    private func removeConfigurationCompressedFlag() {
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)
        if let groupID = activeSharedGroupIdentifier() {
            UserDefaults(suiteName: groupID)?.removeObject(forKey: kMResponseConfigurationCompressedKey)
        }
    }

    private func configurationCompressedFlagValue() -> Bool? {
        if let groupID = activeSharedGroupIdentifier(),
           let groupValue = UserDefaults(suiteName: groupID)?.object(forKey: kMResponseConfigurationCompressedKey) {
            return groupValue as? Bool
        }

        return UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool
    }

    private func hasConfigurationCompressedFlag() -> Bool {
        if let groupID = activeSharedGroupIdentifier(),
           UserDefaults(suiteName: groupID)?.object(forKey: kMResponseConfigurationCompressedKey) != nil {
            return true
        }

        return UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) != nil
    }

    private func isStoredConfigurationCompressed() -> Bool {
        configurationCompressedFlagValue() ?? false
    }

    private static func archivedConfigurationData(from storedData: Data, isCompressed: Bool, logger: MPLog) -> Data? {
        guard isCompressed else {
            return storedData
        }

        guard let decompressedData = MPZipPRIVATE.decompressedData(from: storedData) else {
            logger.error("Failed to decompress stored configuration")
            return nil
        }

        return decompressedData
    }

    private static func storedConfigurationData(from archivedData: Data, compress: Bool, logger: MPLog) -> Data {
        guard compress else {
            return archivedData
        }

        guard let compressedData = MPZipPRIVATE.compressedData(from: archivedData) else {
            logger.warning("Failed to compress configuration; storing uncompressed data")
            return archivedData
        }

        return compressedData
    }
}

// MPUserDefaults already satisfies this protocol member for member; declaring the conformance lets
// Swift callers pass it directly instead of forcing the Objective-C boundary to cast.
extension MPUserDefaults: MPApplicationMPUserDefaultsProtocol {}
