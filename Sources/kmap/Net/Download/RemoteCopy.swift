import Foundation

/// The copy of a file that ranges are read of, by its size: servers behind 1 name may date 1 copy
/// differently.
final class RemoteCopy: Sendable {
    private let size: Locked<Int64?>

    /// - Parameter size: of the whole file. Where not known, it is taken from the first answer.
    init(size: Int64? = nil) {
        self.size = Locked(size)
    }

    /// Whether an answer is of this copy.
    func isOf(size told: Int64) -> Bool {
        size.withLock { size in
            if size == nil { size = told }
            return size == told
        }
    }
}
