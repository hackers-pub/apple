import SwiftUI

struct EngagementToolbarAccessibility: Equatable {
    static let minimumHitSize = 44

    let label: String
    let value: String
    let alternateActionName: String?

    init(label: String, count: Int, alternateActionName: String? = nil) {
        self.label = label
        value = String(count)
        self.alternateActionName = alternateActionName
    }
}

enum EngagementToolbarGestureAction: Equatable {
    case tap
    case longPress
}

enum EngagementToolbarGesturePolicy {
    static func dispatch(
        _ action: EngagementToolbarGestureAction,
        onTap: () -> Void,
        onLongPress: (() -> Void)?
    ) {
        switch action {
        case .tap:
            onTap()
        case .longPress:
            onLongPress?()
        }
    }
}

private struct EngagementToolbarAlternateAction: ViewModifier {
    let name: String?
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let name, let action {
            content.accessibilityAction(named: Text(name)) {
                action()
            }
        } else {
            content
        }
    }
}

struct EngagementToolbarButton: View {
    let icon: String
    let count: Int
    let showsZeroCount: Bool
    let accessibility: EngagementToolbarAccessibility
    let tint: Color
    let isLoading: Bool
    let onTap: () -> Void
    let onLongPress: (() -> Void)?

    init(
        icon: String,
        count: Int,
        showsZeroCount: Bool,
        accessibilityLabel: String,
        accessibilityLongPressLabel: String? = nil,
        tint: Color = .secondary,
        isLoading: Bool = false,
        onTap: @escaping () -> Void,
        onLongPress: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.count = count
        self.showsZeroCount = showsZeroCount
        accessibility = EngagementToolbarAccessibility(
            label: accessibilityLabel,
            count: count,
            alternateActionName: accessibilityLongPressLabel
        )
        self.tint = tint
        self.isLoading = isLoading
        self.onTap = onTap
        self.onLongPress = onLongPress
    }

    var body: some View {
        HStack(spacing: 4) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                Image(systemName: icon)
                    .foregroundStyle(tint)
            }

            if showsZeroCount || count > 0 {
                Text("\(count)")
                    .font(.caption)
                    .foregroundStyle(tint)
            }
        }
        .frame(
            minWidth: CGFloat(EngagementToolbarAccessibility.minimumHitSize),
            minHeight: CGFloat(EngagementToolbarAccessibility.minimumHitSize)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibility.label)
        .accessibilityValue(accessibility.value)
        .accessibilityAction {
            EngagementToolbarGesturePolicy.dispatch(
                .tap,
                onTap: onTap,
                onLongPress: onLongPress
            )
        }
        .modifier(
            EngagementToolbarAlternateAction(
                name: accessibility.alternateActionName,
                action: onLongPress
            )
        )
        .gesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    EngagementToolbarGesturePolicy.dispatch(
                        .longPress,
                        onTap: onTap,
                        onLongPress: onLongPress
                    )
                }
                .exclusively(
                    before: TapGesture()
                        .onEnded {
                            EngagementToolbarGesturePolicy.dispatch(
                                .tap,
                                onTap: onTap,
                                onLongPress: onLongPress
                            )
                        }
                )
        )
    }
}
