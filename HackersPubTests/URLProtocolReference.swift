import Foundation

/// Hands a stub protocol to the queue or task that answers its request.
///
/// Foundation marks URLProtocol as not Sendable. This is safe here because the stubs only call their
/// client from that one place and guard any state shared with stopLoading().
struct URLProtocolReference<Stub: URLProtocol>: @unchecked Sendable {
    private(set) weak var value: Stub?

    init(_ value: Stub) {
        self.value = value
    }
}
