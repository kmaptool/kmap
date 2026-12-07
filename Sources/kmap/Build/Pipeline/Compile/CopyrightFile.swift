import Foundation

/// Written per build, as 2 of its lines are about it.
struct CopyrightFile: BuildStep {
    let context: BuildContext
    let relief: Relief

    func write() -> URL? {
        let url = workDirectory.appendingPathComponent("copyright.txt")
        let used = recipe.contours || recipe.demLayer ? relief.store.sourcesUsed() : []
        let text = recipe.copyrightLines(demSourcesUsed: used).joined(separator: "\n") + "\n"
        guard (try? FileTools.write(text, to: url)) != nil else {
            log.warn("could not write the attribution file — the map will carry mkgmap's own")
            return nil
        }
        return url
    }
}
