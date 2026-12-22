import SwiftUI

struct ComposeEditorPane: View {
    @Bindable var model: ComposeModel
    @ObservedObject private var fontSettings = FontSettingsManager.shared
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the cursor is on screen, relative to the text view.
    @State private var caretRect: CGRect = .zero
    @ScaledMetric(relativeTo: .subheadline) private var mentionRowHeight = 62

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
                    isEditable: model.isEditable,
                    // The keyboard would come up behind the question.
                    focusesWhenEditable: !model.isRecoveryOffered
                )

                if model.mentionSearch.isShowingSuggestions {
                    let panel = ComposeMentionPanelPlacement.frame(
                        caretRect: caretRect,
                        editorSize: proxy.size,
                        rowCount: model.mentionSearch.suggestions.count,
                        rowHeight: mentionRowHeight
                    )
                    ComposeMentionSuggestionsPanel(
                        suggestions: model.mentionSearch.suggestions,
                        isLoading: model.mentionSearch.isLoading,
                        onSelect: model.insertMention
                    )
                    .frame(width: panel.width, height: panel.height)
                    .offset(x: panel.minX, y: panel.minY)
                    .zIndex(1)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.98, anchor: .topLeading))
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal)
        .padding(.vertical, verticalSizeClass == .compact ? 4 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The list may reach past a very short editor and has to cover what is there.
        .zIndex(1)
    }
}
