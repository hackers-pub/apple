import Foundation
import SwiftUI
import UIKit

struct PendingPhotoAttachment: Identifiable, Equatable {
    var id = UUID()
    let data: Data
    let image: UIImage
    /// Any change made by hand counts as the author's own text.
    var alt = "" {
        didSet {
            if alt != oldValue { needsAltReview = false }
        }
    }

    var uploadedMediumID: String?
    var uploadedMediumNodeID: String?
    /// The text was generated and nobody has confirmed it.
    private(set) var needsAltReview = false

    var hasAltText: Bool {
        !alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    mutating func applyGeneratedAlt(_ text: String) {
        alt = text
        needsAltReview = true
    }

    mutating func confirmAlt() {
        needsAltReview = false
    }

    var requiresUpload: Bool {
        uploadedMediumID == nil
    }

    mutating func forgetUploadedMedium() {
        uploadedMediumID = nil
        uploadedMediumNodeID = nil
    }

    mutating func recordUploadedMedium(id: String, nodeID: String? = nil) {
        uploadedMediumID = id
        if let nodeID {
            uploadedMediumNodeID = nodeID
        }
    }
}

@MainActor
struct ComposePhotoAttachmentUploadAdapter {
    private let attachments: Binding<[PendingPhotoAttachment]>

    init(attachments: Binding<[PendingPhotoAttachment]>) {
        self.attachments = attachments
    }

    func upload(
        upload: (PendingPhotoAttachment) async throws -> String
    ) async throws -> [HackersPub.CreateNoteMediumInput] {
        try await self.upload(snapshot: attachments.wrappedValue, upload: upload)
    }

    func upload(
        snapshot: [PendingPhotoAttachment],
        upload: (PendingPhotoAttachment) async throws -> String
    ) async throws -> [HackersPub.CreateNoteMediumInput] {
        try await ComposePhotoUploadCoordinator.upload(
            attachments: snapshot,
            cachedMediumID: { attachment in
                attachments.wrappedValue
                    .first(where: { $0.id == attachment.id })?
                    .uploadedMediumID
            },
            upload: { attachment in
                try await upload(attachment)
            },
            cacheMediumID: { index, mediumID in
                guard snapshot.indices.contains(index) else { return }

                var currentAttachments = attachments.wrappedValue
                guard let currentIndex = currentAttachments.firstIndex(
                    where: { $0.id == snapshot[index].id }
                ) else {
                    return
                }
                currentAttachments[currentIndex].recordUploadedMedium(id: mediumID)
                attachments.wrappedValue = currentAttachments
            },
            makeMedium: { attachment, mediumID in
                HackersPub.CreateNoteMediumInput(
                    alt: attachment.alt.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ),
                    mediumId: mediumID
                )
            }
        )
    }
}

/// Generates alt text for one pending attachment, uploading it first when needed.
/// The generated text lands only if the user left the alt text untouched while generation ran.
@MainActor
struct ComposePhotoAltTextGenerator {
    struct UploadedMedium: Equatable {
        let id: String
        let nodeID: String
    }

    private let attachments: Binding<[PendingPhotoAttachment]>

    init(attachments: Binding<[PendingPhotoAttachment]>) {
        self.attachments = attachments
    }

    /// Returns the attachment's alt text after generation: the generated text, or the user's
    /// concurrent edit when one happened while the generator was suspended.
    func generate(
        for attachmentID: PendingPhotoAttachment.ID,
        upload: (Data) async throws -> UploadedMedium,
        generateAltText: (_ mediumNodeID: String) async throws -> String
    ) async throws -> String {
        guard let initial = attachments.wrappedValue.first(where: { $0.id == attachmentID }) else {
            throw CancellationError()
        }

        var nodeID = initial.uploadedMediumNodeID
        let altBeforeGenerate = initial.alt

        if nodeID == nil {
            let uploaded = try await upload(initial.data)
            guard let currentIndex = currentIndex(of: attachmentID) else {
                throw CancellationError()
            }
            attachments.wrappedValue[currentIndex].recordUploadedMedium(
                id: uploaded.id,
                nodeID: uploaded.nodeID
            )
            nodeID = uploaded.nodeID
        }

        guard let mediumNodeID = nodeID else {
            throw MediumUploadError.missingPayload(.mediumID)
        }

        let generated = try await generateAltText(mediumNodeID)
        guard let currentIndex = currentIndex(of: attachmentID) else {
            throw CancellationError()
        }
        return Self.applyGenerated(
            generated,
            to: &attachments.wrappedValue[currentIndex],
            altBeforeGenerate: altBeforeGenerate
        )
    }

    /// Applies generated text unless the alt text changed since generation started.
    static func applyGenerated(
        _ generated: String,
        to attachment: inout PendingPhotoAttachment,
        altBeforeGenerate: String
    ) -> String {
        if attachment.alt == altBeforeGenerate {
            attachment.applyGeneratedAlt(generated)
        }
        return attachment.alt
    }

    private func currentIndex(of attachmentID: PendingPhotoAttachment.ID) -> Int? {
        attachments.wrappedValue.firstIndex(where: { $0.id == attachmentID })
    }
}

struct ComposePhotoAttachmentDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var attachment: PendingPhotoAttachment
    let onGenerateAltText: () async throws -> Void
    @State private var isGeneratingAltText = false
    @State private var generationError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Image(uiImage: attachment.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .listRowInsets(
                            EdgeInsets(
                                top: 12,
                                leading: 12,
                                bottom: 12,
                                trailing: 12
                            )
                        )
                }

                Section {
                    TextField(
                        NSLocalizedString(
                            "compose.photos.altPlaceholder",
                            comment: "Photo alt text placeholder"
                        ),
                        text: $attachment.alt,
                        axis: .vertical
                    )
                    .lineLimit(3 ... 6)

                    if attachment.needsAltReview {
                        Label(
                            NSLocalizedString(
                                "compose.photos.alt.reviewHint",
                                comment: "Asks the author to check generated alt text; Done is the button title"
                            ),
                            systemImage: "exclamationmark.circle"
                        )
                        .font(.footnote)
                    }

                    Button {
                        Task { @MainActor in
                            isGeneratingAltText = true
                            defer { isGeneratingAltText = false }
                            do {
                                try await onGenerateAltText()
                            } catch is CancellationError {
                                return
                            } catch {
                                generationError = UserFacingErrorMapper
                                    .map(error, context: .compose)
                                    .localizedDescription
                            }
                        }
                    } label: {
                        HStack {
                            if isGeneratingAltText {
                                ProgressView()
                            } else {
                                Image(systemName: "wand.and.sparkles")
                            }
                            Text(
                                NSLocalizedString(
                                    "compose.photos.alt.generate",
                                    comment: "Generate photo alt text button"
                                )
                            )
                        }
                    }
                    .disabled(isGeneratingAltText)
                } footer: {
                    Text(
                        NSLocalizedString(
                            "compose.photos.alt.footer",
                            comment: "Alt text guidance"
                        )
                    )
                }
            }
            .navigationTitle(
                NSLocalizedString(
                    "compose.photos.details",
                    comment: "Photo details title"
                )
            )
            .navigationBarTitleDisplayMode(.inline)
            .alert(
                NSLocalizedString(
                    "compose.photos.alt.generateError.title",
                    comment: "Generate photo alt text error title"
                ),
                isPresented: Binding(
                    get: { generationError != nil },
                    set: { if !$0 { generationError = nil } }
                )
            ) {
                Button(NSLocalizedString("compose.error.ok", comment: "OK button")) {
                    generationError = nil
                }
            } message: {
                if let generationError {
                    Text(generationError)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        NSLocalizedString(
                            "settings.done",
                            comment: "Done button"
                        )
                    ) {
                        attachment.confirmAlt()
                        dismiss()
                    }
                }
            }
        }
    }
}
