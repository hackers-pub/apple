extension ActorProtocol {
    /// The display name as plain text, or the handle if there is none.
    var plainName: String {
        ActorNameFormatter.plain(name: name, rawName: rawName, handle: handle)
    }
}
