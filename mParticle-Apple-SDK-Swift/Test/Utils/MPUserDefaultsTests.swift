import XCTest
@testable import mParticle_Apple_SDK_Swift

class MPUserDefaultsTests: XCTestCase {
    private let configuration1: [String: Any] = [
        "id": 42,
        "as": [
            "appId": "cool app key"
        ]
    ]

    private let configuration2: [String: Any] = [
        "id": 312,
        "as": [
            "appId": "cool app key 2"
        ]
    ]

    private let eTag = "1.618-2.718-3.141-42"

    private var kitConfigs: [[String: Any]] {
        return [configuration1, configuration2]
    }

    private let kMResponseConfigurationKey = "responseConfiguration"
    private let kMResponseConfigurationCompressedKey = "responseConfigurationCompressed"

    private func buildResponseConfiguration(for kitConfigs: [[String: Any]]) -> [String: Any] {
        return [
            RemoteConfig.kMPRemoteConfigKitsKey: kitConfigs,
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]
    }

    private var responseConfiguration: [String: Any] {
        return buildResponseConfiguration(for: kitConfigs)
    }

    private func buildLargeFilterConfiguration() -> [String: Any] {
        var filterHashes: [String: Int] = [:]
        for index in 0..<5000 {
            filterHashes["\(index)"] = 0
        }

        return buildResponseConfiguration(for: [[
            "id": 28,
            "as": ["apiKey": "test-key"],
            "hs": [
                "ec": filterHashes,
                "ea": filterHashes
            ]
        ]])
    }

    var connector: MPUserDefaultsConnectorMock!
    var userDefaults: MPUserDefaults!

    override func setUp() {
        super.setUp()
        connector = MPUserDefaultsConnectorMock()
        userDefaults = MPUserDefaults(connector: connector)
    }

    override func tearDown() {
        userDefaults.setSharedGroupIdentifier(nil)
        userDefaults.resetDefaults()
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)
        super.tearDown()
    }

    func testUserIDsInUserDefaults() {
        userDefaults.setMPObject(Date(), forKey: "lud", userId: 1)
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.max))
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.min))
        userDefaults.synchronize()

        let array = userDefaults.userIDsInUserDefaults()

        XCTAssert(array.contains(NSNumber(value: 1)))
        XCTAssert(array.contains(NSNumber(value: Int64.max)))
        XCTAssert(array.contains(NSNumber(value: Int64.min)))
    }

    func testResetDefaults() {
        userDefaults.setMPObject(Date(), forKey: "lud", userId: 1)
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.max))
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.min))

        UserDefaults.standard.set("userSetting", forKey: "userKey")
        UserDefaults.standard.set(true, forKey: kMResponseConfigurationCompressedKey)
        userDefaults.setSharedGroupIdentifier("groupID")
        XCTAssertEqual(
            UserDefaults(suiteName: "groupID")?.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )

        userDefaults.resetDefaults()

        let array: [NSNumber] = userDefaults.userIDsInUserDefaults()

        XCTAssertFalse(array.contains(NSNumber(value: 1)))
        XCTAssertFalse(array.contains(NSNumber(value: Int64.max)))
        XCTAssertFalse(array.contains(NSNumber(value: Int64.min)))

        XCTAssertNotNil(UserDefaults.standard.object(forKey: "userKey"))
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
        XCTAssertNil(UserDefaults(suiteName: "groupID")?.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testMigrate() {
        userDefaults["mparticleKey"] = "test"
        userDefaults.synchronize()
        userDefaults.setSharedGroupIdentifier("groupID")

        let groupDefaults = UserDefaults(suiteName: "groupID")
        XCTAssertEqual(groupDefaults?.object(forKey: "mParticle::mparticleKey") as? String, "test")
    }

    func testMigrateGroupDoesNotMigrateClientDefaults() {
        UserDefaults.standard.set("clientSetting", forKey: "clientKey")

        userDefaults.setSharedGroupIdentifier("groupID")

        XCTAssertNotNil(UserDefaults.standard.object(forKey: "clientKey"))
        XCTAssertNil(UserDefaults(suiteName: "groupID")?.object(forKey: "clientKey"))
    }

    func testMigrateGroupWithMultipleUsers() {
        userDefaults.setMPObject(Date(), forKey: "lud", userId: 1)
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.max))
        userDefaults.setMPObject(Date(), forKey: "lud", userId: NSNumber(value: Int64.min))

        userDefaults.setSharedGroupIdentifier("groupID")

        let array = userDefaults.userIDsInUserDefaults()

        XCTAssert(array.contains(NSNumber(value: 1)))
        XCTAssert(array.contains(NSNumber(value: Int64.max)))
        XCTAssert(array.contains(NSNumber(value: Int64.min)))
    }

    func testValidConfiguration() {
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testCompressedConfigurationRoundTrip() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let storedData = userDefaults.mpObject(forKey: "responseConfiguration", userId: connector.userId() ?? 0) as? Data
            else {
            XCTFail("Expected stored configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(storedData))
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testCompressionFlagMirroredToSharedGroup() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        userDefaults.setSharedGroupIdentifier("groupID")

        let groupDefaults = UserDefaults(suiteName: "groupID")
        XCTAssertEqual(
            groupDefaults?.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testConfigurationRestoreReadsCompressionFlagFromSharedGroup() {
        connector.compressConfigurationStorageReturnValue = true
        connector.canCreateConfigurationReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()
        let standardDefaults = MPUserDefaults.standardUserDefaults(connector: connector)

        standardDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        standardDefaults.setSharedGroupIdentifier("groupID")
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        let restoredResponseConfig = MPUserDefaults.restore()
        XCTAssertNotNil(restoredResponseConfig)
        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            restoredResponseConfig?.configuration as NSDictionary?
        )
    }

    func testDeleteConfigurationRemovesCompressionFlagFromSharedGroup() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        userDefaults.setSharedGroupIdentifier("groupID")

        userDefaults.deleteConfiguration()

        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
        XCTAssertNil(UserDefaults(suiteName: "groupID")?.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testMigrateUncompressedConfigurationToCompressed() {
        let requestTimestamp = Date().timeIntervalSince1970
        connector.compressConfigurationStorageReturnValue = false
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        let largeConfiguration = buildLargeFilterConfiguration()

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let uncompressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data")
            return
        }

        XCTAssertFalse(MPZipPRIVATE.isGzipCompressedData(uncompressedData))
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))

        connector.compressConfigurationStorageReturnValue = true

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )

        guard let migratedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(migratedData))
        XCTAssertLessThan(migratedData.count, uncompressedData.count)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testMigrateCompressedConfigurationToUncompressed() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let compressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(compressedData))
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )

        connector.compressConfigurationStorageReturnValue = false

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )

        guard let migratedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        XCTAssertFalse(MPZipPRIVATE.isGzipCompressedData(migratedData))
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            false
        )
    }

    func testMissingCompressionFlagTreatedAsUncompressed() throws {
        let largeConfiguration = buildLargeFilterConfiguration()
        let userID = connector.userId() ?? 0
        let archivedData = try NSKeyedArchiver.archivedData(
            withRootObject: largeConfiguration,
            requiringSecureCoding: true
        )

        userDefaults.setMPObject(archivedData, forKey: kMResponseConfigurationKey, userId: userID)
        userDefaults.setMPObject(eTag, forKey: Miscellaneous.kMPHTTPETagHeaderKey, userId: userID)
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        connector.compressConfigurationStorageReturnValue = false

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testUncompressedConfigurationDoesNotPersistCompressionFlag() {
        connector.compressConfigurationStorageReturnValue = false
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: Date().timeIntervalSince1970,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testGzipBlobWithoutFlagRemainsReadableAndIsNotDoubleCompressed() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let compressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(compressedData))
        // Simulate crash between writing gzip blob and persisting the flag.
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )

        guard let storedAfterRead = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data after read")
            return
        }

        // Must not gzip an already-gzipped blob during migration.
        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(storedAfterRead))
        guard let onceInflated = MPZipPRIVATE.decompressedData(from: storedAfterRead) else {
            XCTFail("Expected single gzip layer to inflate")
            return
        }
        XCTAssertFalse(MPZipPRIVATE.isGzipCompressedData(onceInflated))
    }

    func testStaleTrueFlagWithUncompressedBlobRemainsReadable() throws {
        let largeConfiguration = buildLargeFilterConfiguration()
        let userID = connector.userId() ?? 0
        let archivedData = try NSKeyedArchiver.archivedData(
            withRootObject: largeConfiguration,
            requiringSecureCoding: true
        )

        // Simulate downgrade rewrite: uncompressed blob left behind with stale true flag.
        userDefaults.setMPObject(archivedData, forKey: kMResponseConfigurationKey, userId: userID)
        userDefaults.setMPObject(eTag, forKey: Miscellaneous.kMPHTTPETagHeaderKey, userId: userID)
        UserDefaults.standard.set(true, forKey: kMResponseConfigurationCompressedKey)
        XCTAssertFalse(MPZipPRIVATE.isGzipCompressedData(archivedData))

        connector.compressConfigurationStorageReturnValue = false

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testMigrateUncompressedLegacyWithoutStoredFlag() throws {
        let largeConfiguration = buildLargeFilterConfiguration()
        let userID = connector.userId() ?? 0
        let archivedData = try NSKeyedArchiver.archivedData(
            withRootObject: largeConfiguration,
            requiringSecureCoding: true
        )

        userDefaults.setMPObject(archivedData, forKey: kMResponseConfigurationKey, userId: userID)
        userDefaults.setMPObject(eTag, forKey: Miscellaneous.kMPHTTPETagHeaderKey, userId: userID)
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        connector.compressConfigurationStorageReturnValue = true

        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )

        guard let migratedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: userID
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(migratedData))
        XCTAssertLessThan(migratedData.count, archivedData.count)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testMigrateConfigurationCompressionDirectCall() {
        let requestTimestamp = Date().timeIntervalSince1970
        connector.compressConfigurationStorageReturnValue = false
        let largeConfiguration = buildLargeFilterConfiguration()

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let uncompressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data")
            return
        }

        connector.compressConfigurationStorageReturnValue = true
        userDefaults.migrateConfigurationCompression()

        guard let migratedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(migratedData))
        XCTAssertLessThan(migratedData.count, uncompressedData.count)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testConfigurationCompressionMigrationIsIdempotent() {
        let requestTimestamp = Date().timeIntervalSince1970
        connector.compressConfigurationStorageReturnValue = false

        userDefaults.setConfiguration(
            buildLargeFilterConfiguration(),
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        connector.compressConfigurationStorageReturnValue = true
        _ = userDefaults.getConfiguration()

        guard let migratedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        _ = userDefaults.getConfiguration()
        userDefaults.migrateConfigurationCompression()

        guard let secondReadData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data after second read")
            return
        }

        XCTAssertEqual(migratedData, secondReadData)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testReenablingCompressionMigratesExistingUncompressedConfiguration() {
        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()

        connector.compressConfigurationStorageReturnValue = true
        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )

        connector.compressConfigurationStorageReturnValue = false
        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            false
        )
        guard let uncompressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected uncompressed configuration data")
            return
        }
        XCTAssertFalse(MPZipPRIVATE.isGzipCompressedData(uncompressedData))

        // Re-enable compression: existing uncompressed blob should be migrated again.
        connector.compressConfigurationStorageReturnValue = true
        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )

        guard let recompressedData = userDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected recompressed configuration data")
            return
        }
        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(recompressedData))
        XCTAssertLessThan(recompressedData.count, uncompressedData.count)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testRestoreMigratesUncompressedConfigurationToCompressed() {
        let standardDefaults = MPUserDefaults.standardUserDefaults(connector: connector)
        standardDefaults.deleteConfiguration()
        connector.canCreateConfigurationReturnValue = true

        let requestTimestamp = Date().timeIntervalSince1970
        let largeConfiguration = buildLargeFilterConfiguration()
        connector.compressConfigurationStorageReturnValue = false

        standardDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let uncompressedData = standardDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected stored configuration data")
            return
        }

        connector.compressConfigurationStorageReturnValue = true

        let restoredResponseConfig = MPUserDefaults.restore()
        XCTAssertNotNil(restoredResponseConfig)
        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            restoredResponseConfig?.configuration as NSDictionary?
        )

        guard let migratedData = standardDefaults.mpObject(
            forKey: kMResponseConfigurationKey,
            userId: connector.userId() ?? 0
        ) as? Data else {
            XCTFail("Expected migrated configuration data")
            return
        }

        XCTAssertTrue(MPZipPRIVATE.isGzipCompressedData(migratedData))
        XCTAssertLessThan(migratedData.count, uncompressedData.count)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey) as? Bool,
            true
        )
    }

    func testMigrateConfigurationCompressionDoesNotCreateUncompressedFlag() {
        let requestTimestamp = Date().timeIntervalSince1970
        connector.compressConfigurationStorageReturnValue = false

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationCompressedKey)

        userDefaults.migrateConfigurationCompression()

        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testLargeFilterConfigurationCompressionReducesStoredSize() {
        connector.compressConfigurationStorageReturnValue = true

        let brazeConfiguration: [String: Any] = [
            "id": 28,
            "as": ["apiKey": "test-key"],
            "hs": [
                "ec": (0..<5000).reduce(into: [String: Int]()) { $0["\($1)"] = 0 },
                "ea": (0..<5000).reduce(into: [String: Int]()) { $0["\($1)"] = 0 }
            ]
        ]

        let largeConfiguration = buildResponseConfiguration(for: [brazeConfiguration])
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            largeConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        guard let storedData = userDefaults.mpObject(forKey: "responseConfiguration", userId: connector.userId() ?? 0) as? Data
            else {
            XCTFail("Expected stored configuration data")
            return
        }

        guard let archivedData = MPZipPRIVATE.decompressedData(from: storedData) else {
            XCTFail("Expected compressed stored configuration data")
            return
        }

        XCTAssertLessThan(storedData.count, archivedData.count)
        XCTAssertEqual(
            largeConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testNullConfig() {
        let configuration1: [String: Any] = [
            "id": 42,
            "as": [
                "appId": "cool app key Update Test",
                "foo": NSNull()
            ]
        ]
        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            configuration1,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertEqual(
            configuration1 as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testSetConfigurationWhenNil() {
        XCTAssertNil(userDefaults.getConfiguration())

        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as NSDictionary?
        )
    }

    func testStringFromDeviceToken() {
        var data = Data()
        var tokenString = MPUserDefaults.stringFromDeviceToken(data)

        XCTAssertNil(tokenString)

        data = Data([0x0F])
        tokenString = MPUserDefaults.stringFromDeviceToken(data)

        XCTAssertEqual(tokenString, "0f")
    }

    func testMigrateConfiguration() {
        let userID: NSNumber = 1234
        let kMResponseConfigurationMigrationKey = "responseConfigurationMigrated"
        let kMPHTTPETagHeaderKey = "ETag"
        UserDefaults.standard.removeObject(forKey: kMResponseConfigurationMigrationKey)

        userDefaults.removeMPObject(forKey: kMPHTTPETagHeaderKey, userId: userID)
        XCTAssertNil(userDefaults.getConfiguration())

        XCTAssertNotNil(UserDefaults.standard.object(forKey: kMResponseConfigurationMigrationKey))
    }

    func testBadDataConfiguration() {
        userDefaults.deleteConfiguration()
        let kMResponseConfigurationKey = "responseConfiguration"
        let userID: NSNumber = 123

        let badBytes: [UInt8] = [0x01, 0x02, 0x03, 0x04, 0x05, 0x04, 0x01, 0x00, 0x0F]
        let badData = Data(badBytes)

        userDefaults.setMPObject(
            badData,
            forKey: kMResponseConfigurationKey,
            userId: userID
        )

        XCTAssertNil(userDefaults.getConfiguration())
    }

    func testDeleteConfiguration() {
        connector.compressConfigurationStorageReturnValue = true
        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertNotNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))

        userDefaults.deleteConfiguration()
        XCTAssertNil(userDefaults.getConfiguration())
        XCTAssertNil(UserDefaults.standard.object(forKey: kMResponseConfigurationCompressedKey))
    }

    func testValidExpandedConfigurationNoMaxAge() {
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 4000,
            maxAge: NSNumber(value: 90000)
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber,
            NSNumber(value: requestTimestamp - 4000)
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigMaxAgeHeaderKey] as? NSNumber,
            NSNumber(value: 90000)
        )

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 4000,
            maxAge: nil
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber,
            NSNumber(value: requestTimestamp - 4000)
        )

        XCTAssertNil(userDefaults[Miscellaneous.kMPConfigMaxAgeHeaderKey])
    }

    func testValidExpandedConfigurationWithNilCurrentAge() {
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0.0,
            maxAge: NSNumber(value: 90000)
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber,
            NSNumber(value: requestTimestamp)
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigMaxAgeHeaderKey] as? NSNumber,
            NSNumber(value: 90000)
        )
    }

    func testValidExpandedConfiguration() {
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 4000,
            maxAge: NSNumber(value: 90000)
        )

        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber,
            NSNumber(value: requestTimestamp - 4000)
        )

        XCTAssertEqual(
            userDefaults[Miscellaneous.kMPConfigMaxAgeHeaderKey] as? NSNumber,
            NSNumber(value: 90000)
        )
    }

    func testUnusableAgeLeavesProvisionedTimeAtRequestTime() {
        let requestTimestamp = Date().timeIntervalSince1970

        for currentAge in [-4000, -Double.infinity, Double.infinity] {
            userDefaults.setConfiguration(
                responseConfiguration,
                eTag: eTag,
                requestTimestamp: requestTimestamp,
                currentAge: currentAge,
                maxAge: nil
            )

            XCTAssertEqual(
                userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] as? NSNumber,
                NSNumber(value: requestTimestamp),
                "\(currentAge)"
            )
        }
    }

    func testConfigurationProvisionedInTheFutureIsExpired() {
        let now = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: now,
            currentAge: 0,
            maxAge: nil
        )
        XCTAssertFalse(userDefaults.isConfigurationExpired())

        userDefaults[Miscellaneous.kMPConfigProvisionedTimestampKey] = now + 86400
        XCTAssertTrue(userDefaults.isConfigurationExpired())
    }

    func testUpdateConfigurations() {
        let responseConfiguration: [String: Any] = buildResponseConfiguration(for: [configuration1])
        let requestTimestamp = Date().timeIntervalSince1970

        userDefaults.setConfiguration(
            responseConfiguration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertNotNil(userDefaults.getConfiguration())
        XCTAssertEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        let responseConfiguration2: [String: Any] = buildResponseConfiguration(for: [configuration1, configuration2])

        userDefaults.setConfiguration(
            responseConfiguration2,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertNotEqual(
            responseConfiguration as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )

        XCTAssertEqual(
            responseConfiguration2 as NSDictionary,
            userDefaults.getConfiguration() as? NSDictionary
        )
    }

    func testDeleteDueToMaxConfigAge() {
        let userDefaults = MPUserDefaults.standardUserDefaults(connector: connector)
        userDefaults.deleteConfiguration()
        connector.configMaxAgeSecondsReturnValue = 1

        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]

        XCTAssertNil(userDefaults.getConfiguration())
        let requestTimestamp = Date().timeIntervalSince1970 - 100

        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )
        XCTAssertNotNil(userDefaults.getConfiguration())

        XCTAssertTrue(MPUserDefaults.isOlderThanConfigMaxAgeSeconds())
        if MPUserDefaults.isOlderThanConfigMaxAgeSeconds() {
            MPUserDefaults.deleteConfig()
        }
        XCTAssertNil(userDefaults.getConfiguration())
    }

    func testShouldDeleteDueToMaxConfigAge() {
        let userDefaults = MPUserDefaults.standardUserDefaults(connector: connector)
        userDefaults.deleteConfiguration()
        connector.configMaxAgeSecondsReturnValue = 60

        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]
        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertFalse(MPUserDefaults.isOlderThanConfigMaxAgeSeconds())

        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp - 100.0,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertTrue(MPUserDefaults.isOlderThanConfigMaxAgeSeconds())
    }

    func testShouldDeleteDueToMaxConfigAgeWhenNil() {
        connector.configMaxAgeSecondsReturnValue = nil

        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]

        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        XCTAssertFalse(MPUserDefaults.isOlderThanConfigMaxAgeSeconds())

        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp - 1000.0,
            currentAge: 0,
            maxAge: nil
        )
        XCTAssertFalse(MPUserDefaults.isOlderThanConfigMaxAgeSeconds())
    }

    func testSaveRestore() {
        let userDefaults = MPUserDefaults.standardUserDefaults(connector: connector)
        userDefaults.deleteConfiguration()
        connector.canCreateConfigurationReturnValue = true

        var configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]

        let requestTimestamp = Date().timeIntervalSince1970
        userDefaults.setConfiguration(
            configuration,
            eTag: eTag,
            requestTimestamp: requestTimestamp,
            currentAge: 0,
            maxAge: nil
        )

        configuration = [
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]

        let restoredResponseConfig = MPUserDefaults.restore()
        XCTAssertNotNil(restoredResponseConfig)
        XCTAssertEqual(
            (restoredResponseConfig?.configuration as! [String: Any]) as NSDictionary,
            configuration as NSDictionary
        )
    }

    func testUploadSettingsStayLocalAcrossSharedGroupMigration() throws {
        let key = "mParticle::\(Miscellaneous.kMPLastUploadSettingsUserDefaultsKey)"
        let suite = "group.\(UUID().uuidString)"
        let groupDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            userDefaults.setSharedGroupIdentifier(nil)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        let localSettings = Data([1])
        let legacySettings = Data([2])
        groupDefaults.set(legacySettings, forKey: key)
        userDefaults.setLastUploadSettingsData(localSettings)
        userDefaults["mparticleKey"] = "shared-value"

        userDefaults.setSharedGroupIdentifier(suite)

        XCTAssertEqual(userDefaults.lastUploadSettingsData(), localSettings)
        XCTAssertNil(groupDefaults.data(forKey: key))
        XCTAssertEqual(groupDefaults.string(forKey: "mParticle::mparticleKey"), "shared-value")

        groupDefaults.set(legacySettings, forKey: key)
        let updatedSettings = Data([3])
        userDefaults.setMPObject(updatedSettings, forKey: Miscellaneous.kMPLastUploadSettingsUserDefaultsKey, userId: 0)
        XCTAssertEqual(userDefaults.lastUploadSettingsData(), updatedSettings)
        XCTAssertNil(groupDefaults.data(forKey: key))

        groupDefaults.set(legacySettings, forKey: key)
        userDefaults.setSharedGroupIdentifier(nil)

        XCTAssertEqual(userDefaults.lastUploadSettingsData(), updatedSettings)
        XCTAssertNil(groupDefaults.data(forKey: key))
    }

    func testRemovingUploadSettingsNeverFallsBackToAnAddedDefaultsSuite() throws {
        let key = "mParticle::\(Miscellaneous.kMPLastUploadSettingsUserDefaultsKey)"
        let suite = "group.\(UUID().uuidString)"
        let addedSuite = "group.added.\(UUID().uuidString)"
        let groupDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let addedDefaults = try XCTUnwrap(UserDefaults(suiteName: addedSuite))
        let standard = UserDefaults.standard
        standard.addSuite(named: addedSuite)
        defer {
            standard.removeSuite(named: addedSuite)
            userDefaults.setSharedGroupIdentifier(nil)
            standard.removePersistentDomain(forName: suite)
            standard.removePersistentDomain(forName: addedSuite)
        }
        let legacySettings = Data([2])
        let addedSettings = Data([9])
        addedDefaults.set(addedSettings, forKey: key)
        userDefaults.setSharedGroupIdentifier(suite)
        userDefaults.setLastUploadSettingsData(Data([1]))
        groupDefaults.set(legacySettings, forKey: key)

        userDefaults.removeLastUploadSettings()

        XCTAssertNil(userDefaults.lastUploadSettingsData())
        XCTAssertNil(groupDefaults.data(forKey: key))
        XCTAssertEqual(addedDefaults.data(forKey: key), addedSettings)

        userDefaults.setLastUploadSettingsData(Data([3]))
        groupDefaults.set(legacySettings, forKey: key)
        userDefaults.resetDefaults()

        let appDomain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        XCTAssertNil(standard.persistentDomain(forName: appDomain)?[key])
        XCTAssertNil(userDefaults.lastUploadSettingsData())
        XCTAssertNil(groupDefaults.persistentDomain(forName: suite)?[key])
        XCTAssertEqual(addedDefaults.data(forKey: key), addedSettings)

        userDefaults.setSharedGroupIdentifier(suite)
        groupDefaults.set(legacySettings, forKey: key)
        let nextSettings = Data([4])
        userDefaults.setLastUploadSettingsData(nextSettings)

        XCTAssertEqual(userDefaults.lastUploadSettingsData(), nextSettings)
        XCTAssertNil(groupDefaults.persistentDomain(forName: suite)?[key])
    }

    func testColdLaunchWithExistingGroupClearsSharedCopyWithoutDroppingLocalSettings() throws {
        let key = "mParticle::\(Miscellaneous.kMPLastUploadSettingsUserDefaultsKey)"
        let suite = "group.\(UUID().uuidString)"
        let groupDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            UserDefaults.standard.removeObject(forKey: "mParticle::coldKey")
            UserDefaults.standard.removeObject(forKey: "mParticle::coldWriteKey")
            userDefaults.setSharedGroupIdentifier(nil)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        let localSettings = Data([5])
        let legacySettings = Data([6])
        userDefaults.setSharedGroupIdentifier(nil)
        UserDefaults.standard.set(suite, forKey: "mParticle::sgi")
        userDefaults.setLastUploadSettingsData(localSettings)
        groupDefaults.set(legacySettings, forKey: key)
        UserDefaults.standard.set("local-value", forKey: "mParticle::coldKey")
        groupDefaults.set("group-value", forKey: "mParticle::coldKey")

        // Cold launch with a matching stored group id scrubs the shared copy without activating group reads/writes.
        let coldDefaults = MPUserDefaults(connector: connector)
        coldDefaults.setSharedGroupIdentifier(suite)
        XCTAssertEqual(coldDefaults.lastUploadSettingsData(), localSettings)
        XCTAssertNil(groupDefaults.data(forKey: key))
        XCTAssertEqual(coldDefaults["coldKey"] as? String, "local-value")
        coldDefaults["coldWriteKey"] = "standard-only"
        XCTAssertNil(groupDefaults.string(forKey: "mParticle::coldWriteKey"))

        // Cold launch disabling the stored group clears the shared copy while keeping local upload settings.
        groupDefaults.set(legacySettings, forKey: key)
        let disablingDefaults = MPUserDefaults(connector: connector)
        disablingDefaults.setSharedGroupIdentifier(nil)
        XCTAssertEqual(disablingDefaults.lastUploadSettingsData(), localSettings)
        XCTAssertNil(groupDefaults.data(forKey: key))
    }

    // MARK: - Thread Safety Tests

    func testUserDefaultsSingletonThreadSafety() {
        // Stress test to verify the singleton accessor is thread-safe
        // This tests the fix for the race condition in standardUserDefaults()

        let expectation = self.expectation(description: "Thread safety test completed")

        let group = DispatchGroup()
        let concurrentQueue = DispatchQueue(
            label: "com.mparticle.test.userdefaults.concurrent",
            attributes: .concurrent
        )

        let iterations = 1000

        for i in 0..<iterations {
            // Concurrent reads of the singleton
            group.enter()
            concurrentQueue.async {
                let defaults = MPUserDefaults.standardUserDefaults(connector: self.connector)
                XCTAssertNotNil(defaults)

                // Concurrent reads/writes to user defaults
                let key = "testKey_\(i % 10)"
                defaults.setMPObject(NSNumber(value: i), forKey: key, userId: 1)
                let value = defaults.mpObject(forKey: key, userId: 1)
                // Value may or may not match due to concurrent writes - that's expected
                _ = value
                group.leave()
            }

            // Also test static class methods concurrently
            group.enter()
            concurrentQueue.async {
                _ = MPUserDefaults.isOlderThanConfigMaxAgeSeconds()
                group.leave()
            }

            group.enter()
            concurrentQueue.async {
                _ = MPUserDefaults.restore()
                group.leave()
            }

            group.enter()
            concurrentQueue.async {
                MPUserDefaults.deleteConfig()
                group.leave()
            }
        }

        group.notify(queue: .main) {
            expectation.fulfill()
        }

        waitForExpectations(timeout: 30, handler: nil)
    }
}
