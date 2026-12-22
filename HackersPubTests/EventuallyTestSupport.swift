import Foundation
import Testing

/// Waits for an outcome of work that runs elsewhere on the main actor. It yields
/// while the work is short and then sleeps, so a loaded machine only makes it
/// slower.
@MainActor
func expectEventually(
    timeout: Duration = .seconds(20),
    _ condition: @MainActor () -> Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    let deadline = ContinuousClock.now + timeout
    for _ in 0 ..< 50 where !condition() {
        await Task.yield()
    }
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(condition(), "The awaited outcome never came", sourceLocation: sourceLocation)
}

/// Lets everything that is already queued on the main actor run, for asserting
/// that a late response changed nothing.
@MainActor
func runQueuedMainActorWork() async {
    for _ in 0 ..< 10 {
        await Task { @MainActor in }.value
    }
}
