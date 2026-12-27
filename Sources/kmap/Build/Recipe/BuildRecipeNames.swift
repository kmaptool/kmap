import Foundation

extension BuildRecipe {
    /// Garmin's limit for the description in an `.img` header.
    static let headerDescriptionLimit = 50

    static let defaultProductName = "kmap"

    /// With the month and the family id the title stays within `headerDescriptionLimit`.
    static let productNameLimit = 30

    /// Besides Latin letters, digits and spaces. None means anything on a command line or in an
    /// mkgmap args file.
    static let productNameSigns = "-_.,'()&+!"

    static let regionsLineLimit = 80

    private static let mostFolders = 10_000

    var seriesName: String { deviceTitle }

    var familyName: String { headerDescription }

    /// What goes into the `.img` header: the device title, the bold first line of the
    /// map's card. `productNameLimit` keeps it within `headerDescriptionLimit`.
    var headerDescription: String { deviceTitle }

    static var spacedSigns: String { productNameSigns.map(String.init).joined(separator: " ") }

    var shownProductName: String { productName.isEmpty ? Self.defaultProductName : productName }

    var releaseMonth: String { dateStamp.prefix(7).replacingOccurrences(of: "-", with: ".") }

    /// The family id tells 2 maps of 1 name apart.
    var deviceTitle: String { "\(shownProductName) \(releaseMonth) \(familyID)" }

    /// Not translated, as it is written into the map.
    var mapName: String { Self.spelledOut(regions.map(\.name), upTo: 3) }

    /// The id of the region, or the first 2 and a count.
    var areaSlug: String {
        guard !extraRegions.isEmpty else { return FileTools.slugify(region.id) }
        let head = regions.prefix(2).map { FileTools.slugify($0.id) }.joined(separator: "+")
        return regions.count > 2 ? "\(head)+\(regions.count - 2)" : head
    }

    /// Past 2 regions with a mark of every id, or 2 sets with the same first 2 would share
    /// folders.
    var slug: String {
        guard regions.count > 2 else { return areaSlug }
        let mark = TypLibrary.fingerprint(Data(regions.map(\.id).joined(separator: "+").utf8)) & 0xFF_FFFF
        let hex = String(mark, radix: 16)
        return areaSlug + "-" + String(repeating: "0", count: max(0, 6 - hex.count)) + hex
    }

    var dateStamp: String { Fmt.day(startedOn) }

    /// The build month as Garmin counts it, 2609 for 26.09. A 16-bit field in hundredths, so the
    /// century does not fit.
    var productVersion: Int {
        let stamp = dateStamp
        let year = Int(stamp.dropFirst(2).prefix(2)) ?? 0
        let month = Int(stamp.dropFirst(5).prefix(2)) ?? 0
        return year * 100 + month
    }

    var productVersionLabel: String {
        String(format: "%d.%02d", productVersion / 100, productVersion % 100)
    }

    /// The next build of the month has the same name, so on a card it takes the older one's place.
    private var fileStem: String { "\(productNameSlug)-\(releaseMonth)-\(familyID)" }

    /// 1 hyphen for every run of signs and spaces.
    var productNameSlug: String {
        FileTools.slugify(shownProductName).split { $0 == "-" || $0 == "_" }.joined(separator: "-")
    }

    var gmapName: String { "\(fileStem).gmap" }

    /// Every id, or as many as fit and a count. The first is always named.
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

    var copyrightLines: [String] { copyrightLines(demSourcesUsed: []) }

    var outputFolderName: String {
        var parts: [String] = [dateStamp, slug]
        if !productName.isEmpty { parts.append(productNameSlug) }
        parts.append(FileTools.slugify(style.id.replacingOccurrences(of: ":", with: "-")))
        if contours { parts.append("\(contourInterval)m") }
        if demLayer { parts.append("dem") }
        return parts.joined(separator: "_")
    }

    var destinationDirectory: URL {
        outputDirectory.appendingPathComponent(outputFolderName, isDirectory: true)
    }

    /// Free is absent or empty, as a failed build may leave it.
    var freeDestinationOnDisk: URL { freeDestination { !Self.isFree($0) } }

    var workDirectory: URL {
        workRoot.appendingPathComponent(slug, isDirectory: true)
    }

    static func isProductNameCharacter(_ c: Character) -> Bool {
        guard c.isASCII else { return false }
        return c.isLetter || c.isNumber || c == " " || productNameSigns.contains(c)
    }

    /// Empty is the default. ASCII, as the header is; a letter or a digit, so the file has a name.
    static func isProductName(_ name: String) -> Bool {
        if name.isEmpty { return true }
        return name.count <= productNameLimit
            && name.allSatisfy(isProductNameCharacter)
            && name.contains { $0.isLetter || $0.isNumber }
            && name == name.trimmingCharacters(in: .whitespaces)
    }

    /// The name is not repeated: it may be a page long, or hold what a terminal acts on.
    static func productNameRefusal(_ name: String) -> String? {
        guard !isProductName(name) else { return nil }
        if name.count > productNameLimit {
            return "is \(name.count) characters long, the limit is \(productNameLimit)"
        }
        // 1 scalar: a character may have thousands of combining marks.
        if let bad = name.unicodeScalars.first(where: { !$0.isASCII || !isProductNameCharacter(Character($0)) }) {
            return "holds \(String(format: "U+%04X", bad.value));"
                + " allowed are Latin letters, digits, spaces and \(spacedSigns)"
        }
        return "needs a letter or a digit"
    }

    static func storedProductName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed == defaultProductName ? "" : trimmed
    }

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

    /// `TilePacker` decides the groups and their names.
    func partNames(count: Int, axis: SplitAxis) -> [String] {
        TilePacker(mode: splitMode, axis: axis, slug: areaSlug).partNames(count: count)
    }

    func fileName(ordinal: Int = 1, of total: Int = 1) -> String {
        "\(fileStem)\(total > 1 ? "-p\(ordinal)" : "").img"
    }

    /// Under Map Info; only BaseCamp shows the first line. Plain ASCII: a label is cut at the first
    /// character outside its 6-bit alphabet. OSM requires the credit.
    /// - Parameter used: the sources the cells came from, best first; empty names those of the
    /// recipe.
    func copyrightLines(demSourcesUsed used: [String]) -> [String] {
        let sources = used.isEmpty ? DEMSourceList(demSources).ids : used
        // $LONGDATE$ of mkgmap is written in the Java locale, which may not fit the label
        // alphabet.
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
        if contours || demLayer {
            let listed = Set(sources)
            for source in DEMSources.all where listed.contains(source.sourceID) {
                for line in source.credits where !lines.contains(line) { lines.append(line) }
            }
        }
        // The licence of a borrowed look speaks of the map, so the credit is in it.
        if let shipped = ShippedPalette.with(id: style.id), !shipped.credit.isEmpty {
            lines.append(shipped.credit)
        }
        return lines
    }

    /// The first free of "-2", "-3" where the folder is `taken`: no build writes into an earlier
    /// one's.
    func freeDestination(taken: (URL) -> Bool) -> URL {
        for copy in 1..<Self.mostFolders {
            let name = copy == 1 ? outputFolderName : "\(outputFolderName)-\(copy)"
            let folder = outputDirectory.appendingPathComponent(name, isDirectory: true)
            if !taken(folder) { return folder }
        }
        return destinationDirectory
    }

    static func isFree(_ folder: URL) -> Bool { !FileTools.exists(folder) || FileTools.isEmptyFolder(folder) }

    /// Whether `outputFolderName` may be the name.
    static func isOutputFolderName(_ name: String) -> Bool { name.starts(with: #/\d{4}-\d{2}-\d{2}_./#) }
}
