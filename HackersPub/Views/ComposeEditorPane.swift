import SwiftUI

struct ComposeEditorPane: View {
    @Bindable var model: ComposeModel
    @ObservedObject private var fontSettings = FontSettingsManager.shared
    @State private var caretRect: CGRect = .zero

    private let textInset = EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4)

    init(model: ComposeModel) {
        self.model = model
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                if model.content.isEmpty {
                    Text(NSLocalizedString("compose.placeholder", comment: "Compose text placeholder"))
                        .font(fontSettings.font(for: .body))
                        .foregroundStyle(.secondary)
                        .padding(textInset)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true) // The text view has it as its label.
                }
                ComposeTextEditor(
                    text: $model.content,
                    selectedRange: $model.selectedTextRange,
                    caretRect: $caretRect,
                    textInset: textInset,
                    font: fontSettings.uiFont(for: .body),
                    isEditable: model.isEditable
                )

                if model.mentionSearch.isShowingSuggestions {
                    ComposeMentionSuggestionsPanel(
                        suggestions: model.mentionSearch.suggestions,
                        isLoading: model.mentionSearch.isLoading,
                        onSelect: model.insertMention
                    )
                    .frame(
                        width: ComposeMentionPanelPlacement.width(in: proxy.size.width),
                        alignment: .leading
                    )
                    .offset(
                        x: ComposeMentionPanelPlacement.x(
                            caretRect: caretRect,
                            editorWidth: proxy.size.width
                        ),
                        y: ComposeMentionPanelPlacement.y(
                            caretRect: caretRect,
                            editorHeight: proxy.size.height,
                            suggestionCount: model.mentionSearch.suggestions.count
                        )
                    )
                    .zIndex(1)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
