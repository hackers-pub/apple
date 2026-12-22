enum NewsToolbarPolicy {
    static func showsAdmin(isAuthenticated: Bool, isModerator: Bool) -> Bool {
        isAuthenticated && isModerator
    }
}
