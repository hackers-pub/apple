@preconcurrency import Apollo
@testable import HackersPub
import Testing

struct ReportReasonPolicyTests {
    @Test func rejectsReasonsShorterThanTenUnitsAfterTrimming() {
        #expect(ReportReasonPolicy.validity(of: "123456789") == .tooShort)
        #expect(ReportReasonPolicy.validity(of: "   123456789 \n\n") == .tooShort)
        #expect(ReportReasonPolicy.validity(of: "  \n\t  ") == .tooShort)
    }

    @Test func acceptsTheBoundaryLengths() {
        #expect(ReportReasonPolicy.validity(of: "1234567890") == .valid)
        #expect(ReportReasonPolicy.validity(of: "\n 1234567890 \n") == .valid)
        #expect(ReportReasonPolicy.validity(of: String(repeating: "a", count: 4096)) == .valid)
    }

    @Test func rejectsReasonsLongerThanTheServerMaximum() {
        #expect(ReportReasonPolicy.validity(of: String(repeating: "a", count: 4097)) == .tooLong)
    }

    @Test func countsUTF16UnitsLikeTheServer() {
        // Five emoji are five characters but ten UTF-16 units, which is what
        // the server's JavaScript `length` measures.
        let emoji = String(repeating: "😀", count: 5)
        #expect(ReportReasonPolicy.length(of: emoji) == 10)
        #expect(ReportReasonPolicy.validity(of: emoji) == .valid)
        #expect(ReportReasonPolicy.validity(of: String(repeating: "😀", count: 2049)) == .tooLong)
        #expect(ReportReasonPolicy.validity(of: "불편한 내용이 있습니다") == .valid)
    }
}

struct ReportContentOutcomeMapperTests {
    @Test func mapsEveryResultMember() {
        #expect(ReportContentOutcomeMapper.outcome(for: .flag, hasGraphQLErrors: false) == .submitted)
        #expect(
            ReportContentOutcomeMapper.outcome(for: .duplicateReport, hasGraphQLErrors: false)
                == .alreadyReported
        )
        #expect(
            ReportContentOutcomeMapper.outcome(for: .invalidInput(path: "reason"), hasGraphQLErrors: false)
                == .invalidReason
        )
        #expect(
            ReportContentOutcomeMapper.outcome(for: .invalidInput(path: "targetId"), hasGraphQLErrors: false)
                == .targetUnavailable
        )
        #expect(
            ReportContentOutcomeMapper.outcome(for: .notAuthenticated, hasGraphQLErrors: false)
                == .notAuthenticated
        )
    }

    @Test func treatsTopLevelErrorsWithoutDataAsAnUnavailableTarget() {
        // A wrong-typed ID yields `errors` with `data: null`.
        #expect(ReportContentOutcomeMapper.outcome(for: nil, hasGraphQLErrors: true) == .targetUnavailable)
        #expect(ReportContentOutcomeMapper.outcome(for: nil, hasGraphQLErrors: false) == .failed)
        #expect(ReportContentOutcomeMapper.outcome(for: .unknown, hasGraphQLErrors: false) == .failed)
    }
}

@MainActor
struct ContentReportDispatcherTests {
    private final class Recorder {
        var mutations: [HackersPub.ReportContentMutation] = []
    }

    private let postTarget = ReportContentTarget(id: "Tm90ZTp4", kind: .post, handle: "@author@remote.example")

    private func makeDispatcher(
        recorder: Recorder,
        outcome: ReportContentOutcome = .submitted,
        error: Error? = nil
    ) -> ContentReportDispatcher {
        ContentReportDispatcher(
            perform: { mutation in
                recorder.mutations.append(mutation)
                if let error {
                    throw error
                }
                return outcome
            },
            loadDetails: { _ in nil }
        )
    }

    private func forwardValue(_ mutation: HackersPub.ReportContentMutation) -> Bool? {
        if case let .some(value) = mutation.forwardToRemote {
            return value
        }
        return nil
    }

    @Test func invalidReasonNeverReachesTheNetwork() async {
        let recorder = Recorder()
        let dispatcher = makeDispatcher(recorder: recorder)

        let outcome = await dispatcher.submit(
            target: postTarget,
            reason: "  short  ",
            forwardToRemote: false,
            isRemote: false
        )

        #expect(outcome == .invalidReason)
        #expect(recorder.mutations.isEmpty)
    }

    @Test func sendsTheTrimmedReasonAndTargetID() async {
        let recorder = Recorder()
        let dispatcher = makeDispatcher(recorder: recorder)

        let outcome = await dispatcher.submit(
            target: postTarget,
            reason: "\n  This post contains spam links.  \n",
            forwardToRemote: false,
            isRemote: true
        )

        #expect(outcome == .submitted)
        #expect(recorder.mutations.count == 1)
        #expect(recorder.mutations.first?.targetId == "Tm90ZTp4")
        #expect(recorder.mutations.first?.reason == "This post contains spam links.")
        #expect(recorder.mutations.first.flatMap(forwardValue) == false)
    }

    @Test func forwardsOnlyForRemoteTargets() async {
        let recorder = Recorder()
        let dispatcher = makeDispatcher(recorder: recorder)
        let reason = "This post contains spam links."

        _ = await dispatcher.submit(target: postTarget, reason: reason, forwardToRemote: true, isRemote: false)
        _ = await dispatcher.submit(target: postTarget, reason: reason, forwardToRemote: true, isRemote: true)

        #expect(recorder.mutations.map(forwardValue) == [false, true])
    }

    @Test func transportFailureIsReportedAsFailed() async {
        struct TransportFailure: Error {}
        let recorder = Recorder()
        let dispatcher = makeDispatcher(recorder: recorder, error: TransportFailure())

        let outcome = await dispatcher.submit(
            target: postTarget,
            reason: "This post contains spam links.",
            forwardToRemote: false,
            isRemote: false
        )

        #expect(outcome == .failed)
    }

    @Test func extractsTheHostFromAFediverseHandle() {
        #expect(reportHandleHost("@user@remote.example") == "remote.example")
        #expect(reportHandleHost("user@hackers.pub") == "hackers.pub")
    }
}

