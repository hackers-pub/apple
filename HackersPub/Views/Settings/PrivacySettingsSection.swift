import SwiftUI

struct PrivacySettingsSection: View {
    @AppStorage(DiagnosticsReporter.preferenceKey) private var sendsDiagnostics = true

    var body: some View {
        Section {
            Toggle(
                NSLocalizedString("settings.privacy.diagnostics", comment: "Toggle for crash and performance reports"),
                isOn: $sendsDiagnostics
            )
            .onChange(of: sendsDiagnostics) {
                DiagnosticsReporter.shared.applyPreference()
            }

            Link(
                NSLocalizedString("settings.privacy.policy", comment: "Opens the privacy policy on the web"),
                destination: AppOrigin.current.webURL(path: "/privacy")
            )
        } header: {
            Text(NSLocalizedString("settings.privacy", comment: "Privacy section header"))
        } footer: {
            Text(NSLocalizedString("settings.privacy.footer", comment: "What crash and performance reports contain"))
                .foregroundStyle(.secondaryText)
        }
    }
}
