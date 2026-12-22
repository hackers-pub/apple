import Foundation
@testable import HackersPub
import Testing

@MainActor
struct DiagnosticsReporterTests {
    private enum Call: Equatable {
        case start(recordsReplay: Bool)
        case stop
        case setUser(String?)
    }

    private final class Recorder {
        var calls: [Call] = []
    }

    private let recorder = Recorder()
    private let defaults = UserDefaults(suiteName: "DiagnosticsReporterTests-\(UUID().uuidString)")!

    private func makeReporter(recordsReplay: Bool = false) -> DiagnosticsReporter {
        DiagnosticsReporter(
            sdk: DiagnosticsReporter.SDK(
                start: { [recorder] in recorder.calls.append(.start(recordsReplay: $0)) },
                stop: { [recorder] in recorder.calls.append(.stop) },
                setUser: { [recorder] in recorder.calls.append(.setUser($0)) }
            ),
            defaults: defaults,
            recordsReplay: recordsReplay
        )
    }

    @Test func reportsAreOnByDefault() {
        let reporter = makeReporter(recordsReplay: true)

        reporter.applyPreference()
        reporter.setUser(id: "alice")

        #expect(recorder.calls == [.start(recordsReplay: true), .setUser(nil), .setUser("alice")])
    }

    @Test func nothingStartsWhenReportsAreOff() {
        defaults.set(false, forKey: DiagnosticsReporter.preferenceKey)
        let reporter = makeReporter()

        reporter.applyPreference()
        reporter.setUser(id: "alice")

        #expect(recorder.calls.isEmpty)
    }

    @Test func theSwitchWorksAtOnceAndKeepsTheLaunchDecisionAndUser() {
        let reporter = makeReporter(recordsReplay: true)
        reporter.applyPreference()
        reporter.setUser(id: "alice")
        recorder.calls = []

        defaults.set(false, forKey: DiagnosticsReporter.preferenceKey)
        reporter.applyPreference()
        reporter.applyPreference()
        defaults.set(true, forKey: DiagnosticsReporter.preferenceKey)
        reporter.applyPreference()

        #expect(recorder.calls == [.stop, .start(recordsReplay: true), .setUser("alice")])
    }

    @Test func thePrivacyManifestDeclaresWhatReportsContain() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        )
        let types = try #require(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])

        #expect(Set(types.compactMap { $0["NSPrivacyCollectedDataType"] as? String }) == [
            "NSPrivacyCollectedDataTypeUserID",
            "NSPrivacyCollectedDataTypeCrashData",
            "NSPrivacyCollectedDataTypePerformanceData",
            "NSPrivacyCollectedDataTypeOtherDiagnosticData"
        ])
        for type in types {
            #expect(type["NSPrivacyCollectedDataTypeLinked"] as? Bool == true)
            #expect(type["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
        }
    }
}
