import SwiftUI

/// What the composer is doing with the note after Post was tapped.
enum ComposeSubmissionProgress: Equatable {
    case uploading(photo: Int, count: Int)
    /// The note itself is on its way. Stopping now could leave it posted without the author knowing.
    case sending
}

/// Covers the composer while a note is sent. Uploads can be cancelled; the note itself cannot.
struct ComposeSubmissionProgressView: View {
    let progress: ComposeSubmissionProgress?
    let isCancelling: Bool
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            switch progress {
            case let .uploading(photo, count):
                ProgressView(value: Double(photo - 1), total: Double(count)) {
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
                    .monospacedDigit()
                }
                Button(
                    NSLocalizedString("compose.cancel", comment: "Cancel button"),
                    role: .cancel,
                    action: onCancel
                )
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(isCancelling)
            case .sending, nil:
                ProgressView(NSLocalizedString("compose.progress.sending", comment: "The note is being sent"))
            }
        }
        .padding()
        .frame(maxWidth: 280)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .padding()
        .accessibilityElement(children: .contain)
    }
}
