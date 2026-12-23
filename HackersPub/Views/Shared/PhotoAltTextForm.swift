import SwiftUI

/// A photo with the field for its alt text. The photo stays small enough that the field fits above the
/// keyboard, and the end of a long text stays in view while it is typed.
struct PhotoAltTextForm<Actions: View>: View {
    let image: UIImage
    @Binding var alt: String
    /// More rows below the field.
    @ViewBuilder let actions: Actions

    private static var fieldID: String { "alt" }
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 12))
                        .frame(maxWidth: .infinity, maxHeight: 200)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                }

                Section {
                    TextField(
                        NSLocalizedString("compose.photos.altPlaceholder", comment: "Photo alt text placeholder"),
                        text: $alt,
                        axis: .vertical
                    )
                    .lineLimit(3 ... 6)
                    .focused($isFocused)
                    .id(Self.fieldID)

                    actions
                } footer: {
                    Text(NSLocalizedString("compose.photos.alt.footer", comment: "Alt text guidance"))
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: alt) {
                if isFocused {
                    proxy.scrollTo(Self.fieldID)
                }
            }
        }
        .navigationTitle(NSLocalizedString("compose.photos.details", comment: "Photo details title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
