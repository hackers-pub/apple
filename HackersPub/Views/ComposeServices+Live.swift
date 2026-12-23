import Apollo
import ApolloAPI
import Foundation

extension ComposeServices {
    /// Replaces `lastSelectedLocale`, which also held automatic guesses. A wrong guess stored there
    /// would now stay forever, and nothing tells it apart from a real choice.
    static let rememberedLanguageKey = "compose.manuallySelectedLanguage"

    private static let replyMentionPageSize: Int32 = 50

    /// The server accepts this many characters of context, counted as JavaScript does.
    private static let maximumAltTextContextLength = 1000

    static let live = ComposeServices(
        currentAccount: {
            // Nobody counts as signed in while the session is ending or being replaced.
            AuthManager.shared.accountIdentity == nil
                ? nil
                : AuthManager.shared.currentAccount.map(ComposeAccount.init)
        },
        recoveryAccountID: { RecoveryAccount.currentID },
        loadAccount: {
            await AuthManager.shared.fetchViewer()
            return AuthManager.shared.currentAccount.map(ComposeAccount.init)
        },
        sessionBinding: {
            .currentSession()
        },
        recoveryDrafts: .shared,
        fetchReplyContextPage: fetchLiveReplyContextPage,
        fetchQuotedPost: { id in
            let response = try await apolloClient.fetch(
                query: HackersPub.PostDetailQuery(id: id, repliesAfter: nil),
                cachePolicy: .networkOnly
            )
            return response.data?.node?.asPost
        },
        searchActors: { prefix in
            let response = try await apolloClient.fetch(
                query: HackersPub.SearchActorsByHandleQuery(prefix: prefix, limit: .some(10)),
                cachePolicy: .networkOnly
            )
            return response.data?.searchActorsByHandle ?? []
        },
        uploadImage: { data in
            try await MediumUploadService.shared.uploadImageData(data)
        },
        generateAltText: { mediumNodeID, language, context in
            try await MediumUploadService.shared.generateAltText(
                mediumNodeID: mediumNodeID,
                language: language,
                context: String(decoding: context.utf16.prefix(maximumAltTextContextLength), as: UTF16.self)
            )
        },
        noteDispatcher: .live,
        rememberedLanguage: {
            UserDefaults.standard.string(forKey: rememberedLanguageKey)
        },
        rememberLanguage: { language in
            UserDefaults.standard.set(language, forKey: rememberedLanguageKey)
        },
        publishEvent: { event in
            PostContentEventCenter.publish(event)
        },
        refreshTimelines: {
            NotificationCenter.default.post(name: Notification.Name("RefreshTimeline"), object: nil)
        }
    )

    private static func fetchLiveReplyContextPage(
        postID: String,
        after cursor: String?
    ) async throws -> ReplyContextPage {
        let response = try await apolloClient.fetch(
            query: HackersPub.ReplyContextQuery(
                id: postID,
                after: cursor.map { .some($0) } ?? .none,
                first: replyMentionPageSize
            ),
            cachePolicy: .networkOnly
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let post = response.data?.node?.asPost else {
            throw ReplyContextLoadError.missingPost
        }

        return ReplyContextPage(
            postID: post.id,
            visibility: post.visibility,
            authorHandle: post.actor.handle,
            mentionHandles: post.mentions.edges.map { $0.node.handle },
            hasNextPage: post.mentions.pageInfo.hasNextPage,
            endCursor: post.mentions.pageInfo.endCursor
        )
    }
}
