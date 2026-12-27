import Foundation

struct BuildRecipe {
    /// GLO-90 fills the few cells GLO-30 does not have.
    static let recommendedDEMSources = "copernicus1,copernicus3"

    /// In metres.
    static let defaultHealRadius: Double = 5.0

    /// 2 maps with 1 family id are 1 product to a device, which shows 1 of them.
    static let defaultFamilyID = 6300
    /// A tile id is the family id and 4 digits, and mkgmap takes 8 digits exactly.
    static let familyIDRange = 1000...9999
    /// mkgmap's own default, which a map of another tool may have.
    static let reservedFamilyIDs: Set<Int> = [6324]

    /// A further id would be of the next family.
    static let mostTiles = 9999

    var region: Region
    /// 1 set of tiles, so routes cross between them.
    var extraRegions: [Region] = []

    var style: MapStyle

    var contours: Bool = true
    var contourInterval: Int = 10

    /// For relief and the elevation profile.
    var demLayer: Bool = true
    /// The cell under a summit reads below it. See `BurnPeaks`.
    var fixSummits: Bool = true

    var demSources: String = BuildRecipe.recommendedDEMSources

    var routable: Bool = true
    var searchIndex: Bool = true
    var houseNumbers: Bool = true
    var generateSea: Bool = true

    /// The alphabet of the map. 1252 is Latin, 1251 Cyrillic. Overrides that of the TYP.
    var codePage: Int = CodePage.westernEuropean

    var levels: LevelsProfile = .smooth

    /// Empty is mkgmap's own: `name`.
    var nameTagList: String = ""

    var descriptions: DescriptionCarrier = .off

    /// For the rungs of `levels`.
    var zoomPlan: ZoomPlan = .asMeasured

    /// A `.gpi` is the only Garmin format with a description.
    var customPOIs: Bool = false

    /// Any word of a street finds it, at the cost of a larger index.
    var splitNameIndex: Bool = true

    /// Only where a route gains by it, and never across a barrier. Off by default, as it changes
    /// the data.
    var healRoadEnds: Bool = false

    var healRadius: Double = BuildRecipe.defaultHealRadius

    /// Ids of `HideableFeatures.all`.
    var hidden: Set<String> = []

    var familyID: Int = BuildRecipe.defaultFamilyID

    /// Empty is "kmap".
    var productName: String = ""

    var splitMode: SplitMode = .fitCard
    var format: OutputFormat = .img
    /// For `.perCountry`. Filled where the region tree is at hand.
    var countryOf: [String: String] = [:]
    /// Each build has a folder of its own in it.
    var outputDirectory: URL
    /// Wiped after the build unless `keepWorkFiles` is set.
    var workRoot: URL = Paths.work
    /// So the name of the folder does not change during a build.
    var startedOn: Date = Date()
    var maxNodesPerTile: Int = 3_500_000

    /// See `TypEdit.Theme`.
    var theme: TypEdit.Theme = .all

    /// How far past its frame a tile may paint, in map units. Only with the seam patch; see
    /// `TileOverlap`.
    var shapeOverlap: Int = Int(TileOverlap.shape)
    var landOverlap: Int = Int(TileOverlap.land)

    var heapGB: Int = 8
    var downloadConnections: Int = 4

    var regions: [Region] { [region] + extraRegions }

    /// House numbers are found through address search alone.
    var writesHouseNumbers: Bool { searchIndex && houseNumbers }

    /// With a Cyrillic code page, and labels not asked for in English.
    var speaksRussian: Bool {
        codePage == CodePage.cyrillic && nameTagList != LabelLanguage.english.tagList
    }

    /// mkgmap writes `?` for what the page does not hold, so a 1251 build takes Cyrillic names
    /// first.
    var effectiveNameTagList: String {
        if !nameTagList.isEmpty { return nameTagList }
        return codePage == 1251 ? "name:ru,name,int_name,name:en" : ""
    }

    /// The name tags for mkgmap, the first one first.
    var nameOrder: [String] {
        let list = effectiveNameTagList
        return list.isEmpty ? ["name"] : list.split(separator: ",").map(String.init)
    }

    /// What a barrier stands on is no OSM tag, so the extract is annotated first.
    var needsBarrierContext: Bool {
        hidden.contains { $0.hasPrefix("barriers-") }
    }

    /// `familyID x 10000 + n`, as Garmin's own.
    var mapIDBase: Int { familyID * 10000 + 1 }

    /// The slot before the first tile. A number, as mkgmap names the overview file by it.
    var overviewMapID: Int { familyID * 10000 }

    /// All regions together.
    var coverage: BBox {
        var box = region.bbox
        for extra in extraRegions where extra.bbox.isValid {
            box.extend(lon: extra.bbox.minLon, lat: extra.bbox.minLat)
            box.extend(lon: extra.bbox.maxLon, lat: extra.bbox.maxLat)
        }
        return box
    }

    var needsElevationData: Bool { contours || demLayer }

    /// Why its sources cannot be used.
    var elevationSourceError: BuildError? {
        guard needsElevationData else { return nil }
        let list = DEMSourceList(demSources), unknown = list.unknown
        guard unknown.isEmpty else { return .unknownElevationSource(unknown.joined(separator: ", ")) }
        return list.ids.isEmpty ? .noElevationSource : nil
    }

    /// Without elevation the ground between the road ends is not checked.
    var repairsRoadsBlind: Bool { routable && healRoadEnds && !needsElevationData }
}
