import Foundation

/// A file read by ranges.
protocol ByteSource: Sendable {
    func bytes(at offset: Int64, count: Int) async throws -> Data
    /// Drops the kept ranges, as after one that does not make sense.
    func forget()
}
