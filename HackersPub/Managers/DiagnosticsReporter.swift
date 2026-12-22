import Foundation

/// Crash and performance reports. When the person turns them off, nothing is recorded or sent.
@MainActor
final class DiagnosticsReporter {
    /// What this app needs from the reporting SDK.
    struct SDK {
        let start: @MainActor (_ recordsReplay: Bool) -> Void
        let stop: @MainActor () -> Void
        let setUser: @MainActor (_ id: String?) -> Void
    }

    static let shared = DiagnosticsReporter(sdk: .sentry)
    nonisolated static let preferenceKey = "diagnostics.isEnabled"
    private nonisolated static let replaySampleRate = 0.1

    private let sdk: SDK
    private let defaults: UserDefaults
    /// Drawn once per launch. The SDK draws only after an error, so it would have to record everyone.
    private let recordsReplay: Bool
    private var isRunning = false
    private var userID: String?

    init(
        sdk: SDK,
        defaults: UserDefaults = .standard,
        recordsReplay: Bool = Double.random(in: 0 ..< 1) < replaySampleRate
    ) {
        self.sdk = sdk
        self.defaults = defaults
        self.recordsReplay = recordsReplay
    }

    /// Call at launch and after the preference changed.
    func applyPreference() {
        let isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
        guard isEnabled != isRunning else { return }
        isRunning = isEnabled
        if isEnabled {
            sdk.start(recordsReplay)
            sdk.setUser(userID)
        } else {
            sdk.stop()
        }
    }

    func setUser(id: String?) {
        userID = id
        if isRunning {
            sdk.setUser(id)
        }
    }
}
