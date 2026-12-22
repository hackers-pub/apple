import SwiftUI

/// Says why the note cannot be published yet. It stays on screen wherever the settings are.
struct ComposePublishBlockerView: View {
    let blocker: ComposePublishBlocker?

    var body: some View {
        if let message = blocker?.message {
            Label(message, systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondaryText)
                // Every word stays readable, and the text keeps its place next to the keyboard.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 8)
        }
    }
}
