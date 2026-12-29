import Foundation

struct DEMOptions {
    /// In map units, for the far zooms; smaller is finer and slower. Goes with the bands of
    /// `DEMSpacing`.
    static let overviewDistance = 424192

    let recipe: BuildRecipe

    let relief: Relief

    /// Relative: mkgmap splits the value on commas, and a work folder may have one.
    static func cells(_ cells: [URL], runIn cwd: URL) -> String {
        "--dem=" + cells.map { relativePath(of: $0, from: cwd) }.joined(separator: ",")
    }

    func all(_ cells: [URL], runIn outputDir: URL) -> [String] {
        var options = [
            Self.cells(cells, runIn: outputDir),
            "--dem-dists=" + DEMSpacing.list(for: recipe.levels, oneArcSecond: relief.store.isOneArcSecond),
            "--dem-interpolation=auto"
        ]
        if FileTools.exists(relief.outline.file) { options.append("--dem-poly=\(relief.outline.file.nativePath)") }
        return options
    }

    private static func relativePath(of url: URL, from base: URL) -> String {
        let to = url.standardizedFileURL.pathComponents
        let from = base.standardizedFileURL.pathComponents
        let shared = zip(to, from).prefix { $0 == $1 }.count
        // 2 Windows drives share only that.
        guard shared > 1 else { return url.path }
        let steps = Array(repeating: "..", count: from.count - shared) + to.dropFirst(shared)
        return steps.isEmpty ? "." : steps.joined(separator: "/")
    }
}
