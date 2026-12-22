import SwiftUI

/// The follower counts as they stand after what the viewer did on this device.
///
/// The counts came with the profile. A follow or block since then changes them by
/// one, which would otherwise show only after a refresh.
struct ActorFollowCounts: Equatable {
    let followers: Int
    let following: Int

    init(
        followers: Int,
        following: Int,
        loaded: ActorRelationshipSnapshot,
        current: ActorRelationshipSnapshot
    ) {
        func change(_ isTrue: (ActorRelationshipSnapshot) -> Bool) -> Int {
            (isTrue(current) ? 1 : 0) - (isTrue(loaded) ? 1 : 0)
        }
        self.followers = max(0, followers + change { $0.followState == .accepted })
        self.following = max(0, following + change(\.followsViewer))
    }
}

struct ActorProfileCounts: View {
    let counts: ActorFollowCounts
    let show: (ActorFollowListKind) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { buttons }
            VStack(spacing: 0) { buttons }
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var buttons: some View {
        button(.followers, count: counts.followers)
        button(.following, count: counts.following)
    }

    private func button(_ kind: ActorFollowListKind, count: Int) -> some View {
        Button {
            show(kind)
        } label: {
            Text(kind.countLabel(count))
                .minimumHitTarget()
        }
        .accessibilityIdentifier("profile.\(kind.rawValue)")
    }
}
