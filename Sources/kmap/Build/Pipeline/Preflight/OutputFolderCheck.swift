import Foundation

/// The map is written only at the end, and an hour may pass until then.
struct OutputFolderCheck {
    let folder: URL

    /// The folder, or the nearest one above it that exists.
    private var standing: URL {
        var at = folder.standardizedFileURL
        // Counted, as the root of an absent drive has no end above it.
        for _ in at.pathComponents where FileTools.type(of: at) == nil { at = at.deletingLastPathComponent() }
        return at
    }

    /// The folder itself is not made: 2 builds may start into the same new one. The probe is a folder
    /// with a file, as a build makes: the root of a Windows disk takes folders but no files.
    func run() throws {
        let standing = standing
        let probe = standing.appendingPathComponent(".kmap-\(UUID().uuidString.prefix(8))")
        defer { FileTools.removeIfPresent(probe) }
        do {
            try FileManager.default.createDirectory(at: probe, withIntermediateDirectories: false)
            try FileTools.write("", to: probe.appendingPathComponent("file"))
        } catch {
            throw BuildError.outputFolderUnwritable(Paths.display(folder))
        }
    }
}
