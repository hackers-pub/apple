import SwiftUI

struct AccountDeletionSettingsSection: View {
    let model: AccountDeletionModel

    var body: some View {
        Section {
            NavigationLink {
                AccountDeletionView(model: model)
            } label: {
                Text(NSLocalizedString("settings.deleteAccount", comment: "Opens the account deletion screen"))
                    .foregroundStyle(.red)
            }
        }
    }
}

struct AccountDeletionView: View {
    @State private var model: AccountDeletionModel

    init(model: AccountDeletionModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section {
                Text(String(
                    format: NSLocalizedString("settings.deleteAccount.warning", comment: "Asks to delete the account %@"),
                    model.account.handle
                ))
                .font(.headline)
                consequence("settings.deleteAccount.loss.content", systemImage: "text.bubble")
                consequence("settings.deleteAccount.loss.username", systemImage: "at")
                consequence("settings.deleteAccount.loss.device", systemImage: "iphone")
                consequence("settings.deleteAccount.loss.copies", systemImage: "network")
            }

            Section {
                TextField(
                    NSLocalizedString("settings.deleteAccount.username", comment: "Field for typing one's username"),
                    text: $model.typedUsername
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isBusy)
            } header: {
                Text(String(
                    format: NSLocalizedString(
                        "settings.deleteAccount.confirm",
                        comment: "Asks to type the username %@ to confirm"
                    ),
                    model.account.username
                ))
                .textCase(nil)
            }

            if let message {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                    if offersCheck {
                        Button(NSLocalizedString(
                            "settings.deleteAccount.checkAgain",
                            comment: "Asks the server whether the account still exists"
                        )) {
                            Task { await model.checkAgain() }
                        }
                    }
                    if offersWeb {
                        Link(
                            NSLocalizedString("settings.deleteAccount.openWeb", comment: "Opens the web account settings"),
                            destination: AppOrigin.current.webURL(path: "/@\(model.account.username)/settings/account")
                        )
                    }
                }
            }

            Section {
                Button(role: .destructive) {
                    Task { await model.delete() }
                } label: {
                    if model.isBusy {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(progressTitle)
                        }
                    } else {
                        Text(NSLocalizedString("settings.deleteAccount.action", comment: "Deletes the account for good"))
                    }
                }
                .disabled(!model.canDelete)
            }
        }
        .navigationTitle(NSLocalizedString("settings.deleteAccount", comment: "Account deletion screen title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.isBusy)
        .interactiveDismissDisabled(model.isBusy)
        .onChange(of: model.phase) {
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func consequence(_ key: String, systemImage: String) -> some View {
        Label(NSLocalizedString(key, comment: "What deleting the account means"), systemImage: systemImage)
    }

    private var progressTitle: String {
        model.phase == .checking
            ? NSLocalizedString("settings.deleteAccount.checking", comment: "Finding out whether the account still exists")
            : NSLocalizedString("settings.deleteAccount.deleting", comment: "Deleting the account")
    }

    private var message: String? {
        switch model.phase {
        case .editing, .deleting, .checking, .deleted:
            nil
        case .refused(.unavailable):
            NSLocalizedString("settings.deleteAccount.refused.unavailable", comment: "The server refused")
        case .refused(.lastOrganizationAdmin):
            NSLocalizedString("settings.deleteAccount.refused.lastAdmin", comment: "The server refused")
        case .refused(.lastOrganizationMember):
            NSLocalizedString("settings.deleteAccount.refused.lastMember", comment: "The server refused")
        case let .failed(error):
            [
                NSLocalizedString("settings.deleteAccount.failed", comment: "The account was not deleted"),
                error.localizedDescription
            ].joined(separator: " ")
        case .uncertain:
            NSLocalizedString("settings.deleteAccount.uncertain", comment: "No answer; the account may be deleted")
        case .stillExists:
            NSLocalizedString(
                "settings.deleteAccount.stillExists",
                comment: "No answer to the deletion, but the account still exists"
            )
        }
    }

    private var offersCheck: Bool {
        model.phase == .uncertain || model.phase == .stillExists
    }

    private var offersWeb: Bool {
        if case .refused = model.phase { true } else { false }
    }
}
