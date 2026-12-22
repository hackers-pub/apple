import SwiftUI

/// Title, text and actions of an article on a detail screen.
struct PostDetailArticle: View {
    let post: HackersPub.PostFields
    let article: PostDetailPage.Article?
    let scrollProxy: ScrollViewProxy
    let onEdited: () -> Void

    @Environment(AuthManager.self) private var authManager
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @State private var translation = ArticleTranslationModel()
    @State private var isEditing = false

    var body: some View {
        let translated = translation.visibleTranslation

        VStack(alignment: .leading, spacing: 16) {
            if let title = translated?.title ?? post.name {
                Text(title)
                    .font(.largeTitle)
                    .bold()
            }

            SensitiveContentGate(
                isSensitive: post.sensitive,
                summary: post.summary,
                kind: .post,
                contentID: post.id
            ) {
                ArticleContentPane(
                    html: translated?.content ?? post.content,
                    toc: translated == nil ? originalTOC : [],
                    media: MediaItem.items(from: post.media),
                    onAnchorSelected: scrollToSection
                )
            }

            HStack(spacing: 12) {
                if translation.isLoading {
                    ProgressView()
                } else if translated != nil {
                    Button(
                        NSLocalizedString("article.showOriginal", comment: "Show original article"),
                        systemImage: "doc.text",
                        action: translation.showOriginal
                    )
                } else {
                    Menu(
                        NSLocalizedString("article.translate", comment: "Translate article"),
                        systemImage: "translate"
                    ) {
                        ForEach(ArticleTranslationLanguages.suggested(), id: \.self) { language in
                            Button(Locale.current.localizedString(forIdentifier: language) ?? language) {
                                translate(to: language)
                            }
                        }
                    }
                }

                if let url = post.resolvedShareURL {
                    Button(NSLocalizedString("article.readOnWeb", comment: "Read on web"), systemImage: "safari") {
                        externalURLRouter.open(url)
                    }
                }

                if editSeed != nil {
                    Button(NSLocalizedString("article.edit", comment: "Edit article"), systemImage: "pencil") {
                        isEditing = true
                    }
                }
            }
            .font(.caption)
        }
        .onChange(of: article) {
            translation.reset()
        }
        .sheet(isPresented: $isEditing) {
            if let editSeed {
                ArticleEditorView(seed: editSeed, onComplete: finishEditing)
            }
        }
        .alert(
            NSLocalizedString("post.translation.error.title", comment: "Article translation error title"),
            isPresented: $translation.isShowingError,
            presenting: translation.error
        ) { _ in
            Button(PostL10n.retry, action: retryTranslation)
            Button(PostL10n.cancel, role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
    }

    private var originalContent: PostDetailPage.Article.Content? {
        article?.original(of: post)
    }

    private var originalTOC: [ArticleTOCItem] {
        originalContent.map { ArticleTOCParser.parse($0.toc) } ?? []
    }

    /// `nil` unless the viewer wrote the article here.
    private var editSeed: ArticleEditSeed? {
        let targets = PostActionTargets(
            post: post,
            isAuthenticated: authManager.isAuthenticated,
            viewerHandle: authManager.accountIdentity?.handle
        )
        guard let article, let sourceID = article.sourceId, targets.deletablePostID != nil else { return nil }
        return ArticleEditSeed(
            title: originalContent?.title ?? post.name ?? "",
            content: originalContent?.rawContent ?? "",
            tags: article.tags ?? [],
            articleId: post.id,
            articleSourceId: sourceID,
            language: originalContent?.language ?? article.language,
            allowLlmTranslation: article.allowLlmTranslation ?? true
        )
    }

    private func scrollToSection(_ anchorID: String) {
        withAnimation(.easeInOut) {
            scrollProxy.scrollTo(anchorID, anchor: .top)
        }
    }

    private func translate(to language: String) {
        Task {
            await translation.translate(articleID: post.id, to: language)
        }
    }

    private func retryTranslation() {
        if let language = translation.requestedLanguage {
            translate(to: language)
        }
    }

    private func finishEditing() {
        isEditing = false
        onEdited()
    }
}

private extension PostDetailPage.Article {
    /// The language version that the post's own content came from.
    func original(of post: HackersPub.PostFields) -> Content? {
        contents.first { $0.content == post.content }
            ?? contents.first { $0.title == post.name }
            ?? contents.first
    }
}
