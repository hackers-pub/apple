import SwiftUI

/// Switches an editor between writing and preview.
struct ComposeModePicker: View {
    @Binding var isPreviewing: Bool

    var body: some View {
        Picker(
            NSLocalizedString("compose.mode", comment: "Name of the picker with Edit and Preview"),
            selection: $isPreviewing
        ) {
            Text(NSLocalizedString("compose.mode.edit", comment: "Edit mode")).tag(false)
            Text(NSLocalizedString("compose.mode.preview", comment: "Preview mode")).tag(true)
        }
        .pickerStyle(.segmented)
    }
}
