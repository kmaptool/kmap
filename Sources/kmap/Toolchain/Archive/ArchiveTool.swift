enum ArchiveTool: Equatable {
    case unzip
    /// GNU tar on Linux, which reads no zip.
    case tar
}
