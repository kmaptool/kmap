import Foundation

/// Whose each id is where 2 names make 1, so a file added later does not take a saved one.
enum StyleIDOwners {
    static var file: URL { Paths.root.appendingPathComponent("style-ids.json") }

    static func key(of style: MapStyle) -> String {
        if case .importedTYP(let url) = style.origin { return url.lastPathComponent }
        if case .customDirectory(let url) = style.origin { return url.lastPathComponent }
        return style.id
    }

    static func load() -> [String: String] {
        guard let data = try? Data(contentsOf: file),
            let owners = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return owners
    }

    /// Written only when that changed.
    static func remember(_ styles: [MapStyle], was: [String: String]) {
        var owners: [String: String] = [:]
        for style in styles where style.origin != .builtin { owners[style.id] = key(of: style) }
        guard owners != was, let data = try? JSONEncoder().encode(owners) else { return }
        try? FileTools.write(data, to: file)
    }
}
