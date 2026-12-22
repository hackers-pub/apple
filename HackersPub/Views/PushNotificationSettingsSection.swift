@preconcurrency import Apollo
import SwiftUI
import UserNotifications

struct PushPreviewPolicySnapshot: Equatable {
    let accountID: String
    let policy: HackersPub.PushNotificationPreviewPolicy
}

enum PushPreviewPolicyDisplayState: Equatable {
    case loading
    case unavailable
    case loaded(HackersPub.PushNotificationPreviewPolicy)
}

enum PushPreviewPolicyError: LocalizedError, Equatable {
    case graphQLError(String)
    case missingViewer
    case unknownPolicy

    var errorDescription: String? {
        NSLocalizedString("settings.push.preview.loadFailed", comment: "Preview policy load failure")
    }
}

typealias PushPreviewPolicyLoader = @MainActor () async throws -> PushPreviewPolicySnapshot
typealias PushPreviewPolicySaver = @MainActor (
    _ accountID: String,
    _ policy: HackersPub.PushNotificationPreviewPolicy
) async throws -> HackersPub.PushNotificationPreviewPolicy

/// Loads and saves the account's push preview policy. A failed save restores the previous value.
@Observable
@MainActor
final class PushPreviewPolicySettingsModel {
    private(set) var policy: HackersPub.PushNotificationPreviewPolicy?
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    private var accountID: String?
    private var generation: UInt64 = 0

    @ObservationIgnored private let load: PushPreviewPolicyLoader
    @ObservationIgnored private let save: PushPreviewPolicySaver

    init(load: @escaping PushPreviewPolicyLoader, save: @escaping PushPreviewPolicySaver) {
        self.load = load
        self.save = save
    }

    var displayState: PushPreviewPolicyDisplayState {
        if let policy {
            return .loaded(policy)
        }
        return errorMessage == nil ? .loading : .unavailable
    }

    func reload() async {
        guard !isSaving else { return }
        generation &+= 1
        let requestGeneration = generation
        isLoading = true
        errorMessage = nil
        do {
            let snapshot = try await load()
            guard generation == requestGeneration, !isSaving else { return }
            accountID = snapshot.accountID
            policy = snapshot.policy
        } catch {
            guard generation == requestGeneration, !isSaving else { return }
            if !(error is CancellationError) {
                errorMessage = NSLocalizedString(
                    "settings.push.preview.loadFailed",
                    comment: "Preview policy load failure"
                )
            }
        }
        isLoading = false
    }

    func select(_ newPolicy: HackersPub.PushNotificationPreviewPolicy) async {
        guard !isLoading, !isSaving, let accountID, let previous = policy, previous != newPolicy else {
            return
        }
        generation &+= 1
        let requestGeneration = generation
        policy = newPolicy
        isSaving = true
        errorMessage = nil
        do {
            let confirmed = try await save(accountID, newPolicy)
            guard generation == requestGeneration else { return }
            policy = confirmed
        } catch {
            guard generation == requestGeneration else { return }
            policy = previous
            errorMessage = NSLocalizedString(
                "settings.push.preview.saveFailed",
                comment: "Preview policy save failure"
            )
        }
        isSaving = false
    }
}

extension PushPreviewPolicySettingsModel {
    /// Live model whose requests are bound to the session that is signed in when it is created.
    static func live(sessionToken: String?) -> PushPreviewPolicySettingsModel {
        let binding = PushNotificationCoordinator.credentialBinding(sessionToken: sessionToken ?? "")
        return PushPreviewPolicySettingsModel(
            load: {
                try await AuthRequestCredentialBinding.$current.withValue(binding) {
                    try await fetchPushPreviewPolicy()
                }
            },
            save: { accountID, policy in
                try await AuthRequestCredentialBinding.$current.withValue(binding) {
                    try await savePushPreviewPolicy(accountID: accountID, policy: policy)
                }
            }
        )
    }

    private static func fetchPushPreviewPolicy() async throws -> PushPreviewPolicySnapshot {
        let response = try await apolloClient.fetch(
            query: HackersPub.PushNotificationPreviewPolicyQuery(),
            cachePolicy: .networkOnly
        )
        if let error = response.errors?.first {
            throw PushPreviewPolicyError.graphQLError(error.message ?? "")
        }
        guard let viewer = response.data?.viewer else {
            throw PushPreviewPolicyError.missingViewer
        }
        guard let policy = viewer.pushNotificationPreviewPolicy.value else {
            throw PushPreviewPolicyError.unknownPolicy
        }
        return PushPreviewPolicySnapshot(accountID: viewer.id, policy: policy)
    }

    private static func savePushPreviewPolicy(
        accountID: String,
        policy: HackersPub.PushNotificationPreviewPolicy
    ) async throws -> HackersPub.PushNotificationPreviewPolicy {
        let response = try await apolloClient.perform(
            mutation: HackersPub.UpdatePushNotificationPreviewPolicyMutation(
                id: accountID,
                policy: .case(policy)
            )
        )
        if let error = response.errors?.first {
            throw PushPreviewPolicyError.graphQLError(error.message ?? "")
        }
        guard let account = response.data?.updateAccount.account else {
            throw PushPreviewPolicyError.missingViewer
        }
        guard let confirmed = account.pushNotificationPreviewPolicy.value else {
            throw PushPreviewPolicyError.unknownPolicy
        }
        return confirmed
    }
}

/// Push notification permission and preview settings for the signed-in account.
struct PushNotificationSettingsSection: View {
    @State private var pushCoordinator = PushNotificationCoordinator.shared
    @State private var model: PushPreviewPolicySettingsModel
    @State private var isRequesting = false
    @Environment(\.openURL) private var openURL

    init(sessionToken: String?) {
        _model = State(initialValue: PushPreviewPolicySettingsModel.live(sessionToken: sessionToken))
    }

    var body: some View {
        Section {
            LabeledContent(
                NSLocalizedString("settings.push.status", comment: "Push permission status label"),
                value: statusText
            )

            switch pushCoordinator.authorizationStatus {
            case .notDetermined:
                Button(NSLocalizedString("settings.push.turnOn", comment: "Request push permission")) {
                    requestAuthorization()
                }
                .disabled(isRequesting || !pushCoordinator.hasLoadedAuthorizationStatus)
            case .denied:
                Button(NSLocalizedString("settings.push.openSettings", comment: "Open system notification settings")) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        openURL(url)
                    }
                }
            default:
                EmptyView()
            }

            previewPicker

            if let errorMessage = model.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                    if model.policy == nil {
                        Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                            Task { await model.reload() }
                        }
                        .font(.caption)
                    }
                }
            }
        } header: {
            Text(NSLocalizedString("settings.push", comment: "Push notifications settings header"))
        } footer: {
            Text(footerText)
        }
        .task {
            await pushCoordinator.refreshAuthorization()
            await model.reload()
        }
    }

    @ViewBuilder
    private var previewPicker: some View {
        switch model.displayState {
        case let .loaded(policy):
            Picker(
                NSLocalizedString("settings.push.preview", comment: "Push preview policy picker"),
                selection: Binding(
                    get: { model.policy ?? policy },
                    set: { newValue in
                        Task { await model.select(newValue) }
                    }
                )
            ) {
                ForEach(Self.policyOptions, id: \.self) { option in
                    Text(Self.title(for: option)).tag(option)
                }
            }
            .disabled(model.isLoading || model.isSaving)
        case .loading:
            LabeledContent(
                NSLocalizedString("settings.push.preview", comment: "Push preview policy picker")
            ) {
                ProgressView()
            }
        case .unavailable:
            LabeledContent(
                NSLocalizedString("settings.push.preview", comment: "Push preview policy picker"),
                value: NSLocalizedString("settings.push.preview.unavailable", comment: "Preview policy unavailable")
            )
        }
    }

    private static let policyOptions: [HackersPub.PushNotificationPreviewPolicy] = [.all, .publicOnly, .none]

    private static func title(for policy: HackersPub.PushNotificationPreviewPolicy) -> String {
        switch policy {
        case .all:
            return NSLocalizedString("settings.push.preview.all", comment: "Always show previews")
        case .publicOnly:
            return NSLocalizedString("settings.push.preview.publicOnly", comment: "Previews for public posts only")
        case .none:
            return NSLocalizedString("settings.push.preview.none", comment: "Never show previews")
        }
    }

    private var statusText: String {
        switch pushCoordinator.authorizationStatus {
        case .authorized, .ephemeral:
            return NSLocalizedString("settings.push.status.on", comment: "Push permission granted")
        case .provisional:
            return NSLocalizedString("settings.push.status.provisional", comment: "Push delivered quietly")
        case .denied:
            return NSLocalizedString("settings.push.status.off", comment: "Push permission denied")
        case .notDetermined:
            return NSLocalizedString("settings.push.status.notDetermined", comment: "Push permission not asked")
        @unknown default:
            return NSLocalizedString("settings.push.status.off", comment: "Push permission denied")
        }
    }

    private var footerText: String {
        let preview = NSLocalizedString("settings.push.preview.footer", comment: "Push preview policy explanation")
        guard pushCoordinator.authorizationStatus == .denied else { return preview }
        let denied = NSLocalizedString("settings.push.deniedHint", comment: "Push permission denied hint")
        return denied + "\n\n" + preview
    }

    private func requestAuthorization() {
        guard !isRequesting else { return }
        isRequesting = true
        Task {
            _ = await pushCoordinator.requestAuthorization()
            UserDefaults.standard.set(true, forKey: PushNotificationExplanationPolicy.dismissedKey)
            isRequesting = false
        }
    }
}
