import Foundation

struct ComposePhotoLoadFeedback {
    let omittedForLimitCount: Int
    private(set) var failedCount = 0
    private(set) var hasTooLargePhoto = false

    init(omittedForLimitCount: Int) {
        self.omittedForLimitCount = max(0, omittedForLimitCount)
    }

    mutating func recordFailure() {
        failedCount += 1
    }

    mutating func recordFailure(_ error: any Error) {
        if case MediumUploadError.fileTooLarge = error {
            hasTooLargePhoto = true
        } else {
            recordFailure()
        }
    }

    func localizedMessage(
        localize: (_ key: String, _ count: Int) -> String = L10nPlural.string
    ) -> String? {
        var messages: [String] = []
        if omittedForLimitCount > 0 {
            messages.append(
                localize("compose.photos.error.limitOmittedCount", omittedForLimitCount)
            )
        }
        if failedCount > 0 {
            messages.append(
                localize("compose.photos.error.loadFailedCount", failedCount)
            )
        }
        if hasTooLargePhoto {
            messages.append(
                NSLocalizedString("compose.photos.error.tooLarge", comment: "Photos over the size limit were left out")
            )
        }
        return messages.isEmpty ? nil : messages.joined(separator: "\n")
    }
}
