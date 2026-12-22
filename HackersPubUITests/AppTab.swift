import XCTest

/// A tab, found by its identifier or by its name in either app language.
///
/// SwiftUI adds the identifiers of tabs only when the tab bar is updated again, which can be many
/// seconds after launch. The names are there from the start.
struct AppTab {
    static let search = AppTab(identifier: "tab.search", names: ["Search", "검색"])
    static let signIn = AppTab(identifier: "tab.sign-in", names: ["Sign In", "로그인"])

    let identifier: String
    let names: [String]
}

extension XCUIApplication {
    @MainActor
    func tab(_ tab: AppTab) -> XCUIElement {
        buttons.matching(NSPredicate(
            format: "identifier == %@ OR label IN %@",
            tab.identifier,
            tab.names
        )).firstMatch
    }
}
