import Foundation
import Kingfisher
import SwiftUI
import UIKit

struct ComposeMentionSuggestionsPanel: View {
    let suggestions: [HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle]
    let isLoading: Bool
    let onSelect: (HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isLoading && suggestions.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(
                        NSLocalizedString(
                            "compose.mentions.searching",
                            comment: "Mention search loading status"
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(12)
                .frame(maxHeight: .infinity)
            }

            if !suggestions.isEmpty {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions, id: \.id) { actor in
                            Button {
                                onSelect(actor)
                            } label: {
                                ComposeMentionSuggestionRow(actor: actor)
                            }
                            .buttonStyle(.plain)

                            if actor.id != suggestions.last?.id {
                                Divider()
                                    .padding(.leading, 56)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.16), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
    }
}

private struct ComposeMentionSuggestionRow: View {
    let actor: HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle

    var body: some View {
        HStack(spacing: 10) {
            KFImage(URL(string: actor.avatarUrl))
                .placeholder {
                    Circle()
                        .fill(Color.secondary.opacity(0.15))
                        .overlay {
                            Image(systemName: "person.fill")
                                .foregroundStyle(.secondary)
                        }
                }
                .resizable()
                .scaledToFill()
                .frame(width: 36, height: 36)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                if let name = actor.name, !name.isEmpty {
                    ActorNameText(name: name, rawName: actor.rawName, handle: actor.handle)
                        .font(.subheadline)
                        .lineLimit(1)
                } else {
                    Text(actor.handle)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }

                Text(actor.handle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct ComposeTextEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var selectedRange: NSRange
    @Binding var caretRect: CGRect
    let textInset: EdgeInsets
    let font: UIFont
    let isEditable: Bool
    /// Brings up the keyboard once, as soon as text can be typed.
    let focusesWhenEditable: Bool

    func makeUIView(context: Context) -> ComposeUITextView {
        let textView = ComposeUITextView()
        textView.delegate = context.coordinator
        textView.onLayout = { [weak textView, weak coordinator = context.coordinator] in
            guard let textView else { return }
            coordinator?.updateCaretRect(textView)
        }
        textView.backgroundColor = .clear
        textView.textContainer.lineFragmentPadding = 0
        textView.keyboardDismissMode = .interactive
        textView.alwaysBounceVertical = true
        textView.adjustsFontForContentSizeCategory = false
        textView.accessibilityLabel = NSLocalizedString("compose.placeholder", comment: "Compose text placeholder")
        return textView
    }

    func updateUIView(_ textView: ComposeUITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        // Replacing the text moves the selection to its end. Without this guard that move would
        // overwrite the requested selection before it is applied below.
        coordinator.isApplyingUpdate = true
        defer { coordinator.isApplyingUpdate = false }

        if textView.text != text {
            textView.text = text
        }

        if textView.font != font {
            textView.font = font
        }

        textView.textColor = .label
        textView.textContainerInset = UIEdgeInsets(textInset)
        textView.isEditable = isEditable
        textView.isSelectable = true

        let boundedRange = selectedRange.bounded(to: textView.text.utf16.count)
        if textView.selectedRange != boundedRange {
            textView.selectedRange = boundedRange
        }

        coordinator.updateCaretRect(textView)

        if isEditable, focusesWhenEditable {
            textView.focusOnce()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ComposeTextEditor
        var isApplyingUpdate = false
        private var isMeasuringCaret = false

        init(parent: ComposeTextEditor) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            updateCaretRect(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isApplyingUpdate else { return }
            parent.selectedRange = textView.selectedRange
            updateCaretRect(textView)
        }

        /// Measures on the next turn, when the text view has finished laying out and scrolling. Until
        /// then it answers with estimates for text that was off screen.
        func updateCaretRect(_ textView: UITextView) {
            guard !isMeasuringCaret else { return }
            isMeasuringCaret = true
            Task { [weak self, weak textView] in
                guard let self else { return }
                isMeasuringCaret = false
                guard let textView else { return }
                measureCaret(in: textView)
            }
        }

        private func measureCaret(in textView: UITextView) {
            let textRange = textView.selectedTextRange
                ?? textView.textRange(
                    from: textView.endOfDocument,
                    to: textView.endOfDocument
                )
            guard let textRange else { return }

            let rect = textView.caretRect(for: textRange.start)
                .offsetBy(dx: -textView.contentOffset.x, dy: -textView.contentOffset.y)
            guard rect.isFinite, rect != parent.caretRect else { return }
            parent.caretRect = rect
        }
    }
}

private extension CGRect {
    var isFinite: Bool {
        origin.x.isFinite
            && origin.y.isFinite
            && size.width.isFinite
            && size.height.isFinite
    }
}

private extension UIEdgeInsets {
    init(_ edgeInsets: EdgeInsets) {
        self.init(
            top: edgeInsets.top,
            left: edgeInsets.leading,
            bottom: edgeInsets.bottom,
            right: edgeInsets.trailing
        )
    }
}

private extension NSRange {
    func bounded(to upperBound: Int) -> NSRange {
        let location = max(0, min(location, upperBound))
        let length = max(0, min(length, upperBound - location))
        return NSRange(location: location, length: length)
    }
}
