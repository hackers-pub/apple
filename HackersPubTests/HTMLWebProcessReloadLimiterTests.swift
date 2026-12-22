@testable import HackersPub
import Testing

struct HTMLWebProcessReloadLimiterTests {
    @Test
    func refusesAFourthReloadWithinAMinuteAndRecoversAfterwards() {
        let start = ContinuousClock.now
        var limiter = HTMLWebProcessReloadLimiter()

        let allowed = [0, 10, 20, 30, 59, 60, 61, 70].map { seconds in
            limiter.allowsReload(at: start + .seconds(seconds))
        }

        #expect(allowed == [true, true, true, false, false, true, false, true])
    }
}
