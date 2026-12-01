import Foundation

/// What a build is called: on the receiver, in the .img header and on disk.
extension BuildRecipe {
    /// The map's series name: the device title.
    var seriesName: String { deviceTitle }

    /// What a receiver lists the map as: the title again.
    var familyName: String { headerDescription }

    /// Garmin's own limit on the description field in an `.img` header.
    static let headerDescriptionLimit = 50

    /// What goes into the `.img` header: the device title, the bold first line of the
    /// map's card. `productNameLimit` keeps it within `headerDescriptionLimit`.
    var headerDescription: String { deviceTitle }

    /// The name a map gets when none is given.
    static let defaultProductName = "kmap"

    /// The longest name a map may be given: with the month and the family id the title
    /// stays within `headerDescriptionLimit`.
    static let productNameLimit = 30

    /// The signs a map name may hold besides Latin letters, digits and spaces. None ends a
    /// quoted argument on a command line, or means anything in an mkgmap args file.
    static let productNameSigns = "-_.,'()&+!"

    static func isProductNameCharacter(_ c: Character) -> Bool {
        guard c.isASCII else { return false }
        return c.isLetter || c.isNumber || c == " " || productNameSigns.contains(c)
    }

    /// Whether `name` may name a map. Empty is the default. ASCII, as mkgmap writes the
    /// header in ASCII and a transliteration could run past the limit; a letter or a
    /// digit, so the file name is not empty.
    static func isProductName(_ name: String) -> Bool {
        if name.isEmpty { return true }
        return name.count <= productNameLimit
            && name.allSatisfy(isProductNameCharacter)
            && name.contains { $0.isLetter || $0.isNumber }
            && name == name.trimmingCharacters(in: .whitespaces)
    }

    /// Why `name` cannot name a map, nil where it can. The name is not repeated: it may be
    /// a page long, or hold characters a terminal acts on.
    static func productNameRefusal(_ name: String) -> String? {
        guard !isProductName(name) else { return nil }
        if name.count > productNameLimit {
            return "is \(name.count) characters long, the limit is \(productNameLimit)"
        }
        // 1 scalar: a character may carry thousands of combining marks.
        if let bad = name.unicodeScalars.first(where: { !$0.isASCII || !isProductNameCharacter(Character($0)) }) {
            return "holds \(String(format: "U+%04X", bad.value));"
                + " allowed are Latin letters, digits, spaces and \(spacedSigns)"
        }
        return "needs a letter or a digit"
    }

    /// `productNameSigns` with spaces between, for a message.
    static var spacedSigns: String { productNameSigns.map(String.init).joined(separator: " ") }

    /// `name` as a recipe stores it: trimmed, and the default as empty.
    static func storedProductName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed == defaultProductName ? "" : trimmed
    }

    var shownProductName: String { productName.isEmpty ? Self.defaultProductName : productName }

    /// The build month as a version reads: 2026.11.
    var releaseMonth: String { dateStamp.prefix(7).replacingOccurrences(of: "-", with: ".") }

    /// The bold line on the receiver: the name, the month and the family id, which tells
    /// 2 maps of 1 name apart. The regions are under Map Info.
    var deviceTitle: String { "\(shownProductName) \(releaseMonth) \(familyID)" }

    /// What the map is called: one region's name, or the set spelled out. Not translated,
    /// since the text is written into the map itself.
    var mapName: String { Self.spelledOut(regions.map(\.name), upTo: 3) }

    /// Up to `upTo` items spelled out; past that, the first `upTo` and a count.
    static func spelledOut(_ items: [String], upTo: Int) -> String {
        if items.count > upTo {
            return items.prefix(upTo).joined(separator: ", ") + " and \(items.count - upTo) more"
        }
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + " and \(items[items.count - 1])"
        }
    }

    /// The regions as the tiles' area name, the .gpi and the log say them: the region's
    /// id, or the first 2 ids and a count.
    var areaSlug: String {
        guard !extraRegions.isEmpty else { return FileTools.slugify(region.id) }
        let head = regions.prefix(2).map { FileTools.slugify($0.id) }.joined(separator: "+")
        return regions.count > 2 ? "\(head)+\(regions.count - 2)" : head
    }

    /// The map's folders' name: `areaSlug`, past 2 regions with a mark of every id, or 2
    /// sets sharing their first 2 would share a work folder and an output folder.
    var slug: String {
        guard regions.count > 2 else { return areaSlug }
        let mark = TypLibrary.fingerprint(Data(regions.map(\.id).joined(separator: "+").utf8)) & 0xFF_FFFF
        let hex = String(mark, radix: 16)
        return areaSlug + "-" + String(repeating: "0", count: max(0, 6 - hex.count)) + hex
    }

    /// Names for the groups of tiles the files are packed from. The naming belongs to
    /// `TilePacker`, which decides the grouping.
    func partNames(count: Int, axis: SplitAxis) -> [String] {
        TilePacker(mode: splitMode, axis: axis, slug: areaSlug).partNames(count: count)
    }

    /// The day this build started, as the output folder and Map Info say it.
    var dateStamp: String { Fmt.day(startedOn) }

    /// The version the desktop programs and a receiver list the map under: the build
    /// month the way Garmin's own products count it, 2609 shown as 26.09. A 16-bit field
    /// read in hundredths, so the century does not fit.
    var productVersion: Int {
        let stamp = dateStamp
        let year = Int(stamp.dropFirst(2).prefix(2)) ?? 0
        let month = Int(stamp.dropFirst(5).prefix(2)) ?? 0
        return year * 100 + month
    }

    /// `productVersion` as the programs show it.
    var productVersionLabel: String {
        String(format: "%d.%02d", productVersion / 100, productVersion % 100)
    }

    /// What every file of this map starts with: the name, the month and the family id.
    /// A build of the same map that month makes the same names, so on a card the newer
    /// file takes the place of the older; on disk each build has a folder of its own.
    private var fileStem: String { "\(productNameSlug)-\(releaseMonth)-\(familyID)" }

    /// The name as a file or a folder says it: 1 hyphen for every run of signs and spaces.
    var productNameSlug: String {
        FileTools.slugify(shownProductName).split { $0 == "-" || $0 == "_" }.joined(separator: "-")
    }

    /// A finished file, with its part of `total` if several.
    func fileName(ordinal: Int = 1, of total: Int = 1) -> String {
        "\(fileStem)\(total > 1 ? "-p\(ordinal)" : "").img"
    }

    /// The BaseCamp folder: named like a single card file, since it holds the whole map.
    var gmapName: String { "\(fileStem).gmap" }

    /// The longest Map Info line of regions; past it the rest are counted.
    static let regionsLineLimit = 80

    /// The regions under Map Info: every id, or as many as fit and a count of the rest.
    /// The first is always named.
    var regionsLine: String {
        let ids = regions.map(\.id)
        let head = ids.count == 1 ? "Region: " : "Regions: "
        for shown in stride(from: ids.count, to: 1, by: -1) {
            let rest = ids.count - shown
            let line = head + ids.prefix(shown).joined(separator: ", ") + (rest > 0 ? " +\(rest) more" : "")
            if line.count <= Self.regionsLineLimit { return line }
        }
        return head + (ids.first ?? "") + (ids.count > 1 ? " +\(ids.count - 1) more" : "")
    }

    /// The lines shown under Map Info, with the elevation sources the recipe names.
    var copyrightLines: [String] { copyrightLines(demSourcesUsed: []) }

    /// The lines shown under Map Info; mkgmap shows the first in BaseCamp only.
    /// Plain ASCII, no punctuation past a comma: Garmin's six-bit label alphabet drops a
    /// line from the first character it cannot hold. OSM attribution is licence-required.
    /// - Parameter used: the elevation sources the map's cells came from, best first;
    ///   empty names those of the recipe instead.
    func copyrightLines(demSourcesUsed used: [String]) -> [String] {
        let sources =
            used.isEmpty ? CopernicusDEM.canonicalSourceList(demSources).split(separator: ",").map(String.init) : used
        // kmap's own date rather than mkgmap's $LONGDATE$, which is written in the Java
        // locale and can contain characters the label alphabet does not hold.
        var lines = [
            "kmap \(Version.number), mkgmap $MKGMAP_VERSION$, built \(dateStamp)",
            "(c) OpenStreetMap contributors, ODbL",
            "Built by kmap \(Version.number), \(dateStamp)",
            regionsLine
        ]
        if contours || demLayer {
            lines.append(
                "Elevation: \(sources.joined(separator: " "))"
                    + (contours ? ", contours \(contourInterval) m" : "")
            )
        }
        // Elevation sources whose licence requires credit.
        if contours || demLayer {
            let listed = Set(sources)
            for source in DEMSources.all where listed.contains(source.sourceID) {
                for line in source.credits where !lines.contains(line) { lines.append(line) }
            }
        }
        // A borrowed look whose licence asks to be credited is credited here, where the
        // receiver shows it: the map is the product the licence speaks of.
        if let shipped = StyleCatalog.shippedPalette(id: style.id), !shipped.credit.isEmpty {
            lines.append(shipped.credit)
        }
        return lines
    }

    /// The dated folder each build writes into, named for what is in it.
    var outputFolderName: String {
        var parts: [String] = [dateStamp, slug]
        if !productName.isEmpty { parts.append(productNameSlug) }
        parts.append(FileTools.slugify(style.id.replacingOccurrences(of: ":", with: "-")))
        if contours { parts.append("\(contourInterval)m") }
        if demLayer { parts.append("dem") }
        return parts.joined(separator: "_")
    }

    /// The folder this build writes into where no earlier build has it; see
    /// `freeDestination`.
    var destinationDirectory: URL {
        outputDirectory.appendingPathComponent(outputFolderName, isDirectory: true)
    }

    /// A bound for a `taken` that never says no.
    private static let mostFolders = 10_000

    /// `destinationDirectory`, or where that is `taken` the first free of "-2", "-3":
    /// a build never writes into an earlier one's folder.
    func freeDestination(taken: (URL) -> Bool) -> URL {
        for copy in 1..<Self.mostFolders {
            let name = copy == 1 ? outputFolderName : "\(outputFolderName)-\(copy)"
            let folder = outputDirectory.appendingPathComponent(name, isDirectory: true)
            if !taken(folder) { return folder }
        }
        return destinationDirectory
    }

    /// The folder a build started now would write into. Free is absent or an empty folder,
    /// which a build that failed may leave.
    var freeDestinationOnDisk: URL { freeDestination { !Self.isFree($0) } }

    static func isFree(_ folder: URL) -> Bool { !FileTools.exists(folder) || FileTools.isEmptyFolder(folder) }

    /// Private scratch directory for this build, removed when it finishes.
    var workDirectory: URL {
        workRoot.appendingPathComponent(slug, isDirectory: true)
    }
}
