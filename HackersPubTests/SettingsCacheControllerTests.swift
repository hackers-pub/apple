// swiftlint:disable file_length
import Apollo
import ApolloSQLite
import Foundation
import Synchronization
@testable import HackersPub
import Testing

@Suite(.serialized)
// swiftlint:disable:next type_body_length
struct SettingsCacheControllerTests {
    @Test func vacuumPolicyControlsDisplayedPhysicalMetricAcrossThreeFreshDatabases() throws {
        for _ in 0 ..< 3 {
            let directoryURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directoryURL) }

            let vacuumingFileURL = directoryURL.appendingPathComponent("vacuuming.sqlite")
            let defaultFileURL = directoryURL.appendingPathComponent("apollo-default.sqlite")
            let configuration = ApolloCacheConfiguration(fileURL: vacuumingFileURL)
            let vacuumingCache = try #require(
                configuration.makeNormalizedCache() as? SQLiteNormalizedCache
            )
            let defaultCache = try makeDefaultSQLiteCache(fileURL: defaultFileURL)
            let emptyDatabaseSize = try ApolloSQLiteCacheMetric.physicalSize(at: vacuumingFileURL)
            let records = cacheRecords()

            let vacuumingSizes = try clearSizes(
                cache: vacuumingCache,
                fileURL: vacuumingFileURL,
                records: records
            )
            let defaultSizes = try clearSizes(
                cache: defaultCache,
                fileURL: defaultFileURL,
                records: records
            )

            #expect(vacuumingSizes.before > 1_000_000)
            #expect(vacuumingSizes.after * 4 < vacuumingSizes.before)
            #expect(vacuumingSizes.after <= emptyDatabaseSize + 16384)
            #expect(defaultSizes.after == defaultSizes.before)
        }
    }

    @Test func physicalMetricTreatsCocoaAndPOSIXMissingErrorsAsZero() throws {
        let fileURL = URL(fileURLWithPath: "/cache/apollo.sqlite")
        let missingErrors = [
            NSError(
                domain: NSCocoaErrorDomain,
                code: CocoaError.Code.fileNoSuchFile.rawValue
            ),
            NSError(
                domain: NSCocoaErrorDomain,
                code: CocoaError.Code.fileReadNoSuchFile.rawValue
            ),
            NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(POSIXErrorCode.ENOENT.rawValue)
            )
        ]

        for missingError in missingErrors {
            let fileSystem = FileAttributesStub(results: [fileURL.path: .failure(missingError)])
            #expect(try ApolloSQLiteCacheMetric.physicalSize(at: fileURL, fileSystem: fileSystem) == 0)
        }
    }

    @Test func physicalMetricRejectsMissingNonNumericAndNegativeSizes() {
        let fileURL = URL(fileURLWithPath: "/cache/apollo.sqlite")
        let invalidResults: [FileAttributeResult] = [
            .attributes([:]),
            .attributes([.size: "not-a-number"]),
            .size(-1)
        ]

        for invalidResult in invalidResults {
            let fileSystem = FileAttributesStub(results: [fileURL.path: invalidResult])
            do {
                _ = try ApolloSQLiteCacheMetric.physicalSize(at: fileURL, fileSystem: fileSystem)
                Issue.record("Expected invalid physical cache size to throw")
            } catch let ApolloSQLiteCacheMetricError.invalidFileSize(invalidURL) {
                #expect(invalidURL == fileURL)
            } catch {
                Issue.record("Unexpected physical cache size error: \(error)")
            }
        }
    }

    @Test func physicalMetricPropagatesPermissionAndIOErrors() {
        let fileURL = URL(fileURLWithPath: "/cache/apollo.sqlite")
        let failures = [
            NSError(
                domain: NSCocoaErrorDomain,
                code: CocoaError.Code.fileReadNoPermission.rawValue
            ),
            NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(POSIXErrorCode.EIO.rawValue)
            )
        ]

        for failure in failures {
            let fileSystem = FileAttributesStub(results: [fileURL.path: .failure(failure)])
            do {
                _ = try ApolloSQLiteCacheMetric.physicalSize(at: fileURL, fileSystem: fileSystem)
                Issue.record("Expected physical cache measurement to propagate \(failure)")
            } catch {
                let caughtError = error as NSError
                #expect(caughtError.domain == failure.domain)
                #expect(caughtError.code == failure.code)
            }
        }
    }

    @Test func vacuumingApolloStoreRemainsReusableAcrossConcurrentClearAndWrite() async throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let fileURL = directoryURL.appendingPathComponent("concurrent.sqlite")
        let configuration = ApolloCacheConfiguration(fileURL: fileURL)
        let store = ApolloStore(cache: configuration.makeNormalizedCache())
        let records = cacheRecords()

        async let publish: Void = store.publish(records: records)
        async let clear: Void = store.clearCache()
        try await publish
        try await clear

        try await store.publish(records: records)
        try await store.clearCache()
        #expect(try ApolloSQLiteCacheMetric.physicalSize(at: fileURL) < 100_000)
    }

    /// The app's client comes from the same function, with its own file.
    @Test func theAppClientReclaimsDiskSpaceWhenItsCacheIsCleared() async throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let fileURL = directoryURL.appendingPathComponent("client.sqlite")
        let client = makeApolloClient(cacheConfiguration: ApolloCacheConfiguration(fileURL: fileURL))

        let emptySize = try ApolloSQLiteCacheMetric.physicalSize(at: fileURL)
        try await client.store.publish(records: cacheRecords())
        #expect(try ApolloSQLiteCacheMetric.physicalSize(at: fileURL) > 1_000_000)
        try await client.clearCache()

        #expect(try ApolloSQLiteCacheMetric.physicalSize(at: fileURL) <= emptySize + 16384)
    }

    @Test func cacheSizePropagatesBackingFailure() async {
        let backing = CacheBackingSpy(size: 0, shouldFailMeasurement: true)
        let controller = SettingsCacheController(backing: backing)

        do {
            _ = try await controller.cacheSize()
            Issue.record("Expected cache size measurement failure to propagate")
        } catch CacheBackingSpyError.measurement {
            #expect(backing.events == [.measure])
        } catch {
            Issue.record("Unexpected cache size error: \(error)")
        }
    }

    @Test func clearAndMeasureReportsBestEffortWhenOnlyApolloCanReportFailures() async {
        let backing = CacheBackingSpy(size: 42)
        let controller = SettingsCacheController(backing: backing)

        let result = await controller.clearAndMeasure()

        #expect(result == .bestEffort(size: 42))
        #expect(backing.events == [.apollo, .kingfisherMemory, .kingfisherDisk, .urlCache, .measure])
    }

    @Test func clearAndMeasureReportsApolloFailureAfterClearingOtherCacheLayers() async {
        let backing = CacheBackingSpy(size: 7, shouldFailApolloClear: true)
        let controller = SettingsCacheController(backing: backing)

        let result = await controller.clearAndMeasure()

        #expect(result == .failure(size: 7))
        #expect(backing.events == [.apollo, .kingfisherMemory, .kingfisherDisk, .urlCache, .measure])
    }

    @Test func clearAndMeasureReportsMeasurementFailureWithoutInventingAZeroSize() async {
        let backing = CacheBackingSpy(size: 0, shouldFailMeasurement: true)
        let controller = SettingsCacheController(backing: backing)

        let result = await controller.clearAndMeasure()

        #expect(result == .failure(size: nil))
        #expect(backing.events == [.apollo, .kingfisherMemory, .kingfisherDisk, .urlCache, .measure])
    }

    @Test func appCacheConfigurationLivesOutsideDocumentsAndTargetsLegacyCleanup() throws {
        let appFileURL = try #require(ApolloCacheConfiguration.app.fileURL)
        let cachesURL = try #require(
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        )
        let documentsURL = try #require(
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        )

        #expect(appFileURL.standardizedFileURL == cachesURL
            .appendingPathComponent(ApolloCacheConfiguration.directoryName, isDirectory: true)
            .appendingPathComponent(ApolloCacheConfiguration.fileName)
            .standardizedFileURL)
        #expect(!appFileURL.standardizedFileURL.path.hasPrefix(documentsURL.standardizedFileURL.path))
        #expect(ApolloCacheConfiguration.app.legacyFileURL?.standardizedFileURL == documentsURL
            .appendingPathComponent(ApolloCacheConfiguration.fileName)
            .standardizedFileURL)
    }

    @Test func makeNormalizedCacheCreatesProtectedBackupExcludedDirectoryAndProtectsExistingFiles() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let cacheDirectoryURL = rootURL.appendingPathComponent(
            ApolloCacheConfiguration.directoryName,
            isDirectory: true
        )
        let fileURL = cacheDirectoryURL.appendingPathComponent(ApolloCacheConfiguration.fileName)
        let storage = RecordingApolloCacheStorageManager()
        let configuration = ApolloCacheConfiguration(fileURL: fileURL, storage: storage)

        let initialCache = try #require(configuration.makeNormalizedCache() as? SQLiteNormalizedCache)
        _ = initialCache

        let resourceValues = try cacheDirectoryURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(resourceValues.isExcludedFromBackup == true)
        #expect(storage.createdDirectories().contains {
            $0.url.standardizedFileURL == cacheDirectoryURL.standardizedFileURL &&
                $0.protection == .completeUntilFirstUserAuthentication
        })
        #expect(storage.backupExcludedDirectories().contains {
            $0.standardizedFileURL == cacheDirectoryURL.standardizedFileURL
        })
        #expect(storage.protectedItems().contains {
            $0.url.standardizedFileURL == cacheDirectoryURL.standardizedFileURL &&
                $0.protection == .completeUntilFirstUserAuthentication
        })
        #expect(storage.protectedItems().contains {
            $0.url.standardizedFileURL == fileURL.standardizedFileURL &&
                $0.protection == .completeUntilFirstUserAuthentication
        })

        let reopenStorage = RecordingApolloCacheStorageManager()
        let reopenConfiguration = ApolloCacheConfiguration(fileURL: fileURL, storage: reopenStorage)
        _ = try #require(reopenConfiguration.makeNormalizedCache() as? SQLiteNormalizedCache)

        #expect(reopenStorage.protectedItems().contains {
            $0.url.standardizedFileURL == cacheDirectoryURL.standardizedFileURL &&
                $0.protection == .completeUntilFirstUserAuthentication
        })
        #expect(reopenStorage.protectedItems().contains {
            $0.url.standardizedFileURL == fileURL.standardizedFileURL &&
                $0.protection == .completeUntilFirstUserAuthentication
        })
    }

    @Test func makeNormalizedCacheCleansUpLegacyDatabaseAndSidecars() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let legacyDirectoryURL = rootURL.appendingPathComponent("LegacyDocuments", isDirectory: true)
        let cacheDirectoryURL = rootURL.appendingPathComponent(
            ApolloCacheConfiguration.directoryName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: legacyDirectoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let legacyFileURL = legacyDirectoryURL.appendingPathComponent(ApolloCacheConfiguration.fileName)
        let unrelatedFileURL = legacyDirectoryURL.appendingPathComponent("keep.txt")
        for url in ApolloCacheConfiguration.cacheFileURLs(for: legacyFileURL) {
            try Data("legacy".utf8).write(to: url)
        }
        try Data("unrelated".utf8).write(to: unrelatedFileURL)

        let fileURL = cacheDirectoryURL.appendingPathComponent(ApolloCacheConfiguration.fileName)
        let configuration = ApolloCacheConfiguration(fileURL: fileURL, legacyFileURL: legacyFileURL)
        let cache = try #require(configuration.makeNormalizedCache() as? SQLiteNormalizedCache)
        _ = cache

        for url in ApolloCacheConfiguration.cacheFileURLs(for: legacyFileURL) {
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
        #expect(FileManager.default.fileExists(atPath: unrelatedFileURL.path))
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test func corruptCacheRebuildRemovesWalShmAndJournalSidecarsBeforeRecreatingSQLiteCache() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cacheDirectoryURL = rootURL.appendingPathComponent(
            ApolloCacheConfiguration.directoryName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: cacheDirectoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = cacheDirectoryURL.appendingPathComponent(ApolloCacheConfiguration.fileName)
        try Data("not-a-valid-sqlite-database".utf8).write(to: fileURL)
        for sidecarURL in ApolloCacheConfiguration.sidecarURLs(for: fileURL) {
            try Data("stale-sidecar".utf8).write(to: sidecarURL)
        }

        let storage = RecordingApolloCacheStorageManager()
        let configuration = ApolloCacheConfiguration(fileURL: fileURL, storage: storage)
        let rebuiltCache = try #require(configuration.makeNormalizedCache() as? SQLiteNormalizedCache)

        for sidecarURL in ApolloCacheConfiguration.sidecarURLs(for: fileURL) {
            #expect(!FileManager.default.fileExists(atPath: sidecarURL.path))
        }
        let expectedRemoved = Set(
            ApolloCacheConfiguration.cacheFileURLs(for: fileURL).map(\.standardizedFileURL)
        )
        let actualRemoved = Set(storage.removedItems().map(\.standardizedFileURL))
        #expect(expectedRemoved.isSubset(of: actualRemoved))

        _ = try rebuiltCache.merge(records: RecordSet(records: [Record(key: "probe", ["ok": true])]))
        try rebuiltCache.clear()
    }

    @Test func sidecarURLsAndRemoveCacheFilesHandleAllSQLiteSidecarsIndependently() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let fileURL = directoryURL.appendingPathComponent(ApolloCacheConfiguration.fileName)
        let sidecars = ApolloCacheConfiguration.sidecarURLs(for: fileURL)
        #expect(sidecars == [
            sidecarURL(for: fileURL, suffix: "-wal"),
            sidecarURL(for: fileURL, suffix: "-shm"),
            sidecarURL(for: fileURL, suffix: "-journal")
        ])

        try Data("wal".utf8).write(to: sidecarURL(for: fileURL, suffix: "-wal"))
        try Data("journal".utf8).write(to: sidecarURL(for: fileURL, suffix: "-journal"))

        ApolloCacheConfiguration.removeCacheFiles(at: fileURL)

        for url in ApolloCacheConfiguration.cacheFileURLs(for: fileURL) {
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
    }
}

private func cacheRecords() -> RecordSet {
    let payload = String(repeating: "cache-data-", count: 2048)
    return RecordSet(records: (0 ..< 256).map { index in
        Record(key: "record.\(index)", ["payload": "\(index)-\(payload)"])
    })
}

private func makeDefaultSQLiteCache(fileURL: URL) throws -> SQLiteNormalizedCache {
    let database = try ApolloSQLiteDatabase(fileURL: fileURL)
    try database.setJournalMode(mode: .delete)
    return try SQLiteNormalizedCache(database: database)
}

private func clearSizes(
    cache: SQLiteNormalizedCache,
    fileURL: URL,
    records: RecordSet
) throws -> (before: Int64, after: Int64) {
    try withExtendedLifetime(cache) {
        _ = try cache.merge(records: records)
        let before = try ApolloSQLiteCacheMetric.physicalSize(at: fileURL)
        try cache.clear()
        return try (before, ApolloSQLiteCacheMetric.physicalSize(at: fileURL))
    }
}

private func sidecarURL(for fileURL: URL, suffix: String) -> URL {
    fileURL.deletingLastPathComponent().appendingPathComponent(fileURL.lastPathComponent + suffix)
}

private struct FileAttributesStub: ApolloSQLiteFileSystem {
    let results: [String: FileAttributeResult]

    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        switch results[path] ?? .failure(
            NSError(domain: NSCocoaErrorDomain, code: CocoaError.Code.fileReadNoSuchFile.rawValue)
        ) {
        case let .size(size):
            return [.size: NSNumber(value: size)]
        case let .attributes(attributes):
            return attributes
        case let .failure(error):
            throw error
        }
    }
}

private enum FileAttributeResult {
    case size(Int64)
    case attributes([FileAttributeKey: Any])
    case failure(NSError)
}

private final class CacheBackingSpy: SettingsCacheBacking {
    enum Event: Equatable {
        case apollo
        case kingfisherMemory
        case kingfisherDisk
        case urlCache
        case measure
    }

    private let size: Int64
    private let shouldFailApolloClear: Bool
    private let shouldFailMeasurement: Bool
    private let recordedEvents = Mutex<[Event]>([])

    var events: [Event] {
        recordedEvents.withLock { $0 }
    }

    init(
        size: Int64,
        shouldFailApolloClear: Bool = false,
        shouldFailMeasurement: Bool = false
    ) {
        self.size = size
        self.shouldFailApolloClear = shouldFailApolloClear
        self.shouldFailMeasurement = shouldFailMeasurement
    }

    private func record(_ event: Event) {
        recordedEvents.withLock { $0.append(event) }
    }

    func clearApolloCache() async throws {
        record(.apollo)
        if shouldFailApolloClear {
            throw CacheBackingSpyError.apolloClear
        }
    }

    func clearKingfisherMemoryCache() {
        record(.kingfisherMemory)
    }

    func clearKingfisherDiskCache() async {
        record(.kingfisherDisk)
    }

    func clearSharedURLCache() {
        record(.urlCache)
    }

    func cacheSize() async throws -> Int64 {
        record(.measure)
        if shouldFailMeasurement {
            throw CacheBackingSpyError.measurement
        }
        return size
    }
}

private enum CacheBackingSpyError: Error {
    case apolloClear
    case measurement
}

private final class RecordingApolloCacheStorageManager: ApolloCacheStorageManaging, @unchecked Sendable {
    struct ProtectedEntry {
        let url: URL
        let protection: FileProtectionType
    }

    private let live = LiveApolloCacheStorageManager()
    private let lock = NSLock()
    private var createdDirectoryEntries: [ProtectedEntry] = []
    private var backupExcludedDirectoryURLs: [URL] = []
    private var protectedItemEntries: [ProtectedEntry] = []
    private var removedItemURLs: [URL] = []

    func createDirectory(at url: URL, protection: FileProtectionType) throws {
        try live.createDirectory(at: url, protection: protection)
        lock.lock()
        createdDirectoryEntries.append(ProtectedEntry(url: url, protection: protection))
        lock.unlock()
    }

    func excludeFromBackup(directoryURL: URL) throws {
        try live.excludeFromBackup(directoryURL: directoryURL)
        lock.lock()
        backupExcludedDirectoryURLs.append(directoryURL)
        lock.unlock()
    }

    func setProtection(_ protection: FileProtectionType, at url: URL) throws {
        try live.setProtection(protection, at: url)
        lock.lock()
        protectedItemEntries.append(ProtectedEntry(url: url, protection: protection))
        lock.unlock()
    }

    func fileExists(at url: URL) -> Bool {
        live.fileExists(at: url)
    }

    func removeItem(at url: URL) throws {
        lock.lock()
        removedItemURLs.append(url)
        lock.unlock()
        try live.removeItem(at: url)
    }

    func createdDirectories() -> [ProtectedEntry] {
        lock.lock()
        defer { lock.unlock() }
        return createdDirectoryEntries
    }

    func backupExcludedDirectories() -> [URL] {
        lock.lock()
        defer { lock.unlock() }
        return backupExcludedDirectoryURLs
    }

    func protectedItems() -> [ProtectedEntry] {
        lock.lock()
        defer { lock.unlock() }
        return protectedItemEntries
    }

    func removedItems() -> [URL] {
        lock.lock()
        defer { lock.unlock() }
        return removedItemURLs
    }
}
