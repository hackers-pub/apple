@testable import HackersPub
import SwiftUI
import Testing
import UIKit

struct FontSettingsManagerFontResolutionTests {
    @Test func customFamilyUsesACloserFaceForTheRequestedWeight() throws {
        let base = try #require(UIFont(name: "Helvetica", size: 17))
        let resolved = FontSettingsManager.resolvedUIFont(
            named: base.fontName,
            size: 17,
            weight: .bold
        )

        #expect(resolved.familyName == base.familyName)
        #expect(weightDistance(for: resolved, from: .bold) < weightDistance(for: base, from: .bold))
    }

    @Test func unavailableCustomFontUsesTheRequestedSystemWeight() {
        let requestedWeight: UIFont.Weight = .semibold
        let resolved = FontSettingsManager.resolvedUIFont(
            named: "HackersPub-Not-A-Font",
            size: 17,
            weight: requestedWeight
        )

        #expect(weightDistance(for: resolved, from: requestedWeight) < 0.01)
    }

    @Test func singleFaceCustomFamilyKeepsItsSelectedFaceWhenWeightIsUnsupported() throws {
        let base = try #require(UIFont(name: "Helvetica", size: 17))
        let resolved = FontSettingsManager.resolvedUIFont(
            named: base.fontName,
            size: 17,
            weight: .bold,
            facesOfFamily: { _ in [base.fontName] }
        )

        #expect(resolved.fontName == base.fontName)
    }

    @Test @MainActor func aCustomFontDoesNotScaleASecondTime() throws {
        let suiteName = "FontSettingsManagerTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = FontSettingsManager(defaults: defaults)
        settings.selectedFontName = "Helvetica"
        let size = settings.scaledSize(for: .body)

        #expect(settings.font(for: .body) == Font.custom("Helvetica", fixedSize: size))
        #expect(settings.font(for: .body) != Font.custom("Helvetica", size: size))
        #expect(FontSettingsManager(defaults: defaults).selectedFontName == "Helvetica")
    }

    @Test func theCatalogStartsWithTheSystemFontAndListsOnlyAvailableCommonFonts() {
        let catalog = FontCatalog(
            fontNames: ["Zapfino", "arial", "Courier", "arial"],
            isAvailable: { ["Courier", "Arial"].contains($0) }
        )

        #expect(catalog.common == ["System", "Arial", "Courier"])
        #expect(catalog.all == ["System", "arial", "Courier", "Zapfino"])
    }

    private func weightDistance(for font: UIFont, from requestedWeight: UIFont.Weight) -> CGFloat {
        abs(descriptorWeight(for: font) - requestedWeight.rawValue)
    }

    private func descriptorWeight(for font: UIFont) -> CGFloat {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        guard let number = traits?[.weight] as? NSNumber else { return 0 }
        return CGFloat(number.doubleValue)
    }
}
