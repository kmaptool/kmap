import Foundation

/// An error that describes itself says the same through `localizedDescription`, which reads
/// `LocalizedError` alone. An explicit `errorDescription` still wins.
extension LocalizedError where Self: CustomStringConvertible {
    var errorDescription: String? { description }
}
