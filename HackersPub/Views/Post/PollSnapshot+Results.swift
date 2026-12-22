import Foundation

extension PollSnapshot {
    /// A poll can end after the server reported it as open.
    func isClosed(at date: Date = .now) -> Bool {
        closed || DateFormatHelper.parseISO8601(ends).map { $0 <= date } ?? false
    }

    /// The part of the voters that chose an option, from 0 to 1.
    func share(of option: Option) -> Double {
        let votes = options.reduce(0) { $0 + $1.votes }
        // Some servers report the votes of a poll but not its voters.
        let total = multiple && voters > 0 ? voters : votes
        return total > 0 ? min(1, Double(option.votes) / Double(total)) : 0
    }
}
