import Foundation

enum PollL10n {
    static let chooseOne = NSLocalizedString("poll.chooseOne", comment: "Above the choices of a poll")
    static let chooseMultiple = NSLocalizedString("poll.chooseMultiple", comment: "Above the choices of a poll")
    static let vote = NSLocalizedString("poll.vote", comment: "Button that sends the vote")
    static let voteIsFinal = NSLocalizedString("poll.voteIsFinal", comment: "Next to the Vote button")
    static let signInToVote = NSLocalizedString("poll.signInToVote", comment: "Shown to guests below an open poll")
    static let yourVote = NSLocalizedString("poll.yourVote", comment: "Marks the choice the viewer voted for")
    static let yourPoll = NSLocalizedString("poll.yourPoll", comment: "Marks a poll that the viewer created")
    static let refresh = NSLocalizedString("poll.refresh", comment: "Button that loads the poll again")
    static let unconfirmed = NSLocalizedString("poll.vote.unconfirmed", comment: "No answer to a vote arrived")
    static let noLongerOpen = NSLocalizedString("poll.vote.closed", comment: "The server refused a vote")

    static func voters(_ count: Int) -> String {
        L10nPlural.string("poll.voters.count", count)
    }

    static func votes(_ count: Int) -> String {
        L10nPlural.string("poll.votes.count", count)
    }

    static func end(_ date: String, isClosed: Bool) -> String {
        let format = isClosed
            ? NSLocalizedString("poll.endedFormat", comment: "When a poll ended")
            : NSLocalizedString("poll.endsFormat", comment: "When a poll will end")
        return String(format: format, DateFormatHelper.fullDateTime(from: date))
    }
}
