import SwiftUI
import UIKit

struct SafariExtensionGuideView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label(
                        NSLocalizedString(
                            "settings.safariExtension.title",
                            comment: "Safari extension guide heading"
                        ),
                        systemImage: "safari"
                    )
                    .font(.headline)

                    Text(
                        NSLocalizedString(
                            "settings.safariExtension.description",
                            comment: "Safari extension guide overview"
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                stepRow(
                    number: 1,
                    text: NSLocalizedString(
                        "settings.safariExtension.step1",
                        comment: "Safari extension enable step 1"
                    )
                )
                stepRow(
                    number: 2,
                    text: NSLocalizedString(
                        "settings.safariExtension.step2",
                        comment: "Safari extension enable step 2"
                    )
                )
                stepRow(
                    number: 3,
                    text: NSLocalizedString(
                        "settings.safariExtension.step3",
                        comment: "Safari extension enable step 3"
                    )
                )
            } header: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.stepsHeader",
                        comment: "Safari extension setup steps header"
                    )
                )
            }

            Section {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.behaviorDescription",
                        comment: "Safari extension banner and auto-open behavior description"
                    )
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 2)
            } header: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.behaviorHeader",
                        comment: "Safari extension behavior section header"
                    )
                )
            }

            Section {
                Button {
                    openSystemSettings()
                } label: {
                    Label(
                        NSLocalizedString(
                            "settings.safariExtension.openSettings",
                            comment: "Open system settings button"
                        ),
                        systemImage: "gear"
                    )
                }
            }
        }
        .navigationTitle(
            NSLocalizedString(
                "settings.safariExtension.title",
                comment: "Safari extension navigation title"
            )
        )
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepRow(number: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())
                .accessibilityHidden(true)

            Text(text)
                .font(.subheadline)
        }
        .padding(.vertical, 2)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
