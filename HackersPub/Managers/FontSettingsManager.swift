import Combine
import SwiftUI
import UIKit

@MainActor
final class FontSettingsManager: ObservableObject {
    static let shared = FontSettingsManager()
    nonisolated static let systemFontName = "System"

    /// `systemFontName` is an identifier in the settings, not text to show.
    static func displayName(for fontName: String) -> String {
        fontName == systemFontName
            ? NSLocalizedString("fontPicker.systemFont", comment: "Name of the system font")
            : fontName
    }

    private let defaults: UserDefaults

    /// User preferences stored in UserDefaults with manual publishing
    @Published var selectedFontName: String {
        didSet {
            defaults.set(selectedFontName, forKey: "selectedFontName")
        }
    }

    @Published var fontSizeMultiplier: Double {
        didSet {
            defaults.set(fontSizeMultiplier, forKey: "fontSizeMultiplier")
        }
    }

    @Published var useSystemDynamicType: Bool {
        didSet {
            defaults.set(useSystemDynamicType, forKey: "useSystemDynamicType")
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Load saved preferences
        selectedFontName = defaults.string(forKey: "selectedFontName") ?? Self.systemFontName
        fontSizeMultiplier =
            defaults.double(forKey: "fontSizeMultiplier") != 0
                ? defaults.double(forKey: "fontSizeMultiplier")
                : 1.0
        useSystemDynamicType = defaults.object(forKey: "useSystemDynamicType") as? Bool ?? true
    }

    /// Get font name for CSS
    var cssFontFamily: String {
        switch selectedFontName {
        case Self.systemFontName:
            return "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif"

        default:
            // For custom fonts, wrap in quotes and provide fallback
            return "'\(selectedFontName)', -apple-system, sans-serif"
        }
    }

    func uiFont(for textStyle: UIFont.TextStyle, weight: UIFont.Weight = .regular) -> UIFont {
        let size = scaledSize(for: textStyle)
        return Self.resolvedUIFont(named: selectedFontName, size: size, weight: weight)
    }

    nonisolated static func resolvedUIFont(
        named fontName: String,
        size: CGFloat,
        weight: UIFont.Weight,
        facesOfFamily: (String) -> [String] = UIFont.fontNames(forFamilyName:)
    ) -> UIFont {
        guard fontName != Self.systemFontName else {
            return UIFont.systemFont(ofSize: size, weight: weight)
        }

        guard let baseFont = UIFont(name: fontName, size: size) else {
            return UIFont.systemFont(ofSize: size, weight: weight)
        }

        let requestedWeight = weight.rawValue
        let baseDistance = abs(Self.fontWeight(for: baseFont) - requestedWeight)
        let closestFamilyFace = facesOfFamily(baseFont.familyName)
            .compactMap { UIFont(name: $0, size: size) }
            .min { lhs, rhs in
                abs(Self.fontWeight(for: lhs) - requestedWeight) < abs(Self.fontWeight(for: rhs) - requestedWeight)
            }

        guard let closestFamilyFace else { return baseFont }
        let closestDistance = abs(Self.fontWeight(for: closestFamilyFace) - requestedWeight)
        if closestDistance < baseDistance {
            return closestFamilyFace
        }
        return baseFont
    }

    private nonisolated static func fontWeight(for font: UIFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        if let number = traits?[.weight] as? NSNumber {
            return CGFloat(number.doubleValue)
        }

        return font.fontDescriptor.symbolicTraits.contains(.traitBold)
            ? UIFont.Weight.bold.rawValue
            : UIFont.Weight.regular.rawValue
    }

    func font(for textStyle: UIFont.TextStyle) -> Font {
        let size = scaledSize(for: textStyle)

        if selectedFontName == Self.systemFontName {
            return .system(size: size)
        }

        // The size already follows Dynamic Type, so it must not scale again.
        return .custom(selectedFontName, fixedSize: size)
    }

    /// Get scaled font size based on user preference
    func scaledSize(for textStyle: UIFont.TextStyle) -> CGFloat {
        if useSystemDynamicType {
            // Disable multipling font size
            return UIFont.preferredFont(forTextStyle: textStyle).pointSize
        } else {
            // Base sizes when not using dynamic type
            let baseSize: CGFloat = {
                switch textStyle {
                case .largeTitle: return 34
                case .title1: return 28
                case .title2: return 22
                case .title3: return 20
                case .headline: return 17
                case .body: return 17
                case .callout: return 16
                case .subheadline: return 15
                case .footnote: return 13
                case .caption1: return 12
                case .caption2: return 11
                default: return 17
                }
            }()
            return baseSize * fontSizeMultiplier
        }
    }

    func resetToDefaults() {
        selectedFontName = Self.systemFontName
        fontSizeMultiplier = 1.0
        useSystemDynamicType = true
    }
}
