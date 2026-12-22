import Foundation
import Observation

/// Finds the mention being typed and looks up accounts for it after a short pause.
@MainActor
@Observable
final class ComposeMentionSearch {
    typealias Suggestion = ComposeServices.MentionSuggestion

    private(set) var activeMention: ComposeMentionMatch?
    private(set) var suggestions: [Suggestion] = []
    private(set) var isLoading = false

    var isShowingSuggestions: Bool {
        activeMention != nil && (isLoading || !suggestions.isEmpty)
    }

    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private let search: @MainActor (String) async throws -> [Suggestion]
    @ObservationIgnored private let delay: Duration

    init(
        delay: Duration = .milliseconds(300),
        search: @escaping @MainActor (String) async throws -> [Suggestion]
    ) {
        self.delay = delay
        self.search = search
    }

    func update(content: String, selectedRange: NSRange) {
        searchTask?.cancel()

        guard let mention = ComposeMentionSupport.activeMention(in: content, selectedRange: selectedRange) else {
            clear()
            return
        }
        activeMention = mention
        isLoading = true

        searchTask = Task {
            do {
                try await Task.sleep(for: delay)
                let found = try await search(mention.query)
                finish(mention, with: found)
            } catch is CancellationError {
                return
            } catch {
                finish(mention, with: [])
            }
        }
    }

    func clear() {
        searchTask?.cancel()
        activeMention = nil
        suggestions = []
        isLoading = false
    }

    private func finish(_ mention: ComposeMentionMatch, with found: [Suggestion]) {
        guard !Task.isCancelled, activeMention == mention else { return }
        suggestions = found
        isLoading = false
    }
}
