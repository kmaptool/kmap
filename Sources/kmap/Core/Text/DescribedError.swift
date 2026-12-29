import Foundation

/// Makes the description of an error its `localizedDescription` too, unless it has an
/// `errorDescription`.
extension LocalizedError where Self: CustomStringConvertible {
    var errorDescription: String? { description }
}
