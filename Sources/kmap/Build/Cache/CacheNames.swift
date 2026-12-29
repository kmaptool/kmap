import Foundation

/// Which names in a cache are those of kmap.
enum CacheNames {
    /// The ending of a GeoTIFF under way.
    static let assembling = "assembling"

    private static let extractEnding = ".osm.pbf"

    /// Also parts of downloads, layouts, marks, unpacked archives and copies set aside.
    static func isOwn(_ name: String, in kind: CacheFolderKind) -> Bool {
        let name = SideNames.original(ofAside: name) ?? name
        switch kind {
        case .elevationTop:
            let indexes = ViewfinderDEM.allCases.map(\.indexFile.lastPathComponent)
            return indexes.contains(name) || (name.hasPrefix("hgtIndex_") && name.hasSuffix(".txt"))
        case .source, .viewfinder:
            if kind == .viewfinder && ViewfinderStaging.isOwnName(name) { return true }
            let name = ElevationPart.whole(name) ?? name
            if name == HGTSeamRecord.fileName { return true }
            guard let rest = afterCell(name) else { return false }
            if rest == ".hgt" || rest == ".tif" { return true }
            return rest.hasPrefix(".") && (rest.hasSuffix(".sea") || rest.hasSuffix(".out"))
        case .tifs:
            guard let rest = afterCell(name) else { return false }
            return rest == ".tif" || isDownload(rest, of: "." + assembling)
        case .chunks:
            return GEDTM30Chunks.isName(name)
        case .extracts:
            guard !name.hasPrefix("."), let at = name.range(of: extractEnding), at.lowerBound > name.startIndex else {
                return false
            }
            let rest = name[at.upperBound...]
            guard rest.isEmpty || rest.hasPrefix(".") else { return false }
            return rest.split(separator: ".", omittingEmptySubsequences: false).dropFirst().allSatisfy {
                ["stamp", "layout", "joined", "suspect", "new"].contains($0) || isPart($0)
            }
        }
    }

    /// What follows a cell name, `N54E019`, as kmap writes it; nil where none leads.
    private static func afterCell(_ name: String) -> Substring? {
        guard let cell = DegreeCell(file: name), name.hasPrefix(cell.name) else { return nil }
        let rest = name.dropFirst(DegreeCell.nameLength)
        return rest.isEmpty ? nil : rest
    }

    /// `<suffix>`, or a download of it under way.
    private static func isDownload(_ rest: Substring, of suffix: String) -> Bool {
        rest.hasPrefix(suffix) && PartFiles.isDownloadTail(rest.dropFirst(suffix.count))
    }

    private static func isPart(_ text: Substring) -> Bool {
        text.hasPrefix("part") && PartFiles.isDownloadTail("." + text)
    }

    /// The extract of a name that a person's file may have too. Nil for a name that only kmap
    /// gives.
    static func extract(ofPlain name: String) -> String? {
        let marks = name.range(of: extractEnding).map { name[$0.upperBound...].split(separator: ".") } ?? []
        guard marks.count < 2, marks.allSatisfy({ $0 == "new" || isPart($0) }) else { return nil }
        return marks.first.map { String(name.dropLast($0.count + 1)) } ?? name
    }
}
