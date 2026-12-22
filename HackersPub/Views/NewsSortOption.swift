import ApolloAPI
import Foundation

enum NewsSortOption: String, CaseIterable, Identifiable {
    case popular
    case newest
    case allTime

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .popular:
            return NSLocalizedString("news.sort.popular", comment: "Popular news sort")
        case .newest:
            return NSLocalizedString("news.sort.newest", comment: "Newest news sort")
        case .allTime:
            return NSLocalizedString("news.sort.allTime", comment: "All-time news sort")
        }
    }

    var order: GraphQLEnum<HackersPub.NewsOrder> {
        switch self {
        case .popular:
            return .case(.popular)
        case .newest:
            return .case(.newest)
        case .allTime:
            return .case(.allTime)
        }
    }
}
