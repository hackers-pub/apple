import SwiftUI

struct AppIconSettingsSection: View {
    @State private var model = AppIconModel()

    var body: some View {
        Section {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(AppIcon.allCases) { icon in
                        button(for: icon)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
        } header: {
            Text(NSLocalizedString("settings.appIcon", comment: "App icon section header"))
        }
        .alert(
            NSLocalizedString("settings.appIcon.failed.title", comment: "Alert title: the app icon did not change"),
            isPresented: $model.hasFailed
        ) {
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
        } message: {
            Text(NSLocalizedString("settings.appIcon.failed.message", comment: "The app icon did not change"))
        }
    }

    private func button(for icon: AppIcon) -> some View {
        Button {
            Task { await model.select(icon) }
        } label: {
            VStack(spacing: 8) {
                Image(icon.image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay {
                        if model.selected == icon {
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(.blue, lineWidth: 3)
                        }
                    }

                Text(icon.title)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.selected == icon ? .isSelected : [])
    }
}
