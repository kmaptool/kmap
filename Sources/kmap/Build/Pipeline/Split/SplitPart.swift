import Foundation

enum SplitPart: Hashable, Sendable {
    case annotate, cut

    /// Seconds on Germany.
    static func course(annotating: Double) -> ProgressCourse<SplitPart> {
        ProgressCourse([(.annotate, annotating), (.cut, 78.7)])
    }
}
