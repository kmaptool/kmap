import Foundation

struct StockStyle {
    let toolchain: Toolchain

    func unpack(into folder: URL, log: Log, runner: ProcessRunner) async throws {
        guard let mkgmap = toolchain.findMkgmap()?.url else { throw StyleError.noMkgmap }
        guard let archive = Archive.current else { throw StyleError.extractionFailed(Archive.missingNote()) }
        log.step("unpacking the base rule set from mkgmap")

        let staging = StyleFolders.unpacking()
        Folders.ensure(staging)
        defer { FileTools.removeIfPresent(staging) }
        let unpack = archive.unpack(mkgmap, into: staging, matching: ["styles/default/*"])
        try await runner.run(unpack.executable, unpack.arguments) { log.output($0) }

        let style = staging.appendingPathComponent("styles/default")
        guard RuleFiles(directory: style).missing.isEmpty else {
            throw StyleError.extractionFailed("styles/default was not found inside \(mkgmap.lastPathComponent)")
        }
        try Self.fill(folder, with: style)
        Folders.ensure(folder.appendingPathComponent("inc", isDirectory: true))
        try RuleFiles(directory: folder).write(StyleAssets.contourLinesMetric, to: "inc/contour_lines")
    }

    /// A new folder: the unpacked one has the date of the archive, and another kmap would clear it
    /// away.
    static func fill(_ folder: URL, with style: URL) throws {
        FileTools.removeIfPresent(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in try FileManager.default.contentsOfDirectory(at: style, includingPropertiesForKeys: nil) {
            try FileTools.move(item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
    }
}
