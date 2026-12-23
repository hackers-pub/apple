import SwiftUI

struct SearchRecentList: View {
    let store: SearchRecentStore
    let select: (_ query: String) -> Void

    var body: some View {
        List {
            Section {
                ForEach(store.searches, id: \.self) { query in
                    Button {
                        select(query)
                    } label: {
                        Label {
                            Text(query)
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "clock")
                                .foregroundStyle(.secondaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .accessibilityIdentifier("search.recent.\(query)")
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(
                            NSLocalizedString("search.recent.delete", comment: "Delete recent search"),
                            systemImage: "trash",
                            role: .destructive
                        ) {
                            store.delete(query)
                        }
                        .accessibilityIdentifier("search.recent.delete.\(query)")
                    }
                }
            } header: {
                HStack {
                    Text(NSLocalizedString("search.recentSearches", comment: "Recent searches section"))
                    Spacer()
                    Button(action: store.clear) {
                        Text(NSLocalizedString("search.recent.clear", comment: "Clear recent searches"))
                            .minimumHitTarget()
                    }
                    .accessibilityIdentifier("search.recent.clear")
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .readableFeedWidth()
    }
}
