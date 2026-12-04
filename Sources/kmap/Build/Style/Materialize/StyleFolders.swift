import Foundation

/// kmap's folders beside a person's styles. All but the finished rule sets are hidden, so the
/// style list does not offer them.
enum StyleFolders {
    /// What the rule set was made of.
    static let marker = "kmap-version"

    private static let recoveredPrefix = "recovered-"

    static var base: URL { Paths.styles.appendingPathComponent("kmap-base", isDirectory: true) }

    static func recovered(for typ: URL) -> URL {
        let name = FileTools.slugify(typ.deletingPathExtension().lastPathComponent)
        return Paths.styles.appendingPathComponent(recoveredPrefix + name, isDirectory: true)
    }

    static func isRecovered(_ folder: URL) -> Bool { folder.lastPathComponent.hasPrefix(recoveredPrefix) }

    static func staging(for what: String) -> URL { hidden("\(what)-build-") }

    static func unpacking() -> URL { hidden("unpack-") }

    /// A swap keeps the old rule set there.
    static func swappedOut(_ folder: URL) -> URL {
        folder.deletingLastPathComponent().appendingPathComponent(".\(folder.lastPathComponent).old", isDirectory: true)
    }

    /// Nil for any other name.
    static func original(ofSwappedOut folder: URL) -> URL? {
        let name = folder.lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".old") else { return nil }
        let original = folder.deletingLastPathComponent()
            .appendingPathComponent(String(name.dropFirst().dropLast(".old".count)))
        return original.lastPathComponent == base.lastPathComponent || isRecovered(original) ? original : nil
    }

    static func isTemporary(_ name: String) -> Bool {
        (name.hasPrefix(".") && name.contains("-build-")) || name.hasPrefix(".unpack-") || isOldUnpacking(name)
            || name.hasPrefix(".hideable-")
    }

    /// A `recovered-` folder is kmap's only with its marker. By the dot too, as Windows does not hide
    /// by it.
    static func isKmaps(_ folder: URL) -> Bool {
        let name = folder.lastPathComponent
        return name == base.lastPathComponent || name.hasPrefix(".") || isOldUnpacking(name)
            || (isRecovered(folder) && FileTools.exists(folder.appendingPathComponent(marker)))
    }

    private static func isOldUnpacking(_ name: String) -> Bool {
        guard name.hasPrefix("unpack-") else { return false }
        let tail = name.dropFirst("unpack-".count)
        return tail.count == 8 && tail.allSatisfy(\.isHexDigit)
    }

    private static func hidden(_ prefix: String) -> URL {
        Paths.ensure(Paths.styles)
        return Paths.styles.appendingPathComponent(".\(prefix)\(UUID().uuidString.prefix(8))", isDirectory: true)
    }
}
