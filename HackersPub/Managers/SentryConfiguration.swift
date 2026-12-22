import Foundation
import SentrySwift

/// Sets up the Sentry SDK: what it records, and what is removed before anything is kept or sent.
enum SentryConfiguration {
    static func apply(
        to options: Options,
        dsn: String,
        gitCommit: String?,
        recordsReplay: Bool,
        origin: AppOrigin = .current
    ) {
        options.dsn = dsn
        if let gitCommit, !gitCommit.isEmpty {
            options.initialScope = { @Sendable scope in
                scope.setTag(value: gitCommit, key: "git_commit")
                return scope
            }
        }
        #if DEBUG
            options.environment = "development"
            options.tracesSampleRate = 1.0
        #else
            options.environment = "production"
            options.tracesSampleRate = 0.1
        #endif

        options.sessionReplay.sessionSampleRate = 0
        options.sessionReplay.onErrorSampleRate = recordsReplay ? 1 : 0
        options.sessionReplay.maskAllText = true
        options.sessionReplay.maskAllImages = true

        options.sendDefaultPii = false
        options.reportAccessibilityIdentifier = false
        // Other servers have no use for the trace headers, and could link requests with them.
        options.tracePropagationTargets = [traceTarget(for: origin)].compactMap(\.self)
        options.beforeBreadcrumb = SentryScrubber.scrub(breadcrumb:)
        options.beforeSend = SentryScrubber.scrub(event:)
        options.beforeSendSpan = SentryScrubber.scrub(span:)
        // Closing the SDK would otherwise block the interface while it uploads.
        options.shutdownTimeInterval = 0
    }

    /// Matches the origin itself, and not a host that merely starts like it.
    static func traceTarget(for origin: AppOrigin) -> NSRegularExpression? {
        let prefix = NSRegularExpression.escapedPattern(for: origin.baseURL.absoluteString)
        return try? NSRegularExpression(pattern: "^\(prefix)(?=[/?#]|$)", options: .caseInsensitive)
    }
}

extension DiagnosticsReporter.SDK {
    static let sentry = Self(
        start: { recordsReplay in
            #if DEBUG
                guard E2ELaunchConfiguration.current == nil else { return }
            #endif
            guard let dsn = Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String,
                  !dsn.isEmpty else { return }
            let options = Options()
            SentryConfiguration.apply(
                to: options,
                dsn: dsn,
                gitCommit: Bundle.main.object(forInfoDictionaryKey: "SentryGitCommit") as? String,
                recordsReplay: recordsReplay && !ProcessInfo.processInfo.isiOSAppOnMac
            )
            SentrySDK.start(options: options)
            #if DEBUG
                SentrySDK.logger.info("Hackers' Pub started")
            #endif
        },
        stop: { SentrySDK.close() },
        setUser: { id in SentrySDK.setUser(id.map { User(userId: $0) }) }
    )
}
