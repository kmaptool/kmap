/// Why a source did not give a cell.
enum UnreachedReason {
    /// The source failed, with cells not requested.
    case cutShort(Error)
    /// The server does not give the file, or it came and is gone. It gives others.
    case refused(Error)
    /// The source does not have it.
    case unpublished
}
