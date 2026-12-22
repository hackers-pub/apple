import SwiftUI

struct FontPickerView: View {
    @EnvironmentObject private var fontSettings: FontSettingsManager
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var fontCategory: FontCategory = .common
    @State private var catalog: FontCatalog?

    enum FontCategory: String, CaseIterable, Identifiable {
        case common
        case all

        var id: String {
            rawValue
        }

        var displayName: String {
            switch self {
            case .common:
                return NSLocalizedString("fontPicker.category.common", comment: "Common fonts category")
            case .all:
                return NSLocalizedString("fontPicker.category.all", comment: "All fonts category")
            }
        }
    }

    private var filteredFonts: [String] {
        guard let catalog else { return [] }
        let fonts = switch fontCategory {
        case .common: catalog.common
        case .all: catalog.all
        }
        guard !searchText.isEmpty else { return fonts }
        return fonts.filter { FontSettingsManager.displayName(for: $0).localizedStandardContains(searchText) }
    }

    var body: some View {
        List {
            Section {
                Picker(NSLocalizedString("fontPicker.category", comment: "Font category picker label"), selection: $fontCategory) {
                    ForEach(FontCategory.allCases) { category in
                        Text(category.displayName).tag(category)
                    }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(footerText)
                    .font(.caption)
            }

            Section {
                if catalog == nil {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
                ForEach(filteredFonts, id: \.self) { fontName in
                    fontRow(for: fontName)
                }
            } header: {
                if catalog != nil {
                    Text(L10nPlural.string("fontPicker.fontsCount", filteredFonts.count))
                }
            }
        }
        .task {
            guard catalog == nil else { return }
            catalog = await FontCatalog.installed()
        }
        .navigationTitle(NSLocalizedString("fontPicker.title", comment: "Font picker title"))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .searchable(
                text: $searchText,
                prompt: NSLocalizedString("fontPicker.search", comment: "Search fonts placeholder")
            )
    }

    private var footerText: String {
        switch fontCategory {
        case .common:
            return NSLocalizedString("fontPicker.footer.common", comment: "Common fonts footer")
        case .all:
            return String.localizedStringWithFormat(
                NSLocalizedString("fontPicker.footer.all", comment: "All fonts footer"),
                catalog?.all.count ?? 0
            )
        }
    }

    private func fontRow(for fontName: String) -> some View {
        Button {
            fontSettings.selectedFontName = fontName
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(FontSettingsManager.displayName(for: fontName))
                        .foregroundStyle(.primary)
                        .font(previewFont(for: fontName, size: 17))

                    Text(NSLocalizedString("fontPicker.preview", comment: "Font preview text"))
                        .font(previewFont(for: fontName, size: 14))
                        .foregroundStyle(.secondaryText)
                        .lineLimit(1)
                }

                Spacer()

                if fontSettings.selectedFontName == fontName {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.blue)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func previewFont(for fontName: String, size: CGFloat) -> Font {
        fontName == FontSettingsManager.systemFontName ? .system(size: size) : .custom(fontName, size: size)
    }
}

#Preview {
    NavigationStack {
        FontPickerView()
            .environmentObject(FontSettingsManager.shared)
    }
}
