import Foundation

/// The folder of 1 build in the output folder.
struct OutputFolder {
    private static let mostCopies = 10_000

    let name: String
    private let parent: URL

    init(_ recipe: BuildRecipe) {
        var parts = [recipe.dateStamp, recipe.slug]
        if !recipe.productName.isEmpty { parts.append(recipe.names.productSlug) }
        parts.append(Slug.of(recipe.style.id.replacingOccurrences(of: ":", with: "-")))
        if recipe.contours { parts.append("\(recipe.contourInterval)m") }
        if recipe.demLayer { parts.append("dem") }
        name = parts.joined(separator: "_")
        parent = recipe.outputDirectory
    }

    var url: URL { folder(name) }

    /// Absent or empty, as a failed build may leave it.
    static func isFree(_ folder: URL) -> Bool { !FileTools.exists(folder) || Folders.isEmpty(folder) }

    /// Whether `name` may be the name of such a folder.
    static func isName(_ name: String) -> Bool { name.starts(with: #/\d{4}-\d{2}-\d{2}_./#) }

    /// The first free of "-2", "-3" where the folder is taken: no build writes into an earlier one's.
    func free(isFree: (URL) -> Bool = Self.isFree) -> URL {
        (1..<Self.mostCopies).lazy.map { $0 == 1 ? url : folder("\(name)-\($0)") }.first(where: isFree) ?? url
    }

    private func folder(_ name: String) -> URL { parent.appendingPathComponent(name, isDirectory: true) }
}
