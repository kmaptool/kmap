import Foundation

/// Writes a Garmin Custom POI file (`.gpi`) of the objects with a description, which a map has no
/// field for.
struct MakeGPI {
    /// The extract of each region of the map.
    var sources: [URL]
    var destination: URL
    var codePage = CodePage.cyrillic
    var category = "kmap"
    /// Of the descriptions and the names of kinds.
    var language = "ru"
    /// The name tags, the first one first.
    var nameOrder = ["name:ru", "name"]
    var showsOnMap = false
    var hidden = HiddenTags()
    /// True ends the run before anything is written.
    var shouldStop: () -> Bool = { false }

    /// The date of the newest extract, or `SOURCE_DATE_EPOCH`, so that the same extracts give the
    /// same bytes.
    static func dataDate(
        of sources: [URL],
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Date {
        if let epoch = environment["SOURCE_DATE_EPOCH"].flatMap(TimeInterval.init) {
            return Date(timeIntervalSince1970: epoch)
        }
        return sources.compactMap { FileTools.modified(of: $0) }.max() ?? Date()
    }

    func run() throws -> GPIReport {
        // Before the extract is read, which can take minutes.
        guard CodePage.hasTable(codePage) else { throw GPITrouble.unknownCodePage("cp\(codePage)") }
        let rules = PlaceRules(language: language, nameOrder: nameOrder, codePage: codePage, hidden: hidden)
        var scan = GPIScan(rules: rules)
        var wayBlocks: [WayBlocks] = []
        for source in sources {
            var blocks = WayBlocks(), file = GPIScan(rules: rules)
            try PBFReader(url: source, shouldStop: shouldStop).readNumbered(make: { GPIScan(rules: rules) }) {
                part,
                blob in
                blocks.add(part.wayIDs, of: blob)
                file.absorb(part)
                part.clear()
            }
            wayBlocks.append(blocks)
            file.keepLastCopies()
            scan.absorb(file)
        }
        let found = try PlaceFinder(scan: scan, urls: sources, wayBlocks: wayBlocks, shouldStop: shouldStop).places()
        let places = DescribedPlace.unique(found)
        guard !places.isEmpty else { throw GPITrouble.nothingToWrite }
        if shouldStop() { throw CancellationError() }
        try FileTools.write(file(of: places).data, to: destination)
        let fromNodes = places.count { $0.id.isNode }
        return GPIReport(
            fromNodes: fromNodes,
            fromAreas: places.count - fromNodes,
            uninformative: scan.uninformative,
            hidden: scan.hidden,
            bytes: Int(FileTools.size(of: destination))
        )
    }

    private func file(of places: [DescribedPlace]) -> GPIFile {
        let text = GPIText(codePage: codePage)
        return GPIFile(
            points: places.map {
                GPIPoint(
                    lat: $0.lat,
                    lon: $0.lon,
                    name: text.bytes(of: $0.text.name),
                    description: text.bytes(of: $0.text.description)
                )
            },
            category: text.bytes(of: category),
            codePage: codePage,
            name: destination.lastPathComponent,
            icon: showsOnMap ? .dot : nil,
            madeAt: Self.dataDate(of: sources)
        )
    }
}
