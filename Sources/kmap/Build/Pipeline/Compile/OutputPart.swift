import Foundation

enum OutputPart: Sendable {
    case takeIn, index, write

    /// Seconds on Germany.
    static func course(indexing: Bool) -> ProgressCourse<OutputPart> {
        ProgressCourse([(.takeIn, 6.3), (.index, indexing ? 10.5 : 0), (.write, 10.9)])
    }
}
