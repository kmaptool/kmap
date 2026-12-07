import Foundation

enum CompilePart: Sendable {
    case tiles, overview, files

    /// Seconds on Germany.
    static let course = ProgressCourse<CompilePart>([(.tiles, 454.7), (.overview, 6.5), (.files, 37.2)])
}
