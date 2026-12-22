import Foundation

enum NotificationMessageKind: CaseIterable, Hashable, Sendable {
    case followed
    case mentioned
    case replied
    case quoted
    case reacted
    case shared
    case pollEnded
    case sharedPostUpdated
    case quotedPostUpdated
    case organizationInvitation
    case organizationConversionRequest

    var localizationComponent: String {
        switch self {
        case .followed:
            "followed"
        case .mentioned:
            "mentioned"
        case .replied:
            "replied"
        case .quoted:
            "quoted"
        case .reacted:
            "reacted"
        case .shared:
            "shared"
        case .pollEnded:
            "pollEnded"
        case .sharedPostUpdated:
            "sharedPostUpdated"
        case .quotedPostUpdated:
            "quotedPostUpdated"
        case .organizationInvitation:
            "organizationInvitation"
        case .organizationConversionRequest:
            "organizationConversionRequest"
        }
    }
}

enum NotificationMessageActorCount: CaseIterable, Sendable {
    case one
    case two
    case many
    case manyPlus

    var localizationComponent: String {
        switch self {
        case .one:
            "one"
        case .two:
            "two"
        case .many:
            "many"
        case .manyPlus:
            "manyPlus"
        }
    }
}

enum NotificationMessageFormatter {
    /// - Parameter actorNames: Display names as plain text, newest actor first.
    static func format(
        actorNames: [String],
        kind: NotificationMessageKind,
        hasMoreActors: Bool = false,
        localized: ((String) -> String)? = nil
    ) -> String {
        let localize = localized ?? { key in
            NSLocalizedString(key, comment: "Notification message format")
        }
        let names = actorNames.filter { !$0.isEmpty }
        let first = names.first ?? localize("notifications.actor.unknown")
        let count = actorCount(for: names.count, hasMoreActors: hasMoreActors)
        let template = localize("notifications.message.\(kind.localizationComponent).\(count.localizationComponent)")
        return switch count {
        case .one: String(format: template, first)
        case .two: String(format: template, first, names[1])
        case .many, .manyPlus: String(format: template, first, names.count - 1)
        }
    }

    private static func actorCount(for count: Int, hasMoreActors: Bool) -> NotificationMessageActorCount {
        switch count {
        case ...1: .one
        case 2: .two
        default: hasMoreActors ? .manyPlus : .many
        }
    }
}
