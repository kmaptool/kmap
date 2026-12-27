import Foundation

enum KmapsWork {
    /// So it can be swept, inside a folder the user chose too.
    static let marker = ".kmap-work"
    static let keptMarker = ".kmap-kept"

    private static let workEntries: Set<String> = [
        "build", "tiles", "style", "typ", "contours", "dem-cells", "hgt-peaks", "extracts", "elevation-clip.poly",
        "dem-clip.poly", "copyright.txt", "mkgmap-logging.properties", marker, keptMarker
    ]

    private static let browserLeftovers: Set<String> = [".DS_Store", "Thumbs.db", "desktop.ini"]

    /// Marked, empty, or holding only what kmap puts there and something only kmap makes.
    static func isKmaps(_ folder: URL) -> Bool {
        guard FileTools.isDirectoryItself(folder) else { return false }
        if FileTools.exists(folder.appendingPathComponent(marker)) { return true }
        guard let all = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return false }
        let names = all.filter { !browserLeftovers.contains($0) && !$0.hasPrefix("._") }
        func annotated(_ name: String) -> Bool { name.hasPrefix("annotated") && name.hasSuffix(".osm.pbf") }
        guard names.allSatisfy({ workEntries.contains($0) || annotated($0) }) else { return false }
        let contours =
            (try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("contours").path)) ?? []
        let made =
            [
                "elevation-clip.poly", "tiles/areas.list", "tiles/template.args", "build/tiles/tiles.args"
            ].contains { FileTools.exists(folder.appendingPathComponent($0)) }
            || contours.contains(where: { isKmapsContour($0) || isKmapsContourPart($0) })
        return names.isEmpty || made || names.contains(where: annotated)
    }

    /// Whether the root is `own`, and not a link of the user's to another folder.
    static func isOwnRoot(_ root: URL, own: URL = Paths.work) -> Bool {
        FileTools.isDirectoryItself(own) && PathResolution.comparable(root) == PathResolution.comparable(own)
    }

    private static func isKmapsContour(_ name: String) -> Bool {
        guard name.hasPrefix("contour"), name.hasSuffix(".osm.pbf") else { return false }
        let number = name.dropFirst("contour".count).dropLast(".osm.pbf".count)
        return number.count >= 4 && number.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func isKmapsContourPart(_ name: String) -> Bool {
        guard name.hasSuffix(".partial"), let pbf = name.range(of: ".osm.pbf.") else { return false }
        return isKmapsContour(String(name[..<pbf.upperBound].dropLast()))
    }
}
