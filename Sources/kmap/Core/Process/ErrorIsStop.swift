import Foundation

extension Error {
    /// Not a failure: the work, or a tool it ran, was stopped.
    var isStop: Bool {
        if case .cancelled? = self as? ProcessRunError { return true }
        return self is CancellationError
    }
}
