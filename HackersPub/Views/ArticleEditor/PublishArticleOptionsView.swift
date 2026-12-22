import SwiftUI

struct PublishArticleOptionsView: View {
    @Binding var slug: String
    @Binding var language: String
    @Binding var allowLlmTranslation: Bool
    let availableLocales: [String]
    let showsSlug: Bool
    let actionTitle: String
    let isPublishing: Bool
    let isDisabled: Bool
    let onCancel: () -> Void
    let onPublish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(NSLocalizedString("article.publishOptions.title", comment: "Publish options title"))
                            .font(.title2.bold())
                        Text(NSLocalizedString("article.publishOptions.message", comment: "Publish options message"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 0) {
                        if showsSlug {
                            ArticlePublishField(
                                title: NSLocalizedString("article.slug", comment: "Article slug"),
                                subtitle: NSLocalizedString("article.slugHelp", comment: "Article slug help")
                            ) {
                                TextField(NSLocalizedString("article.slug", comment: "Article slug"), text: $slug)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .textFieldStyle(.plain)
                                    .font(.body)
                            }

                            Divider().padding(.leading, 16)
                        }

                        ArticlePublishField(
                            title: NSLocalizedString("article.language", comment: "Article language"),
                            subtitle: NSLocalizedString("article.languageHelp", comment: "Article language help")
                        ) {
                            Picker(NSLocalizedString("article.language", comment: "Article language"), selection: $language) {
                                ForEach(availableLocales, id: \.self) { locale in
                                    Text(ArticleLocale.displayName(for: locale)).tag(locale)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        Divider().padding(.leading, 16)

                        Toggle(isOn: $allowLlmTranslation) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(NSLocalizedString("article.allowLlmTranslation", comment: "Allow LLM translation"))
                                    .font(.body)
                                Text(NSLocalizedString("article.allowLlmTranslationHelp", comment: "Allow LLM translation help"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                    }
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .padding()
            }

            Divider()
            HStack(spacing: 12) {
                Button(NSLocalizedString("common.cancel", comment: "Cancel"), action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                Button(action: onPublish) {
                    if isPublishing {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Text(actionTitle)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled((showsSlug && slug.nilIfBlank == nil) || isPublishing)
            }
            .padding()
            .background(.regularMaterial)
        }
        .disabled(isDisabled)
    }
}

private struct ArticlePublishField<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 16)
                content
            }
        }
        .padding(16)
    }
}

private enum ArticleLocale {
    static func displayName(for localeCode: String) -> String {
        let locale = Locale(identifier: localeCode)
        if let displayName = locale.localizedString(forIdentifier: localeCode) {
            return "\(displayName) (\(localeCode))"
        }
        return localeCode
    }
}
