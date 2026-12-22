import SwiftUI

/// Gives the button or menu around a small label a tappable area of 44 points.
struct MinimumHitTargetLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
        .minimumHitTarget()
    }
}

extension LabelStyle where Self == MinimumHitTargetLabelStyle {
    static var minimumHitTarget: MinimumHitTargetLabelStyle {
        MinimumHitTargetLabelStyle()
    }
}
