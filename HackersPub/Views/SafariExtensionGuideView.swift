import SwiftUI

struct SafariExtensionGuideView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var settings: SafariExtensionSettings = SafariExtensionSettingsStore.shared.load()
    private let store: SafariExtensionSettingsStore

    init(store: SafariExtensionSettingsStore = .shared) {
        self.store = store
        _settings = State(initialValue: store.load())
    }

    var body: some View {
        List {
            Section {
                Picker(
                    NSLocalizedString(
                        "settings.safariExtension.modeLabel",
                        comment: "Safari extension behavior mode label"
                    ),
                    selection: modeBinding
                ) {
                    Text(
                        NSLocalizedString(
                            "settings.safariExtension.mode.banner",
                            comment: "Banner mode"
                        )
                    )
                    .tag(SafariExtensionSettings.Mode.banner)

                    Text(
                        NSLocalizedString(
                            "settings.safariExtension.mode.auto",
                            comment: "Auto-open mode"
                        )
                    )
                    .tag(SafariExtensionSettings.Mode.auto)

                    Text(
                        NSLocalizedString(
                            "settings.safariExtension.mode.manual",
                            comment: "Manual mode"
                        )
                    )
                    .tag(SafariExtensionSettings.Mode.manual)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.safariExtension.modePicker")

                if settings.mode == .auto {
                    Toggle(
                        NSLocalizedString(
                            "settings.safariExtension.excludeHackersPub",
                            comment: "Exclude hackers.pub from auto-open"
                        ),
                        isOn: excludeHackersPubBinding
                    )
                }
            } header: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.behaviorHeader",
                        comment: "Safari extension behavior section header"
                    )
                )
            } footer: {
                Text(modeFooterText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if settings.disabledHosts.isEmpty {
                    Text(
                        NSLocalizedString(
                            "settings.safariExtension.pausedSites.empty",
                            comment: "No paused websites"
                        )
                    )
                    .foregroundStyle(.secondary)
                } else {
                    ForEach(settings.disabledHosts, id: \.self) { host in
                        Text(host)
                    }
                    .onDelete(perform: removePausedHosts)
                }
            } header: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.pausedSites.header",
                        comment: "Paused websites section header"
                    )
                )
            } footer: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.pausedSites.footer",
                        comment: "Paused websites section footer"
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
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
            } footer: {
                Text(
                    NSLocalizedString(
                        "settings.safariExtension.stepsFooter",
                        comment: "Alternative iOS Settings path for Safari extension"
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(
            NSLocalizedString(
                "settings.safariExtension.title",
                comment: "Safari extension navigation title"
            )
        )
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            settings = store.load()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            settings = store.load()
        }
    }

    private var modeBinding: Binding<SafariExtensionSettings.Mode> {
        Binding(
            get: { settings.mode },
            set: { newMode in
                var updated = settings
                updated.mode = newMode
                settings = store.save(updated)
            }
        )
    }

    private var excludeHackersPubBinding: Binding<Bool> {
        Binding(
            get: { settings.excludeHackersPubFromAutoOpen },
            set: { exclude in
                var updated = settings
                updated.excludeHackersPubFromAutoOpen = exclude
                settings = store.save(updated)
            }
        )
    }

    private var modeFooterText: String {
        switch settings.mode {
        case .banner:
            return NSLocalizedString(
                "settings.safariExtension.mode.banner.footer",
                comment: "Banner mode footer"
            )
        case .auto:
            return NSLocalizedString(
                "settings.safariExtension.mode.auto.footer",
                comment: "Auto-open mode footer"
            )
        case .manual:
            return NSLocalizedString(
                "settings.safariExtension.mode.manual.footer",
                comment: "Manual mode footer"
            )
        }
    }

    private func removePausedHosts(at offsets: IndexSet) {
        var updated = settings
        updated.disabledHosts.remove(atOffsets: offsets)
        settings = store.save(updated)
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
}
