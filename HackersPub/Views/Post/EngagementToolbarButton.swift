import SwiftUI

enum EngagementGesture: Equatable {
    case tap
    case longPress
}

/// A bar button that tells a tap from a long press, which `Button` cannot.
struct EngagementToolbarButton: View {
    let action: EngagementAction
    let showsZeroCount: Bool
    let isLoading: Bool
    let perform: (EngagementGesture) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: action.primary.systemImage)
                .opacity(isLoading ? 0 : 1)
                .overlay {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

            if let count = action.count, showsZeroCount || count > 0 {
                Text(count, format: .number.notation(.compactName))
                    .font(.caption)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(action.tint)
        .opacity(action.restriction == nil ? 1 : 0.5)
        .minimumHitTarget()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(action.primary.title)
        .accessibilityValue(action.count.map { $0.formatted() } ?? "")
        .accessibilityHint(action.restriction ?? "")
        .accessibilityAddTraits(action.isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("post.action.\(action.kind.rawValue)")
        .accessibilityAction {
            perform(.tap)
        }
        .accessibilityActions {
            if let alternate = action.alternate {
                Button(alternate.title) {
                    perform(.longPress)
                }
            }
        }
        .gesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    if action.alternate != nil {
                        perform(.longPress)
                    }
                }
                .exclusively(
                    before: TapGesture()
                        .onEnded {
                            perform(.tap)
                        }
                )
        )
    }
}

private extension EngagementAction {
    var tint: Color {
        guard isActive else { return .secondary }
        return switch kind {
        case .share: .green
        case .react: .red
        case .bookmark: .yellow
        case .reply, .quote: .secondary
        }
    }
}
