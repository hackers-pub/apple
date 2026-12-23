struct ComposeDirtyState: Equatable {
    private(set) var baselineContent: String
    private var hasAppliedReplyMentionSeed = false

    init(initialContent: String) {
        baselineContent = initialContent
    }

    func isContentDirty(currentContent: String) -> Bool {
        currentContent != baselineContent
    }

    /// Restored text already carries its mentions.
    mutating func skipReplyMentionSeed() {
        hasAppliedReplyMentionSeed = true
    }

    mutating func applyReplyMentionSeed(
        handles: [String],
        currentContent: String,
        isCurrent: Bool
    ) -> String {
        guard isCurrent, !hasAppliedReplyMentionSeed else { return currentContent }
        hasAppliedReplyMentionSeed = true

        let mentions = handles.joined(separator: " ")
        guard !mentions.isEmpty else { return currentContent }

        baselineContent = prepending(mentions, to: baselineContent)
        return prepending(mentions, to: currentContent)
    }

    private func prepending(_ mentions: String, to content: String) -> String {
        // The space stays even before empty text: without it, the next word joins the last handle.
        "\(mentions) \(content)"
    }
}
