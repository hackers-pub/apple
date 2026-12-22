import Foundation

func actorProfileURL(handle: String) -> URL? {
    let normalized = handle.hasPrefix("@") ? handle : "@\(handle)"
    return AppOrigin.current.webURL(path: normalized)
}
