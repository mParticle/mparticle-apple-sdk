import Foundation
import UIKit

/// What the backend's collaborators call back on the controller that owns them. Each call goes
/// through the Objective-C runtime, so an Objective-C test's partial mock of the controller sees it.
/// The optional requirements are the ones the controller's Objective-C boundary category implements,
/// because they handle Objective-C types or, for the upload builder context, a persistence block that may
/// return nil; the class's own implementation does not provide them.
@objc(MPBackendAssemblyOwner)
public protocol MPBackendAssemblyOwner: NSObjectProtocol {
    @objc(persistence) func persistence() -> MPBackendPersistence?
    @objc(messageBuilderContext) func messageBuilderContext() -> MPMessageBuilderContext
    @objc(uploadBuilderContext) optional func uploadBuilderContext() -> MPUploadBuilderContext
    /// Waits for kits, then uploads.
    @objc(uploadFromBackendWithCompletionHandler:) func upload(completionHandler: (() -> Void)?)
    @objc(requestConfigFromBackend) func requestConfig()
    @objc(uploadNetworking) func uploadNetworking() -> MPBackendUploadNetworking?
    @objc(createPendingSessionWithUUID:) optional func createPendingSession(uuid: String)
    @objc(setPendingSessionStartTime:) optional func setPendingSessionStartTime(_ timestamp: Double)
    @objc(clearPendingSession) optional func clearPendingSession()
    @objc(backendDelegate) func backendDelegate() -> MPBackendControllerDelegate?
    @objc(setPersistence:) func setPersistence(_ persistence: MPBackendPersistence?)
    /// Batches the stored messages under `settings`, through the controller, which takes them as
    /// they were stored, including none.
    @objc(prepareBatchesForUploadSettings:) optional func prepareBatches(forUploadSettings settings: NSObject?)
    @objc(clearEmptyTimedEvents) func clearEmptyTimedEvents()
    /// The session attribution requests use; a test substitutes one that never reaches the network.
    @objc(attributionURLSession) func attributionURLSession() -> URLSession
    /// Saves a message through the controller, where an Objective-C test's partial mock sees it.
    @objc(saveMessage:updateSession:) func saveMessage(_ message: MPMessagePRIVATE, updateSession: Bool)
}

/// Builds the backend controller's collaborators once, with the controller. Callbacks hold the
/// controller weakly and reach the SDK instance through the host.
final class MPBackendAssembly {
    let sessionDependencies: MPBackendSessionDependencies
    let messageWriter: MPBackendMessageWriter
    let userAttributeWriter: MPBackendUserAttributeWriter
    let identityWriter: MPBackendIdentityWriter
    let sessionAttributeWriter: MPBackendSessionAttributeWriter
    let searchAdsAttribution: MPSearchAdsAttribution
    let startupCoordinator: MPBackendStartupCoordinator
    let messageLogger: MPBackendMessageLogger
    let eventLogger: MPBackendEventLogger
    let errorReporter: MPBackendErrorReporter
    let sessionLifecycleDependencies: MPBackendSessionLifecycleDependencies
    let sessionCoordinator: MPBackendSessionCoordinator
    let lifecycleCoordinator: MPBackendLifecycleCoordinator
    let uploadCoordinator: MPBackendUploadCoordinator

    init(state: MPBackendSessionState, host: MPBackendHost, owner: MPBackendAssemblyOwner) {
        let dependencies = MPBackendSessionDependencies(
            persistence: { [weak owner] in owner?.persistence() },
            stateMachine: { host.stateMachine() },
            makeMessageContext: { [weak owner] in
                owner?.messageBuilderContext() ?? MPMessageBuilderContext(dataPlanId: nil, dataPlanVersion: nil, logger: nil)
            },
            runningInBackground: { MPStateMachinePRIVATE.runningInBackground() },
            // Queued work takes a strong reference when it is queued, so the controller lives until the
            // work runs, and skips the work if the controller was already gone.
            enqueueOnMessage: { [weak owner] block in
                let backend = owner
                host.messageQueue().async { if backend != nil { block() } }
            },
            upload: { [weak owner] completion in owner?.upload(completionHandler: completion) },
            logger: { host.sdkLogger() }
        )
        let writer = MPBackendMessageWriter(state: state, dependencies: dependencies)
        let attributes = MPBackendUserAttributeDependencies(
            userDefaults: { host.userDefaults() },
            currentUserId: { host.mpId() },
            optOut: { host.optOut() },
            nullSentinel: host.nullUserAttributeValue(),
            validateAndLogAttribute: { MPBackendAttributeValidation.validate(key: $0, value: $1, host: host) }
        )
        let attributeWriter = MPBackendUserAttributeWriter(
            state: state, dependencies: dependencies, writer: writer, attributes: attributes
        )
        let identities = MPBackendIdentityWriter(state: state, dependencies: dependencies, writer: writer, host: host)
        let errors = MPBackendErrorDependencies(
            maxBytesPerEvent: { MPPersistenceSchemaPRIVATE.maxBytesPerEvent(for: $0) },
            crashMaxPLReportLength: { host.crashMaxPLReportLength() },
            optOut: { host.optOut() }
        )
        let sessionLifecycle = MPBackendSessionLifecycleDependencies(
            automaticSessionTracking: { host.automaticSessionTracking() },
            sessionStartContext: { [weak owner] in host.sessionStartContext(forBackend: owner) },
            currentUserID: { host.mpId() },
            applicationInfo: { host.applicationInfo(stateMachine: host.stateMachine()) },
            deviceInfo: { host.deviceInfo(forMpid: $0) },
            executeOnMessage: { [weak owner] block in
                let backend = owner
                host.executeOnMessage { if backend != nil { block() } }
            },
            schedule: { [weak owner] delay, block in
                let backend = owner
                host.messageQueue().asyncAfter(deadline: .now() + delay) { if backend != nil { block() } }
            },
            createPendingSession: { [weak owner] in owner?.createPendingSession?(uuid: $0) },
            setPendingSessionStartTime: { [weak owner] in owner?.setPendingSessionStartTime?($0) },
            clearPendingSession: { [weak owner] in owner?.clearPendingSession?() },
            // The delegate is read on the main thread, and the controller is held until then.
            broadcastBegin: { [weak owner] session in
                let backend = owner
                host.executeOnMain { backend?.backendDelegate()?.sessionDidBegin(session) }
            },
            broadcastEnd: { [weak owner] session in
                let backend = owner
                host.executeOnMain { backend?.backendDelegate()?.sessionDidEnd(session) }
            },
            clearEmptyTimedEvents: { [weak owner] in owner?.clearEmptyTimedEvents() }
        )
        let sessions = MPBackendSessionCoordinator(
            state: state, dependencies: dependencies, lifecycle: sessionLifecycle, writer: writer
        )
        let lifecycle = MPBackendLifecycleCoordinator(
            state: state,
            dependencies: dependencies,
            sessionDependencies: sessionLifecycle,
            lifecycle: MPBackendLifecycleDependencies(
                persistenceMaxAge: { host.persistenceMaxAge() },
                setRunningInBackground: { MPStateMachinePRIVATE.setRunningInBackground($0) },
                clearIdentityCache: { host.clearExpiredIdentityCache() },
                requestConfig: { [weak owner] in owner?.requestConfig() }
            ),
            sessions: sessions,
            writer: writer,
            scheduling: MPBackendAssembly.scheduling(host: host)
        )
        let uploads = MPBackendUploadCoordinator(
            persistence: { [weak owner] in owner?.persistence() },
            stateMachine: { host.stateMachine() },
            makeContext: { [weak owner] in owner?.uploadBuilderContext?() },
            makeBuilder: { [weak owner] group, messages, settings, context in
                guard owner != nil else { return nil }
                let builder = MPUploadBuilderPRIVATE(
                    mpid: group.mpid, sessionId: group.sessionId, messages: messages,
                    sessionTimeout: lifecycle.sessionTimeout, uploadInterval: lifecycle.uploadInterval,
                    dataPlanId: group.dataPlanId, dataPlanVersion: group.dataPlanVersion,
                    uploadSettings: settings, context: context
                )
                let userAttributes = attributeWriter.userAttributes(forUserId: group.mpid) as? [String: Any] ?? [:]
                let deletedKeys = attributeWriter.deletedUserAttributes(forUserId: group.mpid)
                _ = builder?.withUserAttributes(userAttributes, deletedUserAttributes: deletedKeys)
                _ = builder?.withUserIdentities(identities.userIdentities(forUserId: group.mpid) as? [NSDictionary] ?? [])
                return builder
            },
            clearDeletedAttributes: { group, hasUploads in
                // The builder sends deletions only in a batch with a session id and at least one
                // built upload, so a group without either leaves its user's keys pending for that
                // user's next session batch.
                guard group.sessionId != nil, hasUploads else { return }
                attributeWriter.clearDeletedUserAttributes(forUserId: group.mpid)
            },
            limits: host.uploadBatchLimits(),
            dependencies: MPBackendUploadDependencies(
                network: { [weak owner] in owner?.uploadNetworking() },
                shouldDelayForKits: { host.shouldDelayUploadForKits() },
                shouldDelayForWebView: { host.shouldDelayUploadForWebView() },
                schedule: { delay, block in host.messageQueue().asyncAfter(deadline: .now() + delay, execute: block) },
                logger: { host.sdkLogger() }
            ),
            currentSettings: { host.currentUploadSettings() }
        )

        sessionDependencies = dependencies
        messageWriter = writer
        userAttributeWriter = attributeWriter
        identityWriter = identities
        sessionAttributeWriter = MPBackendSessionAttributeWriter(dependencies: dependencies, host: host)
        let attribution = MPSearchAdsAttribution(host: host, owner: owner)
        searchAdsAttribution = attribution
        startupCoordinator = MPBackendStartupCoordinator(
            host: host, owner: owner, state: state, dependencies: dependencies, writer: writer,
            sessions: sessions, lifecycle: lifecycle, attribution: attribution
        )
        messageLogger = MPBackendMessageLogger(state: state, dependencies: dependencies, host: host, owner: owner)
        eventLogger = MPBackendEventLogger(
            state: state, dependencies: dependencies, host: host, sessions: sessions, owner: owner
        )
        errorReporter = MPBackendErrorReporter(state: state, dependencies: dependencies, writer: writer, errors: errors)
        sessionLifecycleDependencies = sessionLifecycle
        sessionCoordinator = sessions
        lifecycleCoordinator = lifecycle
        uploadCoordinator = uploads
    }

    /// UIApplication access for background-task handling. A missing application (an app extension,
    /// or before launch) answers 0, the invalid task identifier, as Objective-C messaging nil did.
    private static func scheduling(host: MPBackendHost) -> MPBackendLifecycleSchedulingDependencies {
        MPBackendLifecycleSchedulingDependencies(
            messageQueue: { host.messageQueue() },
            executeOnMain: { host.executeOnMain($0) },
            executeOnMainSync: { DispatchQueue.main.sync(execute: $0) },
            makeApplication: {
                let application = MPApplication_PRIVATE.sharedUIApplication()
                return MPBackendBackgroundApplication(
                    applicationState: { MPApplication_PRIVATE.sharedUIApplication()?.applicationState.rawValue ?? 0 },
                    timeRemaining: { application?.backgroundTimeRemaining ?? 0 }
                )
            },
            beginBackgroundTask: { expiration in
                let identifier = MPApplication_PRIVATE.sharedUIApplication()?.beginBackgroundTask(expirationHandler: expiration)
                return UInt(bitPattern: identifier?.rawValue ?? UIBackgroundTaskIdentifier.invalid.rawValue)
            },
            endBackgroundTask: { identifier in
                MPApplication_PRIVATE.sharedUIApplication()?
                    .endBackgroundTask(UIBackgroundTaskIdentifier(rawValue: Int(bitPattern: identifier)))
            },
            isAppExtension: { MPStateMachinePRIVATE.isAppExtension() },
            isDevelopment: { host.isDevelopmentEnvironment() },
            invalidBackgroundTask: UInt(bitPattern: UIBackgroundTaskIdentifier.invalid.rawValue)
        )
    }
}
