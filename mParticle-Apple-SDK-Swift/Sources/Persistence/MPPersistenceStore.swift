import Foundation
import SQLite3
#if os(iOS)
import UIKit
#endif

@objc(MPPersistenceStorePRIVATE)
public final class MPPersistenceStorePRIVATE: NSObject {
    static let defaultMaxPendingWrites = 100
    static let defaultMaxPendingBytes = 2 * 1024 * 1024
    static let defaultMaxMigrationAttempts = 3

    static var defaultProtectedDataNotificationName: Notification.Name? {
        #if os(iOS)
        return UIApplication.protectedDataDidBecomeAvailableNotification
        #else
        return nil
        #endif
    }

    private let fileSystem: MPPersistenceFileSystemPRIVATE
    private let logger: MPLog
    private let mpidProvider: () -> NSNumber
    private let uploadSettingsCodec: MPUploadSettingsCoding?
    private let isOptedOut: () -> Bool
    private let maxPendingWrites: Int
    private let maxPendingBytes: Int
    private let maxMigrationAttempts: Int
    private let notificationCenter: NotificationCenter
    private let replayQueue: DispatchQueue
    private var migrator: MPDatabaseMigratorPRIVATE?
    private var failedMigrationAttempts = 0
    private var protectedDataObserver: NSObjectProtocol?
    private(set) var connection: MPSQLiteConnection?
    private var isDatabaseSetUp = false
    private var pendingMpidZeroRemap: NSNumber?
    // Lock hierarchy (always acquired in this order): writeLock -> connectionLock -> pendingWritesLock.
    let writeLock = NSRecursiveLock()
    private let connectionLock = NSLock()
    private let pendingWritesLock = NSLock()
    private var pendingMessages: [MPMessagePRIVATE] = []
    private var pendingBytes = 0
    @objc public let databasePath: String

    var isDatabaseOpen: Bool {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        return connection != nil
    }

    var pendingWriteCount: Int {
        pendingWritesLock.lock()
        defer { pendingWritesLock.unlock() }
        return pendingMessages.count
    }

    var hasPendingWrites: Bool {
        pendingWriteCount > 0
    }

    init(
        fileSystem: MPPersistenceFileSystemPRIVATE,
        logger: MPLog,
        openImmediately: Bool = true,
        mpidProvider: @escaping () -> NSNumber = { MPUserDefaults.storedMpId() },
        uploadSettingsCodec: MPUploadSettingsCoding? = nil,
        isOptedOut: @escaping () -> Bool = { false },
        migrator: MPDatabaseMigratorPRIVATE? = nil,
        notificationCenter: NotificationCenter = .default,
        protectedDataNotificationName: Notification.Name? = MPPersistenceStorePRIVATE.defaultProtectedDataNotificationName,
        maxPendingWrites: Int = MPPersistenceStorePRIVATE.defaultMaxPendingWrites,
        maxPendingBytes: Int = MPPersistenceStorePRIVATE.defaultMaxPendingBytes,
        maxMigrationAttempts: Int = MPPersistenceStorePRIVATE.defaultMaxMigrationAttempts,
        replayQueue: DispatchQueue = DispatchQueue(label: "com.mparticle.persistence.replay", qos: .utility)
    ) {
        self.fileSystem = fileSystem
        self.logger = logger
        self.mpidProvider = mpidProvider
        self.uploadSettingsCodec = uploadSettingsCodec
        self.isOptedOut = isOptedOut
        self.migrator = migrator
        self.notificationCenter = notificationCenter
        self.maxPendingWrites = max(0, maxPendingWrites)
        self.maxPendingBytes = max(0, maxPendingBytes)
        self.maxMigrationAttempts = max(1, maxMigrationAttempts)
        self.replayQueue = replayQueue

        fileSystem.migrateLegacyDatabaseDirectoryIfNeeded()
        fileSystem.removeLegacySessionNumberFileIfNeeded()
        let databaseName = MPPersistenceSchemaPRIVATE.databaseName(
            for: MPPersistenceSchemaPRIVATE.currentDatabaseVersion
        )
        databasePath = fileSystem.resolvedDatabasePath(databaseName: databaseName)
        super.init()

        if let protectedDataNotificationName {
            protectedDataObserver = notificationCenter.addObserver(
                forName: protectedDataNotificationName,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.scheduleProtectedDataReplay()
            }
        }

        do {
            if openImmediately {
                _ = try openConnection()
            } else {
                connectionLock.lock()
                defer { connectionLock.unlock() }
                // Raise the protection of a file from an earlier SDK version before any connection
                // holds it open.
                fileSystem.protectDatabaseFiles(atPath: databasePath)
                try runPendingMigrationIfNeeded()
                try setupDatabase()
            }
        } catch {
            logger.error("Failed to initialize persistence database: \(error)")
        }
    }

    deinit {
        if let protectedDataObserver {
            notificationCenter.removeObserver(protectedDataObserver)
        }
    }

    @objc(initWithFileSystem:logger:uploadSettingsCodec:)
    public convenience init(
        fileSystem: MPPersistenceFileSystemPRIVATE,
        logger: MPLog,
        uploadSettingsCodec: MPUploadSettingsCoding
    ) {
        self.init(
            fileSystem: fileSystem,
            logger: logger,
            uploadSettingsCodec: uploadSettingsCodec,
            migrator: nil
        )
    }

    @objc(initWithFileSystem:logger:uploadSettingsCodec:migrator:)
    public convenience init(
        fileSystem: MPPersistenceFileSystemPRIVATE,
        logger: MPLog,
        uploadSettingsCodec: MPUploadSettingsCoding,
        migrator: MPDatabaseMigratorPRIVATE?
    ) {
        self.init(
            fileSystem: fileSystem,
            logger: logger,
            openImmediately: true,
            mpidProvider: { MPUserDefaults.storedMpId() },
            uploadSettingsCodec: uploadSettingsCodec,
            isOptedOut: { false },
            migrator: migrator
        )
    }

    @discardableResult
    func openDatabase() throws -> Bool {
        let connection = try openConnection()
        if hasPendingWrites {
            replayPendingWrites(using: connection)
        }
        return true
    }

    func openConnection() throws -> MPSQLiteConnection {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        if let connection {
            return connection
        }
        fileSystem.protectDatabaseFiles(atPath: databasePath)
        if !isDatabaseSetUp {
            // A launch before the first unlock after a reboot cannot migrate or open a protected
            // file, so any pending migration and setup run at the first open that can read it.
            try runPendingMigrationIfNeeded()
            do {
                try setupDatabase()
            } catch {
                if Self.isRetryableError(error) {
                    throw error
                }
                logger.error("Failed to set up persistence database: \(error)")
            }
        }
        let opened = try MPSQLiteConnection(path: databasePath, logger: logger)
        connection = opened
        migrator = nil
        fileSystem.excludeDatabaseFromBackup(atPath: databasePath)
        if let targetMpid = pendingMpidZeroRemap {
            do {
                try applyMpidZeroRemap(to: targetMpid, using: opened)
                pendingMpidZeroRemap = nil
            } catch {
                logger.error("Failed to apply deferred MPID-zero remap: \(error)")
            }
        }
        return opened
    }

    func closeDatabase() {
        connectionLock.lock()
        defer { connectionLock.unlock() }
        connection?.close()
        connection = nil
    }

    func resetDatabase() {
        writeLock.lock()
        defer { writeLock.unlock() }
        clearPendingWrites()
        connectionLock.lock()
        pendingMpidZeroRemap = nil
        connectionLock.unlock()
        closeDatabase()
        fileSystem.removeDatabaseFileIfExists(atPath: databasePath)
    }

    func resetDatabaseForWorkspaceSwitching() throws {
        writeLock.lock()
        defer { writeLock.unlock() }
        clearPendingWrites()
        let connection = try openConnection()
        defer {
            closeDatabase()
        }
        for statement in MPPersistenceSchemaPRIVATE.workspaceSwitchDeleteStatements {
            guard let statement = statement as? String else {
                continue
            }
            do {
                try connection.execute(statement)
            } catch {
                logger.error("Failed to delete workspace persistence records: \(error)")
            }
        }
    }

    func deleteRecordsOlderThan(_ timestamp: TimeInterval) throws {
        try openDatabase()
        guard let connection else {
            return
        }
        try connection.transaction {
            for sql in MPDatabaseMigrationLogicPRIVATE.deleteRecordsOlderThanStatements {
                guard let sql = sql as? String else {
                    continue
                }
                let statement = try connection.prepare(sql)
                try statement.bind(timestamp, at: 1)
                guard try statement.step() == .done else {
                    continue
                }
            }
        }
    }

    func purgeMemory() {
        connection?.releaseMemory()
    }

    func currentMpid() -> NSNumber {
        mpidProvider()
    }

    func encodeUploadSettings(_ settings: NSObject) -> Data? {
        uploadSettingsCodec?.archiveUploadSettings(settings)
    }

    func decodeUploadSettings(_ data: Data) -> NSObject? {
        uploadSettingsCodec?.unarchiveUploadSettings(data)
    }

    func shouldSuppress(_ upload: MPUploadPRIVATE, optedOut: Bool) -> Bool {
        (optedOut || isOptedOut()) && !upload.containsOptOutMessage
    }

    func requireConnection() throws -> MPSQLiteConnection {
        let connection = try openConnection()
        if hasPendingWrites {
            replayPendingWrites(using: connection)
        }
        return connection
    }

    private func setupDatabase() throws {
        var database = try MPSQLiteConnection(path: databasePath, logger: logger)
        do {
            guard try database.integrityCheck() else {
                throw MPSQLiteError(code: SQLITE_CORRUPT, message: "Database is corrupted", sql: nil)
            }
        } catch {
            // Only a corrupt file is replaced. A file the device cannot read yet, such as a
            // protected file before the first unlock, keeps its queued events.
            guard Self.shouldRecreateDatabase(after: error) else {
                throw error
            }
            logger.error("Database is corrupted; recreating it.")
            database.close()
            fileSystem.removeDatabaseFileIfExists(atPath: databasePath)
            database = try MPSQLiteConnection(path: databasePath, logger: logger)
        }

        let versionQuery = try database.prepare("PRAGMA user_version")
        let userVersion: Int32
        if try versionQuery.step() == .row {
            userVersion = versionQuery.int(at: 0)
        } else {
            userVersion = 0
        }

        let currentVersion = MPPersistenceSchemaPRIVATE.currentDatabaseVersion.int32Value
        guard userVersion != currentVersion else {
            isDatabaseSetUp = true
            return
        }

        for statement in MPPersistenceSchemaPRIVATE.createTableStatements {
            guard let statement = statement as? String else {
                continue
            }
            try database.execute(statement)
        }
        try database.execute(
            MPPersistenceSchemaPRIVATE.userVersionPragma(
                for: MPPersistenceSchemaPRIVATE.currentDatabaseVersion
            )
        )
        isDatabaseSetUp = true
    }

    func bufferPendingMessage(_ message: MPMessagePRIVATE) {
        guard maxPendingWrites > 0, maxPendingBytes > 0 else {
            return
        }
        let messageBytes = message.messageData?.count ?? 0
        guard messageBytes <= maxPendingBytes else {
            logger.debug("Pre-unlock message exceeds buffer byte cap; dropping.")
            return
        }
        pendingWritesLock.lock()
        defer { pendingWritesLock.unlock() }
        while !pendingMessages.isEmpty,
              pendingMessages.count >= maxPendingWrites || pendingBytes + messageBytes > maxPendingBytes {
            let evicted = pendingMessages.removeFirst()
            pendingBytes -= evicted.messageData?.count ?? 0
            logger.debug("Pre-unlock persistence buffer full; evicted oldest pending message.")
        }
        pendingMessages.append(message)
        pendingBytes += messageBytes
    }

    func remapPendingMessagesFromMpidZero(to mpid: NSNumber) {
        pendingWritesLock.lock()
        defer { pendingWritesLock.unlock() }
        for message in pendingMessages where message.userId.int64Value == 0 {
            message.userId = mpid
        }
    }

    func clearPendingWrites() {
        pendingWritesLock.lock()
        defer { pendingWritesLock.unlock() }
        pendingMessages.removeAll()
        pendingBytes = 0
    }

    func replayPendingWrites() {
        writeLock.lock()
        defer { writeLock.unlock() }
        do {
            let connection = try openConnection()
            try replayPendingWritesLocked(using: connection)
        } catch {
            logger.error("Failed to open persistence database for pending writes: \(error)")
        }
    }

    func replayPendingWrites(using connection: MPSQLiteConnection) {
        writeLock.lock()
        defer { writeLock.unlock() }
        try? replayPendingWritesLocked(using: connection)
    }

    func replayPendingWritesLocked(using connection: MPSQLiteConnection) throws {
        pendingWritesLock.lock()
        let batch = pendingMessages
        pendingMessages.removeAll()
        pendingBytes = 0
        pendingWritesLock.unlock()

        guard !batch.isEmpty else {
            return
        }

        for (index, message) in batch.enumerated() {
            do {
                try insertMessage(message, using: connection)
            } catch {
                if Self.isRetryableError(error) {
                    requeuePendingMessages(Array(batch[index...]))
                    logger.error("Deferred remaining pre-unlock writes: \(error)")
                    throw error
                }
                logger.error("Failed to replay buffered persistence message: \(error)")
            }
        }
    }

    private func requeuePendingMessages(_ remaining: [MPMessagePRIVATE]) {
        guard maxPendingWrites > 0, maxPendingBytes > 0, !remaining.isEmpty else {
            return
        }
        pendingWritesLock.lock()
        defer { pendingWritesLock.unlock() }
        var combined = remaining + pendingMessages
        var totalBytes = combined.reduce(0) { $0 + ($1.messageData?.count ?? 0) }
        while !combined.isEmpty, combined.count > maxPendingWrites || totalBytes > maxPendingBytes {
            let evicted = combined.removeFirst()
            totalBytes -= evicted.messageData?.count ?? 0
        }
        pendingMessages = combined
        pendingBytes = totalBytes
    }

    private func scheduleProtectedDataReplay() {
        replayQueue.async { [weak self] in
            self?.replayPendingWrites()
        }
    }

    func recordPendingMpidZeroRemap(_ mpid: NSNumber) {
        connectionLock.lock()
        if pendingMpidZeroRemap == nil {
            pendingMpidZeroRemap = mpid
        }
        connectionLock.unlock()
    }

    func clearPendingMpidZeroRemap() {
        connectionLock.lock()
        pendingMpidZeroRemap = nil
        connectionLock.unlock()
    }

    private func runPendingMigrationIfNeeded() throws {
        guard let version = fileSystem.versionNeedingMigration(from: MPPersistenceSchemaPRIVATE.databaseVersions) else {
            return
        }
        guard let migrator else {
            if !FileManager.default.fileExists(atPath: databasePath) {
                throw MPSQLiteError(code: SQLITE_CANTOPEN, message: "An earlier database awaits migration", sql: nil)
            }
            return
        }
        do {
            try migrator.migrate(from: version)
            self.migrator = nil
            failedMigrationAttempts = 0
        } catch {
            if Self.isRetryableError(error) {
                failedMigrationAttempts += 1
                if failedMigrationAttempts < maxMigrationAttempts {
                    throw error
                }
                logger.error(
                    "Migration from version \(version) failed after \(failedMigrationAttempts) attempts; "
                        + "continuing with current database: \(error)"
                )
            } else {
                logger.error(
                    "Migration from version \(version) failed permanently; "
                        + "continuing with current database: \(error)"
                )
            }
            self.migrator = nil
            failedMigrationAttempts = 0
        }
    }

    static func shouldRecreateDatabase(after error: Error) -> Bool {
        guard let error = error as? MPSQLiteError else {
            return false
        }
        let primaryCode = error.code & 0xFF
        return primaryCode == SQLITE_CORRUPT || primaryCode == SQLITE_NOTADB
    }

    static func isPreUnlockError(_ error: Error) -> Bool {
        guard let sqliteError = error as? MPSQLiteError else {
            return false
        }
        let primaryCode = sqliteError.code & 0xFF
        return primaryCode == SQLITE_CANTOPEN
            || primaryCode == SQLITE_PERM
            || primaryCode == SQLITE_AUTH
            || primaryCode == SQLITE_IOERR
            || primaryCode == SQLITE_READONLY
    }

    static func isRetryableError(_ error: Error) -> Bool {
        if isPreUnlockError(error) {
            return true
        }
        guard let sqliteError = error as? MPSQLiteError else {
            return false
        }
        let primaryCode = sqliteError.code & 0xFF
        return primaryCode == SQLITE_BUSY
            || primaryCode == SQLITE_FULL
            || primaryCode == SQLITE_NOMEM
    }
}
