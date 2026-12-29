import Foundation

struct DEMCellStaging: BuildStep {
    let context: BuildContext
    let relief: Relief

    /// Links or copies of the cells inside the outlines, as mkgmap shades all that it gets. A
    /// burned copy goes before its original.
    func stage() -> [URL] {
        guard !relief.store.searchPaths().isEmpty else { return nothingFound() }
        let staged = workDirectory.appendingPathComponent("dem-cells", isDirectory: true)
        FileTools.removeIfPresent(staged)
        Folders.ensure(staged)
        var linked = 0
        var lost: [String] = []
        for cell in relief.ground.cells {
            guard let found = relief.store.folder(of: cell) else { continue }
            let name = cell.tileName
            let source = found.appendingPathComponent(name)
            let link = staged.appendingPathComponent(name)
            // Links fail on Windows without the privilege, and on a network drive. An empty --dem
            // path gives flat relief.
            if (try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)) != nil,
                Self.reads(link)
            {
                linked += 1
                continue
            }
            FileTools.removeIfPresent(link)
            if (try? FileTools.copy(source, to: link)) != nil {
                linked += 1
            } else {
                // A short cell would be read at another resolution.
                FileTools.removeIfPresent(link)
                lost.append(name)
            }
        }
        if !lost.isEmpty {
            log.warn(
                "\(lost.count) elevation cell(s) could not be staged, so their relief is flat: \(lost.joined(separator: ", "))"
            )
        }
        guard linked > 0 else { return nothingFound() }
        return [staged]
    }

    private func nothingFound() -> [URL] {
        log.warn("DEM layer requested but no .hgt files were found — skipping it")
        return []
    }

    private static func reads(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        try? handle.close()
        return true
    }
}
