import Foundation
@testable import HackersPub
import Testing

struct AuthPresentationPolicyTests {
    @Test func keepsTheFullBCP47LanguageTagForTheDefaultLocale() {
        #expect(
            AuthLocalePolicy.effectiveLocale(
                requested: nil,
                currentLocale: Locale(identifier: "zh-Hant-TW")
            ) == "zh-Hant-TW"
        )
        #expect(
            AuthLocalePolicy.effectiveLocale(
                requested: "ko-KR",
                currentLocale: Locale(identifier: "en-US")
            ) == "ko-KR"
        )
    }

    @Test func makesAPasskeyListFailureRetryable() {
        var state = PasskeyListLoadState.idle
        state.beginLoading()
        #expect(state == .loading)
        state.fail()
        #expect(state == .failed)
        state.beginLoading()
        state.finishLoading()
        #expect(state == .idle)
    }
}
