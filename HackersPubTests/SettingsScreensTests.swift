import Foundation
@testable import HackersPub
import Testing

@MainActor
struct AppIconModelTests {
    @Test func aChosenIconIsSelectedOnlyAfterItChanged() async {
        var requested: [String?] = []
        let model = AppIconModel(selected: .logo) { requested.append($0) }

        await model.select(.logo)
        await model.select(.wink)
        await model.select(.logo)

        #expect(requested == ["AppIconWink", nil])
        #expect(model.selected == .logo)
        #expect(!model.hasFailed)
    }

    @Test func aFailureIsShownAndKeepsTheOldIcon() async {
        let model = AppIconModel(selected: .cry) { _ in throw URLError(.unknown) }

        await model.select(.wink)

        #expect(model.selected == .cry)
        #expect(model.hasFailed)
    }

    @Test(arguments: AppIcon.allCases)
    func everyIconIsRecognized(icon: AppIcon) {
        #expect(AppIcon(alternateIconName: icon.alternateIconName) == icon)
    }
}

@MainActor
struct FontDisplayNameTests {
    @Test func theSystemFontIsStoredByIDAndShownTranslated() {
        #expect(FontSettingsManager.displayName(for: "Avenir") == "Avenir")
        #expect(
            FontSettingsManager.displayName(for: FontSettingsManager.systemFontName)
                == NSLocalizedString("fontPicker.systemFont", comment: "")
        )
    }
}
