/// Bounds how often a view reloads after WebKit ends its content process, so a
/// document that exhausts memory every time cannot reload forever.
struct HTMLWebProcessReloadLimiter {
    private static let maximumReloads = 3
    private static let interval: Duration = .seconds(60)

    private var recentReloads: [ContinuousClock.Instant] = []

    mutating func allowsReload(at now: ContinuousClock.Instant = .now) -> Bool {
        recentReloads.removeAll { now - $0 >= Self.interval }
        guard recentReloads.count < Self.maximumReloads else { return false }
        recentReloads.append(now)
        return true
    }
}
