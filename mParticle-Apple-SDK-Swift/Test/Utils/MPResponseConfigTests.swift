import XCTest
@testable import mParticle_Apple_SDK_Swift

class MPResponseConfigTests: XCTestCase {
    var connector: MPUserDefaultsConnectorMock!

    override func setUp() {
        super.setUp()
        connector = MPUserDefaultsConnectorMock()
    }

    func testIgnoresLegacyDirectRoutingConfig() {
        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigKitsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigCustomModuleSettingsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigTriggerKey: NSNull(),
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeIgnore,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112,
            "dur": false
        ]
        let connector = MPUserDefaultsConnectorMock()
        let responseConfig = MPResponseConfig(configuration: configuration, connector: connector)

        XCTAssertNotNil(responseConfig, "Config should parse successfully even with legacy dur key")
    }

    func testUpdateCustomModuleSettingsOnRestore() {
        let cmsDictionary: [[String: Any]] = [
            [
                "id": 11,
                "pr": [
                    [
                        "f": "NSUserDefaults",
                        "m": 0,
                        "ps": [
                            [
                                "k": "APP_MEASUREMENT_VISITOR_ID",
                                "d": "%gn%",
                                "n": "vid",
                                "t": 1
                            ],
                            [
                                "k": "ADOBEMOBILE_STOREDDEFAULTS_AID",
                                "d": "%oaid%",
                                "n": "aid",
                                "t": 1
                            ],
                            [
                                "k": "ADB_LIFETIME_VALUE",
                                "d": "0",
                                "n": "ltv",
                                "t": 1
                            ],
                            [
                                "k": "OMCK1",
                                "d": "%dt%",
                                "n": "id",
                                "t": 1
                            ],
                            [
                                "k": "OMCK6",
                                "d": "0",
                                "n": "l",
                                "t": 2
                            ],
                            [
                                "k": "OMCK5",
                                "d": "%dt%",
                                "n": "lud",
                                "t": 1
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigKitsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigCustomModuleSettingsKey: cmsDictionary,
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigTriggerKey: NSNull(),
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeForce,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]

        let responseConfig = MPResponseConfig(configuration: configuration, connector: connector)
        XCTAssertNotNil(responseConfig)
        XCTAssertNotNil(connector.configureCustomModulesCustomModuleSettingsParams)
        XCTAssertEqual(1, connector.configureCustomModulesCustomModuleSettingsParams?.count)
        let customModules = connector.configureCustomModulesCustomModuleSettingsParams
        let customModule = customModules?[0] as? NSDictionary
        let prArray = customModule?["pr"] as! NSArray
        let psArray = (prArray[0] as! NSDictionary)["ps"] as! NSArray
        XCTAssertEqual((psArray[0] as! NSDictionary)["n"] as? String, "vid")
        XCTAssertEqual((psArray[1] as! NSDictionary)["n"] as? String, "aid")
    }

    func testInvalidConfigurations() {
        let configuration = [String: Any]()
        let responseConfig = MPResponseConfig(configuration: configuration, connector: connector)
        XCTAssertNil(responseConfig, "Should have been nil.")
    }

    func testInstance() {
        let configuration: [String: Any] = [
            RemoteConfig.kMPRemoteConfigKitsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigCustomModuleSettingsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigTriggerKey: NSNull(),
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeIgnore,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]
        let responseConfig = MPResponseConfig(configuration: configuration, connector: connector)

        XCTAssertNotNil(responseConfig, "Should not have been nil.")
    }

    private func configuration(withKits kits: [[String: Any]]) -> [String: Any] {
        [
            RemoteConfig.kMPRemoteConfigKitsKey: kits,
            RemoteConfig.kMPRemoteConfigCustomModuleSettingsKey: NSNull(),
            RemoteConfig.kMPRemoteConfigRampKey: 100,
            RemoteConfig.kMPRemoteConfigTriggerKey: NSNull(),
            RemoteConfig.kMPRemoteConfigExceptionHandlingModeKey: RemoteConfig.kMPRemoteConfigExceptionHandlingModeIgnore,
            RemoteConfig.kMPRemoteConfigSessionTimeoutKey: 112
        ]
    }

    private var consentFilteredKitBeforeAnUnfilteredOne: [[String: Any]] {
        [
            ["id": 1, "as": [String: Any](), ConsentFilteringSwift.kMPConsentKitFilter: ["i": true]],
            ["id": 2, "as": [String: Any]()]
        ]
    }

    func testOneConsentFilteredKitDefersEveryKitUntilIdentityIsKnown() {
        // The filter on the first kit decides, whatever the kits after it carry.
        connector.userIdValue = 0

        let responseConfig = MPResponseConfig(
            configuration: configuration(withKits: consentFilteredKitBeforeAnUnfilteredOne),
            connector: connector
        )

        XCTAssertNotNil(responseConfig)
        XCTAssertEqual(connector.deferredKitConfiguration?.count, 2)
    }

    func testKnownIdentityDoesNotDeferConsentFilteredKits() {
        connector.userIdValue = 1

        let responseConfig = MPResponseConfig(
            configuration: configuration(withKits: consentFilteredKitBeforeAnUnfilteredOne),
            connector: connector
        )

        XCTAssertNotNil(responseConfig)
        XCTAssertNil(connector.deferredKitConfiguration)
    }

    func testResponseConfigAutoLogPageViewExactStringSemantics() {
        let localConnector = MPUserDefaultsConnectorMock()

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [
                    RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: "True"
                ]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, true)

        _ = MPResponseConfig(
            configuration: [RemoteConfig.kMPRemoteConfigRampKey: 100],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [
                    RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: "true"
                ]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [
                    RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: true
                ]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [
                    RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: NSNull()
                ]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [:]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)

        _ = MPResponseConfig(
            configuration: [
                RemoteConfig.kMPRemoteConfigFlagsKey: [
                    RemoteConfig.kMPRemoteConfigAutoLogPageViewKey: "True"
                ]
            ],
            connector: localConnector
        )
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, true)

        let emptyConfig = MPResponseConfig(configuration: [:], connector: localConnector)
        XCTAssertNil(emptyConfig)
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.last, false)
        XCTAssertEqual(localConnector.enableAutoLogPageViewValues.count, 8)
    }
}
