/// The kind of mark on the screen.
enum LogKind: String, Sendable {
    case plain
    case step
    /// The successful end of a piece of work.
    case ok
    /// A line of another program.
    case output
}
