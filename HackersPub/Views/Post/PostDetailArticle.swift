import SwiftUI

/// Title, text and actions of an article on a detail screen.
struct PostDetailArticle: View {
    let post: HackersPub.PostFields
    let article: PostDetailPage.Article?
    let scrollProxy: ScrollViewProxy
    let onEdited: () -> Void

    @Environment(AuthManager.self) private var authManager
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var translation = ArticleTranslationModel()
    @State private var contents = ArticleContentsList()
    @State private var isEditing = false

    var body: some View {
        let translated = translation.visibleTranslation
        let html = translated?.content ?? post.content

        VStack(alignment: .leading, spacing: 16) {
            if let title = translated?.title ?? post.name {
                Text(title)
                    .font(.largeTitle)
                    .bold()
            }

            // The title stays: it is also what a feed shows of an article.
            SensitiveContentGate(
                isSensitive: post.sensitive,
                summary: post.summary,
                kind: .post,
                contentID: post.id
            ) {
                ArticleContentPane(
                    html: html,
                    toc: isLocal ? contents.items(in: html) : [],
                    media: MediaItem.items(from: post.media),
                    onAnchorSelected: scrollToSection
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { controls }
                VStack(alignment: .leading) { controls }
            }
            .labelStyle(.minimumHitTarget)
            .font(.caption)
            .modifier(ArticleTranslationSupport(model: translation, articleID: post.id))
        }
        .onChange(of: article) {
            translation.reset()
        }
        .sheet(isPresented: $isEditing) {
            if let editSeed {
                ArticleEditorView(seed: editSeed, onComplete: finishEditing)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        // The server translates only articles written here.
        if isLocal {
            ArticleTranslationControl(
                model: translation,
                articleID: post.id,
                originalLanguage: originalContent?.language
            )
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

    private var originalContent: PostDetailPage.Article.Content? {
        article?.original(of: post)
    }

    private var isLocal: Bool {
        article?.sourceId != nil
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
        withAnimation(reduceMotion ? nil : .easeInOut) {
            scrollProxy.scrollTo(anchorID, anchor: .top)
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
