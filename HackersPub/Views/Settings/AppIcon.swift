import Observation
import SwiftUI

enum AppIcon: String, CaseIterable, Identifiable {
    case logo = "Logo"
    case cry = "Cry"
    case curious = "Curious"
    case frown = "Frown"
    case wink = "Wink"

    init(alternateIconName: String?) {
        self = Self.allCases.first { $0.alternateIconName == alternateIconName } ?? .logo
    }

    var id: Self {
        self
    }

    /// `nil` selects the primary icon.
    var alternateIconName: String? {
        self == .logo ? nil : "AppIcon\(rawValue)"
    }

    var title: String {
        switch self {
        case .logo: NSLocalizedString("settings.appIcon.default", comment: "App icon name")
        case .cry: NSLocalizedString("settings.appIcon.cry", comment: "App icon name")
        case .curious: NSLocalizedString("settings.appIcon.curious", comment: "App icon name")
        case .frown: NSLocalizedString("settings.appIcon.frown", comment: "App icon name")
        case .wink: NSLocalizedString("settings.appIcon.wink", comment: "App icon name")
        }
    }

    var image: ImageResource {
        switch self {
        case .logo: .logo
        case .cry: .cry
        case .curious: .curious
        case .frown: .frown
        case .wink: .wink
        }
    }
}

@MainActor
@Observable
final class AppIconModel {
    typealias SetIcon = @MainActor (_ alternateIconName: String?) async throws -> Void

    private(set) var selected: AppIcon
    var hasFailed = false
    @ObservationIgnored private let setIcon: SetIcon

    init(
        selected: AppIcon = AppIcon(alternateIconName: UIApplication.shared.alternateIconName),
        setIcon: @escaping SetIcon = { try await UIApplication.shared.setAlternateIconName($0) }
    ) {
        self.selected = selected
        self.setIcon = setIcon
    }

    func select(_ icon: AppIcon) async {
        guard icon != selected else { return }
        do {
            try await setIcon(icon.alternateIconName)
            selected = icon
        } catch {
            hasFailed = true
        }
    }
}
