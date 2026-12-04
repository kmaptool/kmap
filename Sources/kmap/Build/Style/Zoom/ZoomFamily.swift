import Foundation

/// Features that appear together on the zoom ladder, and their tags.
struct ZoomFamily: Identifiable, Equatable {
    /// A rule of 2 families goes to the first, so the narrower come first.
    static let all: [ZoomFamily] = [
        ZoomFamily(
            id: "contours",
            nameKey: "Contour lines",
            noteKey: "the elevation lines and their labels",
            files: ["inc/contour_lines"],
            tags: [],
            wholeFile: true
        ),
        // Before roads, which are `highway=*`.
        ZoomFamily(
            id: "trails",
            nameKey: "Trails and tracks",
            noteKey: "paths, tracks, footways, steps, via ferrata — what you walk",
            files: ["lines"],
            tags: [
                "highway=path", "highway=track", "highway=footway",
                "highway=bridleway", "highway=cycleway", "highway=steps",
                "highway=via_ferrata", "highway=byway", "highway=unsurfaced"
            ]
        ),
        ZoomFamily(
            id: "roads",
            nameKey: "Roads",
            noteKey: "everything a vehicle drives on, link roads and slip roads too",
            files: ["lines", "polygons"],
            tags: ["highway=*"]
        ),
        ZoomFamily(
            id: "railways",
            nameKey: "Rail and cableways",
            noteKey: "rail, tram, funicular and the aerialways",
            files: ["lines", "polygons"],
            tags: ["railway=*", "aerialway=*"]
        ),
        ZoomFamily(
            id: "water",
            nameKey: "Water",
            noteKey: "rivers, lakes, wetland, the coast and the sea",
            files: ["lines", "polygons"],
            tags: [
                "waterway=*", "dock=*", "natural=water", "natural=wetland",
                "natural=marsh", "natural=mud", "natural=bay", "natural=beach",
                "natural=sand", "natural=coastline",
                "natural=spring", "natural=waterfall"
            ]
        ),
        ZoomFamily(
            id: "woodland",
            nameKey: "Woodland",
            noteKey: "forest, wood and scrub — the fills that cover the most ground",
            files: ["polygons"],
            tags: ["landuse=forest", "landuse=wood", "natural=wood", "natural=scrub"]
        ),
        ZoomFamily(
            id: "terrain",
            nameKey: "Open ground",
            noteKey: "cliffs, scree, bare rock, grassland, glacier, valleys, cutlines",
            files: ["lines", "polygons"],
            tags: [
                "natural=cliff", "natural=scree", "natural=shingle",
                "natural=bare_rock", "natural=rock", "natural=stone",
                "natural=grassland", "natural=heath", "natural=tundra",
                "natural=glacier", "natural=valley",
                "natural=fell", "man_made=cutline", "kmap:fell_edge=*"
            ]
        ),
        ZoomFamily(
            id: "protected",
            nameKey: "Protected land",
            noteKey: "reserves, national parks and their outlines",
            files: ["lines", "polygons"],
            tags: [
                "boundary=protected_area", "boundary=national_park",
                "leisure=nature_reserve"
            ]
        ),
        ZoomFamily(
            id: "military",
            nameKey: "Military land",
            noteKey: "ranges, danger areas, barracks and airfields — worth seeing early",
            files: ["lines", "polygons"],
            tags: ["military=*", "landuse=military", "kmap:mil_edge=*"]
        ),
        ZoomFamily(
            id: "places",
            nameKey: "Settlements",
            noteKey: "villages, suburbs, squares and named islands, as ground",
            files: ["polygons"],
            tags: ["place=*"]
        ),
        ZoomFamily(
            id: "buildings",
            nameKey: "Buildings",
            noteKey: "building outlines, which are many and small",
            files: ["polygons", "lines"],
            tags: ["building=*"]
        ),
        ZoomFamily(
            id: "barriers",
            nameKey: "Barriers",
            noteKey: "fences, walls, gates and hedges — what stops you",
            files: ["lines"],
            tags: ["barrier=*"]
        ),
        ZoomFamily(
            id: "power",
            nameKey: "Power lines",
            noteKey: "transmission lines and their pylons: landmarks in open country",
            files: ["lines", "polygons"],
            tags: ["power=*"]
        ),
        ZoomFamily(
            id: "aviation",
            nameKey: "Aviation",
            noteKey: "runways, taxiways, aprons and airfield ground",
            files: ["lines", "polygons"],
            tags: ["aeroway=*"]
        ),
        ZoomFamily(
            id: "boundaries",
            nameKey: "Boundaries",
            noteKey: "administrative borders, which the device also draws itself",
            files: ["lines", "polygons"],
            tags: ["boundary=*"]
        ),
        ZoomFamily(
            id: "parking",
            nameKey: "Parking",
            noteKey: "car parks and their ground, as an area rather than a POI",
            files: ["lines", "polygons"],
            tags: ["amenity=parking", "amenity=parking_space", "parking=*"]
        ),
        ZoomFamily(
            id: "sport",
            nameKey: "Sport and leisure",
            noteKey: "pitches, tracks, playgrounds, parks and gardens",
            files: ["lines", "polygons"],
            tags: ["leisure=*", "sport=*"]
        ),
        // Before the family of the whole file.
        ZoomFamily(
            id: "placenames",
            nameKey: "Place names",
            noteKey: "the labels of cities, towns and villages",
            files: ["points"],
            tags: ["place=*"]
        ),
        ZoomFamily(
            id: "pois",
            nameKey: "POIs",
            noteKey: "every point icon — shops, springs, peaks, bus stops",
            files: ["points"],
            tags: [],
            wholeFile: true
        ),
        // Whatever the others left.
        ZoomFamily(
            id: "landuse",
            nameKey: "Land use",
            noteKey: "farmland, industry, housing, shops, tourism — whatever is left",
            files: ["lines", "polygons"],
            tags: [
                "landuse=*", "amenity=*", "man_made=*", "shop=*", "tourism=*",
                "historic=*", "route=*", "junction=*", "natural=*"
            ]
        )
    ]

    /// Rules no family owns.
    static let groundLayers = ["natural=land", "natural=sea"]

    let id: String
    let nameKey: String
    let noteKey: String
    let files: [String]
    /// `key=value`, or `key=*`.
    let tags: [String]
    /// Takes every typed rule in `files`, tags unread.
    var wholeFile: Bool = false

    var name: String { t(nameKey) }
    var note: String { t(noteKey) }

    /// - Parameter condition: all before the `[` of the type.
    func claims(_ condition: String, in file: String) -> Bool {
        guard files.contains(file) else { return false }
        if wholeFile { return true }
        // They lie under everything: a device shows black where they are missing.
        if Self.groundLayers.contains(where: { Self.names(exact: $0, in: condition) }) { return false }
        return tags.contains { tag in
            if tag.hasSuffix("=*") {
                return ZoomFamily.names(key: String(tag.dropLast(2)), in: condition)
            }
            return ZoomFamily.names(exact: tag, in: condition)
        }
    }

    private static func names(key: String, in condition: String) -> Bool {
        found(key + "=", in: condition, checkAfter: false)
    }

    private static func names(exact tag: String, in condition: String) -> Bool {
        found(tag, in: condition, checkAfter: true)
    }

    /// A whole token. After `key=` a value is expected, so the end is not checked.
    private static func found(
        _ needle: String,
        in condition: String,
        checkAfter: Bool
    ) -> Bool {
        var from = condition.startIndex
        while let hit = condition.range(of: needle, range: from..<condition.endIndex) {
            let before: Character? =
                hit.lowerBound == condition.startIndex
                ? nil : condition[condition.index(before: hit.lowerBound)]
            let after: Character? =
                hit.upperBound == condition.endIndex
                ? nil : condition[hit.upperBound]
            if !isWordCharacter(before), !checkAfter || !isWordCharacter(after) { return true }
            from = hit.upperBound
        }
        return false
    }

    private static func isWordCharacter(_ c: Character?) -> Bool {
        guard let c else { return false }
        return c.isLetter || c.isNumber || c == "_" || c == ":" || c == "="
    }
}
