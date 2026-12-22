import SwiftUI

/// One option of a poll with its result so far.
struct PollOptionRow: View {
    let option: PollSnapshot.Option
    /// From 0 to 1.
    let share: Double
    let allowsMultiple: Bool
    /// `nil` when the viewer cannot vote.
    let isSelected: Bool?
    let choose: () -> Void

    var body: some View {
        if let isSelected {
            Button(action: choose) {
                row
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(option.title)
                .accessibilityValue(result)
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(isMarked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
                Text(verbatim: option.title)
                    .fontWeight(isMarked ? .semibold : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(percentage)
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
                    .fixedSize()
            }
            .font(.subheadline)

            ProgressView(value: share)
                .tint(isMarked ? .accentColor : .secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(option.title)
        .accessibilityValue(result)
    }

    private var isMarked: Bool {
        isSelected ?? option.viewerHasVoted
    }

    private var systemImage: String? {
        guard let isSelected else {
            return option.viewerHasVoted ? "checkmark" : nil
        }
        return switch (allowsMultiple, isSelected) {
        case (true, true): "checkmark.square.fill"
        case (true, false): "square"
        case (false, true): "checkmark.circle.fill"
        case (false, false): "circle"
        }
    }

    private var percentage: String {
        share.formatted(.percent.precision(.fractionLength(0)))
    }

    private var result: String {
        [percentage, PollL10n.votes(option.votes), option.viewerHasVoted ? PollL10n.yourVote : nil]
            .compactMap(\.self)
            .formatted(.list(type: .and, width: .narrow))
    }
}
