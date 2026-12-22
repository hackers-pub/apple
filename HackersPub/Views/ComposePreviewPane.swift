import struct Markdown.Document
import struct Markdown.HTMLFormatter
import SwiftUI

struct ComposePreviewPane: View {
    let content: String
    @State private var isLoading = false

    private var html: String {
        HTMLStyles.wrapHTML(
            HTMLFormatter.format(Document(parsing: content)),
            css: HTMLStyles.composePreviewCSS
        )
    }

    var body: some View {
        ZStack {
            if content.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 48))
                        .foregroundStyle(.tertiary)
                    Text(NSLocalizedString("compose.preview.empty", comment: "Empty preview message"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                MarkdownPreviewView(html: html, isLoading: $isLoading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(isLoading ? 0 : 1)

                if isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(NSLocalizedString("compose.preview.rendering", comment: "Rendering preview message"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isLoading)
    }
}
