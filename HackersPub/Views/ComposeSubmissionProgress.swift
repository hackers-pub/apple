import SwiftUI

/// What the composer is doing with the note after Post was tapped.
enum ComposeSubmissionProgress: Equatable {
    case uploading(photo: Int, count: Int)
    /// The note itself is on its way. Stopping now could leave it posted without the author knowing.
    case sending
}

/// Covers a composer while photos or the note are sent, in the style of a system alert. A system alert itself
/// cannot show progress. Uploads can be cancelled; the note itself cannot.
struct ComposeSubmissionProgressView: View {
    let progress: ComposeSubmissionProgress?
    let isCancelling: Bool
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            Group {
                switch progress {
                case let .uploading(photo, count):
                    uploading(photo: photo, count: count)
                case .sending, nil:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(NSLocalizedString("compose.progress.sending", comment: "The note is being sent"))
                            .font(.headline)
                    }
                    .padding(24)
                }
            }
            .background(.thickMaterial, in: .rect(cornerRadius: 34))
            .shadow(color: .black.opacity(0.15), radius: 30, y: 10)
            .padding()
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .transition(.opacity)
    }

    private func uploading(photo: Int, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text(
                    String(
                        format: NSLocalizedString(
                            "compose.progress.uploading",
                            comment: "Number of the photo being uploaded, then how many there are"
                        ),
                        locale: .current,
                        photo,
                        count
                    )
                )
                .font(.headline)
                .monospacedDigit()

                ProgressView(value: Double(photo - 1), total: Double(count))
            }
            .padding(.horizontal, 8)

            Button(role: .cancel, action: onCancel) {
                Text(NSLocalizedString("compose.cancel", comment: "Cancel button"))
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(.fill.tertiary, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .disabled(isCancelling)
            .opacity(isCancelling ? 0.4 : 1)
        }
        .padding(.top, 22)
        .padding([.horizontal, .bottom], 16)
        .frame(maxWidth: 300)
    }
}
