@testable import HackersPub
import Testing

struct ComposeLanguageDetectorTests {
    @Test(arguments: [
        // The audit's example: the handle made this Indonesian.
        ("@hongminhee@hackers.pub 감사합니다", "ko"),
        ("네", "ko"),
        ("@alice님 안녕하세요", "ko"),
        ("이 API는 React Native로 만든 라이브러리입니다", "ko"),
        ("ありがとう", "ja"),
        ("@alice@example.com 了解です", "ja"),
        ("SwiftUI のレイアウトについて", "ja"),
        ("這個問題已經解決了，謝謝大家的幫忙", "zh"),
        ("Большое спасибо за вашу помощь", "ru"),
        ("Thank you very much for all of your help", "en"),
        ("@alice@example.com Vielen Dank für deine schnelle Hilfe gestern", "de"),
        ("```\nlet value = compute(input)\n```\n감사합니다", "ko"),
        ("https://example.com/some/long/english/path 확인해 주세요", "ko")
    ])
    func detectsTheLanguageOfTheProse(text: String, language: String) {
        #expect(ComposeLanguageDetector.detect(in: text) == language)
    }

    @Test(arguments: [
        "",
        "@hongminhee@hackers.pub",
        "@alice@example.com @bob@example.org @carol@example.net ",
        "Thanks!",
        "@hongminhee@hackers.pub Thanks",
        "https://example.com/a/very/long/path/that/looks/like/words",
        "[ok](https://example.com/a/very/long/path)",
        "`let descriptionOfTheThing = makeDescription()`",
        "```swift\nlet descriptionOfTheThing = makeDescription()\n```",
        "1234567890 1234567890 !!! 👍👍"
    ])
    func saysNothingWhenTheProseIsTooShort(text: String) {
        #expect(ComposeLanguageDetector.detect(in: text) == nil)
    }
}
