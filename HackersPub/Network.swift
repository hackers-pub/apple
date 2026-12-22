@_spi(Unsafe) import Apollo
@_spi(Unsafe) import ApolloAPI
import ApolloSQLite
import Foundation

/// Binds every GraphQL request issued inside `AuthRequestCredentialBinding.$current.withValue`
/// to the session its caller captured. `AuthInterceptor` validates the live token it is about to
/// attach; on mismatch the request fails before it is sent.
struct AuthRequestCredentialBinding: Sendable {
    /// Throws when `liveToken` does not belong to the bound session.
    let validate: @Sendable (_ liveToken: String?) throws -> Void

    @TaskLocal static var current: AuthRequestCredentialBinding?

    /// The credential for closing a session on the server after it has ended on this device.
    @TaskLocal static var endedSessionToken: String?

    /// Set by a caller that finds out itself what a rejected session means, such as account deletion.
    @TaskLocal static var handlesRejection = false
}

/// Authorization interceptor that adds auth token to GraphQL requests
struct AuthInterceptor: GraphQLInterceptor {
    typealias SessionTokenSource = @Sendable () async -> String?

    /// Hops to the main actor to read the live token.
    static let liveSessionToken: SessionTokenSource = { await AuthManager.shared.sessionToken }

    /// Gets the token that the server did not recognize. Must return quickly: the response waits for it.
    typealias SessionRejectionHandler = @Sendable (_ token: String) async -> Void

    static let confirmLiveSession: SessionRejectionHandler = { token in
        await AuthManager.shared.sessionWasRejected(token: token)
    }

    private let sessionToken: SessionTokenSource
    private let sessionRejected: SessionRejectionHandler

    init(
        sessionToken: @escaping SessionTokenSource = Self.liveSessionToken,
        sessionRejected: @escaping SessionRejectionHandler = Self.confirmLiveSession
    ) {
        self.sessionToken = sessionToken
        self.sessionRejected = sessionRejected
    }

    func intercept<Request: GraphQLRequest>(
        request: Request,
        next: NextInterceptorFunction<Request>
    ) async throws -> InterceptorResultStream<Request> {
        var modifiedRequest = request

        // Get token from AuthManager on main actor. A bound request carries exactly the token that
        // was validated, so a session switch after this read cannot swap its credential.
        let token = if let endedToken = AuthRequestCredentialBinding.endedSessionToken {
            endedToken
        } else {
            await sessionToken()
        }
        if let binding = AuthRequestCredentialBinding.current {
            try binding.validate(token)
        }
        if let token {
            modifiedRequest.additionalHeaders["Authorization"] = "Bearer \(token)"
        }

        // Proceed to next interceptor with modified request
        let results = await next(modifiedRequest)
        guard let token, AuthRequestCredentialBinding.endedSessionToken == nil,
              !AuthRequestCredentialBinding.handlesRejection
        else {
            return results
        }

        // Every request can be the first to find out that the session was ended elsewhere.
        let sessionRejected = sessionRejected
        return await results
            .map { parsed in
                if Self.saysSignedOut(parsed.result) { await sessionRejected(token) }
                return parsed
            }
            .mapErrors { error in
                if (error as? ResponseCodeInterceptor.ResponseCodeError)?.response.statusCode == 401 {
                    await sessionRejected(token)
                }
                throw error
            }
    }

    /// The server answers an unknown session like a guest: `viewer` is null, mutations return
    /// `NotAuthenticatedError`, and fields only for members fail with an error that says so. Any other
    /// error is no sign, because it can also null a field.
    private static func saysSignedOut(_ response: GraphQLResponse<some GraphQLOperation>) -> Bool {
        guard response.source == .server else { return false }
        if let errors = response.errors, !errors.isEmpty {
            return errors.contains { UserFacingErrorMapper.category(forGraphQLErrors: [$0]) == .signedOut }
        }
        guard let fields = response.data?.__data._data else { return false }
        if let viewer = fields["viewer"], !(viewer is DataDict) { return true }
        return fields.values.contains { value in
            (value as? DataDict)?._data["__typename"] as? String == "NotAuthenticatedError"
        }
    }
}

/// Custom interceptor provider for Apollo iOS 2.0
struct CustomInterceptorProvider: InterceptorProvider {
    private let sessionToken: AuthInterceptor.SessionTokenSource
    private let sessionRejected: AuthInterceptor.SessionRejectionHandler

    init(
        sessionToken: @escaping AuthInterceptor.SessionTokenSource = AuthInterceptor.liveSessionToken,
        sessionRejected: @escaping AuthInterceptor.SessionRejectionHandler = AuthInterceptor.confirmLiveSession
    ) {
        self.sessionToken = sessionToken
        self.sessionRejected = sessionRejected
    }

    func graphQLInterceptors<Operation: GraphQLOperation>(for operation: Operation) -> [any GraphQLInterceptor] {
        return [AuthInterceptor(sessionToken: sessionToken, sessionRejected: sessionRejected)]
            + DefaultInterceptorProvider.shared.graphQLInterceptors(for: operation)
    }
}

// Configure Apollo client with custom network transport and persistent SQLite store
private let url = AppOrigin.current.graphQLURL
private let urlSession: URLSession = {
    // Use a dedicated session that bypasses local HTTP response caching so
    // pull-to-refresh always fetches fresh timeline data from the network.
    let configuration = URLSessionConfiguration.ephemeral
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.urlCache = nil
    configuration.httpAdditionalHeaders = [
        "Cache-Control": "no-cache",
        "Pragma": "no-cache"
    ]
    #if DEBUG
        E2ELaunchConfiguration.installBlocker(in: configuration)
    #endif
    return URLSession(configuration: configuration)
}()

protocol ApolloCacheStorageManaging: Sendable {
    func createDirectory(at url: URL, protection: FileProtectionType) throws
    func excludeFromBackup(directoryURL: URL) throws
    func setProtection(_ protection: FileProtectionType, at url: URL) throws
    func fileExists(at url: URL) -> Bool
    func removeItem(at url: URL) throws
}

struct LiveApolloCacheStorageManager: ApolloCacheStorageManaging {
    func createDirectory(at url: URL, protection: FileProtectionType) throws {
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: protection]
        )
    }

    func excludeFromBackup(directoryURL: URL) throws {
        var mutableDirectoryURL = directoryURL
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try mutableDirectoryURL.setResourceValues(resourceValues)
    }

    func setProtection(_ protection: FileProtectionType, at url: URL) throws {
        try FileManager.default.setAttributes(
            [.protectionKey: protection],
            ofItemAtPath: url.path
        )
    }

    func fileExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func removeItem(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }
}

struct ApolloCacheConfiguration: Sendable {
    static let directoryName = "ApolloCache"
    static let fileName = "apollo_cache.sqlite"
    static let sidecarSuffixes = ["-wal", "-shm", "-journal"]
    static let app = ApolloCacheConfiguration(
        fileURL: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent(appFileName),
        legacyFileURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(fileName)
    )

    private static var appFileName: String {
        #if DEBUG
            if let fileName = E2ELaunchConfiguration.apolloCacheFileName { return fileName }
        #endif
        return fileName
    }

    let fileURL: URL?
    let legacyFileURL: URL?
    private let storage: any ApolloCacheStorageManaging

    init(
        fileURL: URL?,
        legacyFileURL: URL? = nil,
        storage: any ApolloCacheStorageManaging = LiveApolloCacheStorageManager()
    ) {
        self.fileURL = fileURL
        self.legacyFileURL = legacyFileURL
        self.storage = storage
    }

    static func sidecarURLs(for fileURL: URL) -> [URL] {
        let directoryURL = fileURL.deletingLastPathComponent()
        let fileName = fileURL.lastPathComponent
        return sidecarSuffixes.map { suffix in
            directoryURL.appendingPathComponent(fileName + suffix)
        }
    }

    static func cacheFileURLs(for fileURL: URL) -> [URL] {
        [fileURL] + sidecarURLs(for: fileURL)
    }

    static func removeCacheFiles(
        at fileURL: URL,
        storage: any ApolloCacheStorageManaging = LiveApolloCacheStorageManager()
    ) {
        for url in cacheFileURLs(for: fileURL) {
            try? storage.removeItem(at: url)
        }
    }

    func makeNormalizedCache() -> any NormalizedCache {
        if let legacyFileURL, legacyFileURL.standardizedFileURL != fileURL?.standardizedFileURL {
            Self.removeCacheFiles(at: legacyFileURL, storage: storage)
        }

        guard let fileURL else {
            return InMemoryNormalizedCache()
        }

        prepareCacheStorage(for: fileURL)

        do {
            let cache = try makeSQLiteCache(fileURL: fileURL)
            applyProtectionToExistingCacheFiles(at: fileURL)
            return cache
        } catch {
            print("Failed to open Apollo SQLite cache, recreating it: \(error)")
            Self.removeCacheFiles(at: fileURL, storage: storage)
        }

        prepareCacheStorage(for: fileURL)

        do {
            let cache = try makeSQLiteCache(fileURL: fileURL)
            applyProtectionToExistingCacheFiles(at: fileURL)
            return cache
        } catch {
            print("Failed to recreate Apollo SQLite cache, falling back to memory cache: \(error)")
            return InMemoryNormalizedCache()
        }
    }

    private func prepareCacheStorage(for fileURL: URL) {
        let directoryURL = fileURL.deletingLastPathComponent()
        do {
            try storage.createDirectory(
                at: directoryURL,
                protection: .completeUntilFirstUserAuthentication
            )
        } catch {
            #if DEBUG
                NSLog("Failed to create Apollo cache directory: \(String(describing: error))")
            #endif
        }

        applyProtection(to: directoryURL)

        do {
            try storage.excludeFromBackup(directoryURL: directoryURL)
        } catch {
            #if DEBUG
                NSLog("Failed to exclude Apollo cache directory from backup: \(String(describing: error))")
            #endif
        }

        applyProtectionToExistingCacheFiles(at: fileURL)
    }

    private func applyProtectionToExistingCacheFiles(at fileURL: URL) {
        for url in Self.cacheFileURLs(for: fileURL) where storage.fileExists(at: url) {
            applyProtection(to: url)
        }
    }

    private func applyProtection(to url: URL) {
        do {
            try storage.setProtection(.completeUntilFirstUserAuthentication, at: url)
        } catch {
            #if DEBUG
                NSLog("Failed to apply file protection to \(url.lastPathComponent): \(String(describing: error))")
            #endif
        }
    }

    private func makeSQLiteCache(fileURL: URL) throws -> SQLiteNormalizedCache {
        let database = try ApolloSQLiteDatabase(fileURL: fileURL)
        try database.setJournalMode(mode: .delete)
        return try SQLiteNormalizedCache(database: database, shouldVacuumOnClear: true)
    }
}

protocol ApolloSQLiteFileSystem {
    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any]
}

private struct LiveApolloSQLiteFileSystem: ApolloSQLiteFileSystem {
    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        try FileManager.default.attributesOfItem(atPath: path)
    }
}

enum ApolloSQLiteCacheMetricError: Error {
    case invalidFileSize(URL)
}

enum ApolloSQLiteCacheMetric {
    static func physicalSize(
        at fileURL: URL,
        fileSystem: any ApolloSQLiteFileSystem = LiveApolloSQLiteFileSystem()
    ) throws -> Int64 {
        try ApolloCacheConfiguration.cacheFileURLs(for: fileURL).reduce(into: Int64(0)) { total, url in
            total += try fileSize(at: url, fileSystem: fileSystem)
        }
    }

    private static func fileSize(
        at fileURL: URL,
        fileSystem: any ApolloSQLiteFileSystem
    ) throws -> Int64 {
        do {
            let attributes = try fileSystem.attributesOfItem(atPath: fileURL.path)
            guard let size = attributes[.size] as? NSNumber,
                  size.int64Value >= 0
            else {
                throw ApolloSQLiteCacheMetricError.invalidFileSize(fileURL)
            }
            return size.int64Value
        } catch {
            if isMissingFileError(error) {
                return 0
            }
            throw error
        }
    }

    private static func isMissingFileError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        // swiftlint:disable opening_brace
        if nsError.domain == NSCocoaErrorDomain,
           [
               CocoaError.Code.fileNoSuchFile.rawValue,
               CocoaError.Code.fileReadNoSuchFile.rawValue
           ].contains(nsError.code)
        {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain,
           nsError.code == Int(POSIXErrorCode.ENOENT.rawValue)
        {
            return true
        }
        // swiftlint:enable opening_brace
        if let underlyingError = nsError.userInfo[NSUnderlyingErrorKey] as? any Error {
            return isMissingFileError(underlyingError)
        }
        return false
    }
}

func makeApolloClient(cacheConfiguration: ApolloCacheConfiguration) -> ApolloClient {
    let store = ApolloStore(cache: cacheConfiguration.makeNormalizedCache())
    return ApolloClient(
        networkTransport: RequestChainNetworkTransport(
            urlSession: urlSession,
            interceptorProvider: CustomInterceptorProvider(),
            store: store,
            endpointURL: url
        ),
        store: store
    )
}

let apolloClient = makeApolloClient(cacheConfiguration: .app)
