import Foundation

/// A note about a news link that is about to be written.
struct NewsNoteDraft: Identifiable {
    let id = UUID()
    let content: String

    init(link: String) {
        content = "\(link)\n\n"
    }
}
