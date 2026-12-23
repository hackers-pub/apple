import SwiftUI

/// Translates an article and switches back to the original. Needs
/// `ArticleTranslationSupport` around it.
struct ArticleTranslationControl: View {
    let model: ArticleTranslationModel
    let articleID: String
    /// Left out of the menu.
    let originalLanguage: String?

    var body: some View {
        let languages = ArticleTranslationLanguages.suggested(excluding: originalLanguage)

        Group {
            if let activity = model.activity {
                HStack(spacing: 8) {
                    ProgressView()
                    if activity == .translating {
                        Text(NSLocalizedString("article.translation.inProgress", comment: "Translation is under way"))
                    }
                    Button(action: model.cancel) {
                        Text(NSLocalizedString("common.cancel", comment: "Cancel"))
                            .minimumHitTarget()
                    }
                }
            } else if model.isShowingTranslation {
                Button(action: model.showOriginal) {
                    Label(
                        NSLocalizedString("article.showOriginal", comment: "Show original article"),
                        systemImage: "doc.text"
                    )
                    .minimumHitTarget()
                }
            } else if !languages.isEmpty {
                // Whoever reads only the language of the article has nothing to choose, and an empty
                // menu would not open.
                Menu {
                    ForEach(languages, id: \.self) { language in
                        Button(Locale.current.localizedString(forIdentifier: language) ?? language) {
                            model.startTranslation(of: articleID, to: language)
                        }
                    }
                } label: {
                    Label(NSLocalizedString("article.translate", comment: "Translate article"), systemImage: "translate")
                        .minimumHitTarget()
                }
            }
        }
    }
}

/// Shows translation errors, and stops checking for a requested translation while the article is
/// away. Belongs outside a layout that can swap the control for another copy of it.
struct ArticleTranslationSupport: ViewModifier {
    @Bindable var model: ArticleTranslationModel
    let articleID: String

    func body(content: Content) -> some View {
        content
            .onAppear(perform: model.resume)
            .onDisappear(perform: model.pause)
            .alert(
                NSLocalizedString("post.translation.error.title", comment: "Article translation error title"),
                isPresented: $model.isShowingError,
                presenting: model.error
            ) { error in
                if error.isRetryable, let language = model.requestedLanguage {
                    Button(NSLocalizedString("common.retry", comment: "Retry")) {
                        model.startTranslation(of: articleID, to: language)
                    }
                    Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel) {}
                } else {
                    Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
                }
            } message: { error in
                Text(error.localizedDescription)
            }
    }
}

private extension ArticleTranslationModel {
    func startTranslation(of articleID: String, to language: String) {
        Task {
            await translate(articleID: articleID, to: language)
        }
    }
}
