import UIKit
import XCTest
@testable import mParticle_Apple_SDK_Swift

final class MPBackendStartupCoordinatorTests: XCTestCase {
    private var host = MPBackendFakeHost(defaults: MPBackendMemoryUserDefaults())
    private var owner: MPBackendFakeOwner!
    private var assembly: MPBackendAssembly!
    private var state = MPBackendSessionState()
    private let persistence = MPBackendRecordingPersistence()

    override func setUp() {
        super.setUp()
        host = MPBackendFakeHost(defaults: MPBackendMemoryUserDefaults())
        host.persistenceValue = persistence
        owner = MPBackendFakeOwner(host: host)
        owner.persistenceValue = persistence
        state = MPBackendSessionState()
        assembly = MPBackendAssembly(state: state, host: host, owner: owner)
    }

    override func tearDown() {
        assembly.lifecycleCoordinator.endUploadTimer()
        super.tearDown()
    }

    private var startup: MPBackendStartupCoordinator { assembly.startupCoordinator }

    private func drainMessageQueue() {
        for _ in 0..<4 { host.queue.sync {} }
    }

    private func savedTypes() -> [String] {
        persistence.savedMessages.compactMap(\.messageType)
    }

    private func start(apiKey: String = "key", firstRun: Bool = false, completed: (() -> Void)? = nil) {
        startup.start(
            apiKey: apiKey, secret: "secret", networkOptions: nil, firstRun: firstRun,
            installationType: .knownSameVersion, startKitsAsync: false, completionHandler: { completed?() }
        )
        drainMessageQueue()
    }

    func testStartRecordsTheKeysAndStartsKits() {
        var completions = 0
        start(completed: { completions += 1 })

        XCTAssertEqual(host.machine.apiKey, "key")
        XCTAssertEqual(host.machine.secret, "secret")
        XCTAssertEqual(host.machine.installationType, MPInstallationTypeSwift.knownSameVersion.rawValue)
        XCTAssertTrue(host.calls.contains("initializeKits"))
        XCTAssertTrue(host.calls.contains("openPersistence"))
        XCTAssertEqual(host.storedUploadSettings.map(\.apiKey), ["key"])
        XCTAssertEqual(completions, 1)
    }

    func testStartWhileOptedOutStartsNoKitsAndNoSession() {
        host.isOptedOut = true

        start()

        XCTAssertFalse(host.calls.contains("initializeKits"))
        XCTAssertNil(state.session)
    }

    func testStartBeginsASessionWhenTheAppAllowsIt() {
        start()

        XCTAssertNotNil(state.session)
        XCTAssertTrue(savedTypes().contains("ss"))
    }

    func testAWorkspaceSwitchBatchesUnderTheLastSettings() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = "old"
        let queued = MPMessagePRIVATE(
            sessionId: nil, messageId: 5, uuid: "queued-5", messageType: "e",
            messageData: Data("{}".utf8), timestamp: 120, uploadStatus: 1,
            userId: 1, dataPlanId: nil, dataPlanVersion: nil
        )
        persistence.messagesForUploading = NSMutableDictionary(dictionary: [
            NSNumber(value: 1): [NSNumber(value: -1): ["0": [NSNumber(value: 0): [queued]]]]
        ])

        start(apiKey: "new")

        XCTAssertEqual(owner.preparedUploadSettings.count, 1)
        XCTAssertTrue(owner.preparedUploadSettings.first.flatMap { $0 } === last)
        XCTAssertTrue(persistence.deletedMessages.isEmpty)
        XCTAssertEqual(persistence.deletedAllSessionsCount, 0)
        XCTAssertTrue(host.calls.contains("deleteCachedConfiguration"))
        XCTAssertTrue(host.calls.contains("restoreCachedConfiguration"))
    }

    func testTheSameWorkspaceDoesNotBatch() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = "key"

        start(apiKey: "key")

        XCTAssertTrue(owner.preparedUploadSettings.isEmpty)
        XCTAssertFalse(host.calls.contains("deleteCachedConfiguration"))
        XCTAssertTrue(host.calls.contains("restoreCachedConfiguration"))
    }

    func testAStartWithoutStoredSettingsDeletesQueuedRecordsInsteadOfBatching() {
        let queued = MPMessagePRIVATE(
            sessionId: nil, messageId: 7, uuid: "queued-7", messageType: "e",
            messageData: Data("{}".utf8), timestamp: 120, uploadStatus: 1,
            userId: 1, dataPlanId: nil, dataPlanVersion: nil
        )
        persistence.messagesForUploading = NSMutableDictionary(dictionary: [
            NSNumber(value: 1): [NSNumber(value: -1): ["0": [NSNumber(value: 0): [queued]]]]
        ])

        start()

        XCTAssertTrue(owner.preparedUploadSettings.isEmpty)
        XCTAssertEqual(persistence.deletedMessages.map(\.messageId), [7])
        XCTAssertEqual(persistence.deletedNetworkPerformanceMessagesCount, 1)
        XCTAssertEqual(persistence.deletedAllSessionsCount, 1)
        XCTAssertTrue(host.calls.contains("deleteCachedConfiguration"))
        XCTAssertEqual(host.storedUploadSettings.map(\.apiKey), ["key"])
        XCTAssertTrue(host.calls.contains("restoreCachedConfiguration"))
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
    }

    func testStoredSettingsWithAnEmptyWorkspaceKeyDeleteQueuedRecords() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = ""
        let queued = MPMessagePRIVATE(
            sessionId: nil, messageId: 9, uuid: "queued-9", messageType: "e",
            messageData: Data("{}".utf8), timestamp: 120, uploadStatus: 1,
            userId: 1, dataPlanId: nil, dataPlanVersion: nil
        )
        persistence.messagesForUploading = NSMutableDictionary(dictionary: [
            NSNumber(value: 1): [NSNumber(value: -1): ["0": [NSNumber(value: 0): [queued]]]]
        ])

        start(apiKey: "new")

        XCTAssertTrue(owner.preparedUploadSettings.isEmpty)
        XCTAssertEqual(persistence.deletedMessages.map(\.messageId), [9])
        XCTAssertEqual(persistence.deletedNetworkPerformanceMessagesCount, 1)
        XCTAssertEqual(persistence.deletedAllSessionsCount, 1)
        XCTAssertTrue(host.calls.contains("deleteCachedConfiguration"))
        XCTAssertEqual(host.storedUploadSettings.map(\.apiKey), ["new"])
    }

    func testAFirstRunWritesTheFirstRunMessageAndStartsUploading() {
        start(firstRun: true)

        XCTAssertTrue(savedTypes().contains("fr"))
        XCTAssertTrue(savedTypes().contains("ast"))
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
    }

    func testTheLaunchIsRecordedOnceWhenAttributionAndTheTimeoutBothFinish() {
        host.collectsSearchAdsAttribution = true
        startup.attributionTimeout = 0.05

        start()
        let timeoutPassed = expectation(description: "the attribution timeout has fired")
        host.queue.asyncAfter(deadline: .now() + 0.2) { timeoutPassed.fulfill() }
        wait(for: [timeoutPassed], timeout: 2)
        drainMessageQueue()

        XCTAssertEqual(savedTypes().filter { $0 == "ast" }.count, 1)
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
    }

    func testAReleasedControllerSkipsTheDeferredStart() {
        // No temporary session: its begin broadcast holds the controller until the main queue runs.
        host.beginsSessions = false
        var completions = 0
        host.queue.suspend()
        startup.start(
            apiKey: "key", secret: "secret", networkOptions: nil, firstRun: true,
            installationType: .knownSameVersion, startKitsAsync: false, completionHandler: { completions += 1 }
        )
        owner = nil
        host.queue.resume()
        drainMessageQueue()

        XCTAssertEqual(completions, 0)
        XCTAssertFalse(host.calls.contains("openPersistence"))
    }

    func testAnInstallIsForwardedAndStartsASession() throws {
        host.machine.installationType = MPInstallationTypeSwift.knownInstall.rawValue

        startup.processDidFinishLaunching(nil)
        drainMessageQueue()

        XCTAssertEqual(owner.delegate.calls, ["forwardLogInstall"])
        XCTAssertNotNil(state.session)
        let launch = try XCTUnwrap(persistence.savedMessages.first { $0.messageType == "ast" })
        let info = try XCTUnwrap(launch.dictionaryRepresentation() as? [String: Any])
        XCTAssertEqual(info["ifr"] as? Bool, true)
        XCTAssertEqual(info["t"] as? String, "app_init")
        XCTAssertTrue(host.calls.contains("updateStoredVersionAndBuildNumbers"))
    }

    func testAnUpgradeIsForwarded() {
        host.machine.installationType = MPInstallationTypeSwift.knownUpgrade.rawValue

        startup.processDidFinishLaunching(nil)
        drainMessageQueue()

        XCTAssertEqual(owner.delegate.calls, ["forwardLogUpdate"])
    }

    func testTheURLTheAppWasOpenedFromIsRecorded() throws {
        let url = try XCTUnwrap(URL(string: "https://www.example.com/landing"))
        let activity = NSUserActivity(activityType: "test")
        activity.webpageURL = url
        let notification = Notification(
            name: UIApplication.didFinishLaunchingNotification, object: nil,
            userInfo: [UIApplication.LaunchOptionsKey
            .userActivityDictionary: ["UIApplicationLaunchOptionsUserActivityKey": activity]]
        )
        startup.didFinishLaunchingNotification = notification

        startup.processDidFinishLaunching(startup.didFinishLaunchingNotification)

        XCTAssertEqual(host.machine.launchInfo?.url, url)
        XCTAssertNil(startup.didFinishLaunchingNotification)
    }

    func testStartSavesLaunchMessageBeforeInitiatingUpload() {
        var savedAtUpload: [String]?
        owner.onUpload = { [weak self] in
            savedAtUpload = self?.savedTypes()
        }

        start(firstRun: true)

        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
        XCTAssertTrue(savedAtUpload?.contains("ast") == true)
    }

    func testStartEndsPreviousOpenSessionWithoutUploadingBeforeLaunchSave() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = "key"
        let previous = MPSessionPRIVATE(startTime: 10, userId: 1, uuid: "previous")
        previous.sessionId = 7
        persistence.sessions = [previous]
        var savedAtUpload: [String]?
        var endedSessionIdsAtUpload: [NSNumber]?
        owner.onUpload = { [weak self] in
            savedAtUpload = self?.savedTypes()
            endedSessionIdsAtUpload = self?.persistence.savedMessages
                .filter { $0.messageType == "se" }
                .compactMap(\.sessionId)
        }

        start(firstRun: true)

        XCTAssertEqual(persistence.deletedAllSessionsCount, 0)
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
        XCTAssertEqual(savedAtUpload, ["ss", "se", "fr", "ast"])
        XCTAssertEqual(endedSessionIdsAtUpload, [NSNumber(value: 7)])

        let mainDrained = expectation(description: "main queue session-end broadcast drained")
        DispatchQueue.main.async { mainDrained.fulfill() }
        wait(for: [mainDrained], timeout: 2)
        XCTAssertEqual(owner.delegate.calls.filter { $0 == "sessionDidEnd" }.count, 1)
    }

    func testStartEndsPreviousOpenSessionBeforeInstallSessionBegins() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = "key"
        host.beginsSessions = false
        let previous = MPSessionPRIVATE(startTime: 10, userId: 1, uuid: "previous")
        previous.sessionId = 7
        persistence.sessions = [previous]
        var savedAtUpload: [String]?
        var endedSessionIdsAtUpload: [NSNumber]?
        owner.onUpload = { [weak self] in
            savedAtUpload = self?.savedTypes()
            endedSessionIdsAtUpload = self?.persistence.savedMessages
                .filter { $0.messageType == "se" }
                .compactMap(\.sessionId)
        }

        startup.start(
            apiKey: "key", secret: "secret", networkOptions: nil, firstRun: true,
            installationType: .knownInstall, startKitsAsync: false, completionHandler: {}
        )
        drainMessageQueue()

        XCTAssertEqual(persistence.deletedAllSessionsCount, 0)
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
        XCTAssertEqual(savedAtUpload, ["se", "fr", "ss", "ast"])
        XCTAssertEqual(endedSessionIdsAtUpload, [NSNumber(value: 7)])
        XCTAssertEqual(state.session?.sessionId, 42)

        let mainDrained = expectation(description: "main queue session-end broadcast drained")
        DispatchQueue.main.async { mainDrained.fulfill() }
        wait(for: [mainDrained], timeout: 2)
        XCTAssertEqual(owner.delegate.calls.filter { $0 == "sessionDidEnd" }.count, 1)
    }

    func testStartRecordsLaunchBookkeepingBeforeBeginningSession() {
        let defaults = host.defaults
        var initialLaunchTimeAtStart: Any?
        var launchCountAtStart: Int?
        var launchCountSinceUpgradeAtStart: Int?
        var upgradeDateAtStart: Any?
        host.onApplicationInfo = {
            initialLaunchTimeAtStart = defaults[MPApplicationKeys.kMPAppInitialLaunchTimeKey]
            launchCountAtStart = (defaults[MPApplicationKeys.kMPAppLaunchCountKey] as? NSNumber)?.intValue
            launchCountSinceUpgradeAtStart = (
                defaults[MPApplicationKeys.kMPAppLaunchCountSinceUpgradeKey] as? NSNumber
            )?.intValue
            upgradeDateAtStart = defaults[MPApplicationKeys.kMPAppUpgradeDateKey]
        }
        start()

        XCTAssertNotNil(initialLaunchTimeAtStart)
        XCTAssertEqual(launchCountAtStart, 1)
        XCTAssertEqual(launchCountSinceUpgradeAtStart, 1)
        XCTAssertNotNil(upgradeDateAtStart)

        let mainDrained = expectation(description: "main queue launch block drained")
        DispatchQueue.main.async { mainDrained.fulfill() }
        wait(for: [mainDrained], timeout: 2)

        XCTAssertEqual((defaults[MPApplicationKeys.kMPAppLaunchCountKey] as? NSNumber)?.intValue, 1)
        XCTAssertEqual((defaults[MPApplicationKeys.kMPAppLaunchCountSinceUpgradeKey] as? NSNumber)?.intValue, 1)
    }

    func testStartRecoveryWithSessionEndTriggerWaitsForAttributionBeforeUploading() {
        let last = NSObject()
        host.lastUploadSettingsValue = last
        host.uploadSettingsApiKeys[ObjectIdentifier(last)] = "key"
        host.machine.triggerMessageTypes = ["se"]
        host.collectsSearchAdsAttribution = true
        host.attributionTokenValue = "token"
        startup.attributionTimeout = 60

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeldAttributionURLProtocol.self]
        let session = URLSession(configuration: configuration)
        owner.attributionSession = session
        defer {
            HeldAttributionURLProtocol.finishAll()
            HeldAttributionURLProtocol.reset()
            session.invalidateAndCancel()
        }

        let previous = MPSessionPRIVATE(startTime: 10, userId: 1, uuid: "previous")
        previous.sessionId = 7
        persistence.sessions = [previous]

        let attributionStarted = expectation(description: "attribution request held open")
        HeldAttributionURLProtocol.reset()
        HeldAttributionURLProtocol.setOnStart { attributionStarted.fulfill() }

        let uploaded = expectation(description: "upload called after attribution")
        uploaded.assertForOverFulfill = false
        var savedAtUpload: [String]?
        var endedSessionIdsAtUpload: [NSNumber]?
        owner.onUpload = { [weak self] in
            savedAtUpload = self?.savedTypes()
            endedSessionIdsAtUpload = self?.persistence.savedMessages
                .filter { $0.messageType == "se" }
                .compactMap(\.sessionId)
            uploaded.fulfill()
        }

        start(firstRun: true)
        wait(for: [attributionStarted], timeout: 5)
        drainMessageQueue()

        XCTAssertEqual(persistence.deletedAllSessionsCount, 0)
        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 0)
        XCTAssertEqual(savedTypes(), ["ss", "se", "fr"])

        HeldAttributionURLProtocol.finishAll()
        wait(for: [uploaded], timeout: 5)
        drainMessageQueue()

        XCTAssertEqual(owner.calls.filter { $0 == "upload" }.count, 1)
        XCTAssertEqual(savedAtUpload, ["ss", "se", "fr", "ast"])
        XCTAssertEqual(endedSessionIdsAtUpload, [NSNumber(value: 7)])
        let storedAttribution = host.machine.searchAdsInfo["Version4.0"] as? [String: Any]
        XCTAssertEqual(storedAttribution?["iad-attribution"] as? Bool, true)
    }
}

/// Holds Search Ads attribution requests open until the test releases them.
private final class HeldAttributionURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var onStart: (() -> Void)?
    private static var pending: [HeldAttributionURLProtocol] = []

    static func reset() {
        lock.lock()
        onStart = nil
        pending.removeAll()
        lock.unlock()
    }

    static func setOnStart(_ handler: @escaping () -> Void) {
        lock.lock()
        onStart = handler
        lock.unlock()
    }

    static func finishAll() {
        lock.lock()
        let active = pending
        pending.removeAll()
        lock.unlock()

        for proto in active {
            let url = proto.request.url ?? URL(fileURLWithPath: "/")
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            if let response {
                proto.client?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            }
            proto.client?.urlProtocol(proto, didLoad: Data(#"{"attribution":true}"#.utf8))
            proto.client?.urlProtocolDidFinishLoading(proto)
        }
    }

    override static func canInit(with _: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self.pending.append(self)
        let handler = Self.onStart
        Self.onStart = nil
        Self.lock.unlock()
        handler?()
    }

    override func stopLoading() {
        Self.lock.lock()
        Self.pending.removeAll { $0 === self }
        Self.lock.unlock()
    }
}
