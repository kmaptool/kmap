/// The number is in the file VERSION, from which `make version` writes `VersionNumber.swift`.
enum Version {
    /// As `kmap --version` prints it.
    static var line: String { "kmap \(number)" }

    /// With a mark for a debug build, which is several times slower.
    static var full: String {
        #if DEBUG
        return "\(line) (debug)"
        #else
        return line
        #endif
    }
}
