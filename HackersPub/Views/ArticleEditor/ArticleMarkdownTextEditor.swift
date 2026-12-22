import SwiftUI
import UIKit

struct ArticleMarkdownTextEditor: View {
    @Binding var text: String
    let placeholder: String
    @State private var measuredHeight: CGFloat = 380

    var body: some View {
        AutoSizingMarkdownTextView(
            text: $text,
            measuredHeight: $measuredHeight,
            placeholder: placeholder
        )
        .frame(minHeight: max(380, measuredHeight))
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

private struct AutoSizingMarkdownTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var measuredHeight: CGFloat
    let placeholder: String

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.keyboardDismissMode = .interactive
        textView.accessibilityLabel = NSLocalizedString("article.content", comment: "Article content")
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.installPlaceholder(in: textView)
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
        context.coordinator.updatePlaceholder(
            placeholder,
            font: uiView.font,
            isHidden: !text.isEmpty
        )
        updateHeight(uiView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, measuredHeight: $measuredHeight)
    }

    private func updateHeight(_ textView: UITextView) {
        let width = textView.bounds.width > 0 ? textView.bounds.width : 320
        let size = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let height = max(380, ceil(size.height))
        guard abs(measuredHeight - height) > 1 else { return }
        DispatchQueue.main.async {
            measuredHeight = height
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        @Binding var text: String
        @Binding var measuredHeight: CGFloat
        private let placeholderLabel = UILabel()

        init(text: Binding<String>, measuredHeight: Binding<CGFloat>) {
            _text = text
            _measuredHeight = measuredHeight
        }

        func installPlaceholder(in textView: UITextView) {
            placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
            placeholderLabel.textColor = .placeholderText
            placeholderLabel.numberOfLines = 0
            placeholderLabel.isUserInteractionEnabled = false
            textView.addSubview(placeholderLabel)
            NSLayoutConstraint.activate([
                placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                placeholderLabel.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor)
            ])
        }

        func updatePlaceholder(_ text: String, font: UIFont?, isHidden: Bool) {
            placeholderLabel.text = text
            placeholderLabel.font = font
            placeholderLabel.isHidden = isHidden
        }

        func textViewDidChange(_ textView: UITextView) {
            text = textView.text
            placeholderLabel.isHidden = !textView.text.isEmpty
            let size = textView.sizeThatFits(CGSize(width: textView.bounds.width, height: .greatestFiniteMagnitude))
            let height = max(380, ceil(size.height))
            if abs(measuredHeight - height) > 1 {
                measuredHeight = height
            }
        }
    }
}
