import Foundation

/// The choices of the build form. The regions, the family id and the output folder belong to
/// 1 map or to Settings and are not here.
struct BuildChoices: Codable, Equatable {
    var styleID: String = "plain"
    var contours: Bool = true
    var contourInterval: Int = 10
    var demLayer: Bool = true
    var fixSummits: Bool = true
    var demSources: String = BuildRecipe.recommendedDEMSources
    var levelsID: String = LevelsProfile.smooth.id
    var labelLanguageID: String = LabelLanguage.local.id
    /// 0 for the region's own.
    var codePage: Int = 0
    var routable: Bool = true
    var healRoadEnds: Bool = false
    var searchIndex: Bool = true
    var splitNameIndex: Bool = true
    var houseNumbers: Bool = true
    var generateSea: Bool = true
    /// Empty for the built-in plan of the ladder.
    var zoomPlanID: String = ""
    /// Empty for the default. See `BuildRecipe.productName`.
    var productName: String = ""

    var descriptions: String = BuildRecipe.DescriptionCarrier.off.rawValue
    var customPOIs: Bool = false
    /// Sorted and without duplicates, so equal sets compare equal.
    var hiddenFeatures: [String] = [] {
        didSet { hiddenFeatures = BuildChoices.canonical(hiddenFeatures) }
    }

    static func canonical(_ features: [String]) -> [String] {
        Array(Set(features)).sorted()
    }
    var splitMode: String = "fit"
    var parts: Int = 1
    var format: String = OutputFormat.img.rawValue
    /// The drawings of the TYP in the map: both, day or night. For receivers that misdraw
    /// third-party maps after dark. See `TypEdit.DayNight`.
    var theme: String = TypEdit.Theme.all.rawValue
    /// In map units past the frame of a tile. The splitter and the compiler need the same shape
    /// overlap, or a tile paints ground it has no data for.
    var shapeOverlap: Int = Int(TileOverlap.shape)
    var landOverlap: Int = Int(TileOverlap.land)

    /// The coarsest level of the land rounds to 128 map units, so a finer step has no effect. The
    /// ceiling is the tile grain of the splitter.
    static let overlapStep = 128
    static let overlapCeiling = 2048

    /// The refusal of a value that `sane` would round.
    static func offStep(_ flag: String, _ units: Int) -> String? {
        units % overlapStep == 0 ? nil : "--\(flag)=\(units) is not a multiple of \(overlapStep)"
    }

    static func sane(_ units: Int) -> Int {
        let stepped = (units + overlapStep / 2) / overlapStep * overlapStep
        return max(0, min(overlapCeiling, stepped))
    }

    var levels: LevelsProfile { LevelsProfile.all.first { $0.id == levelsID } ?? .smooth }

    /// A deleted plan, or one made for another ladder, falls back to the built-in.
    func zoomPlan(among plans: [ZoomPlan]) -> ZoomPlan {
        let levels = levels.id
        return plans.first { $0.id == zoomPlanID && $0.levelsID == levels } ?? ZoomPlan.builtin(forLevels: levels)
    }
}

// An extension keeps the memberwise initializer.
extension BuildChoices {
    /// A missing or unreadable key takes its default. The synthesized decoder would throw, and all
    /// profiles are in 1 array, so all of them would be lost.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = BuildChoices()
        func read<T: Decodable>(_ key: CodingKeys, _ value: T) -> T {
            // Outer optional: the value does not decode as `T`. Inner: the key is absent.
            ((try? box.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? value
        }
        styleID = read(.styleID, fallback.styleID)
        contours = read(.contours, fallback.contours)
        // A hand-edited 0 or negative interval breaks the tracer.
        let interval = read(.contourInterval, fallback.contourInterval)
        contourInterval = (1...1000).contains(interval) ? interval : fallback.contourInterval
        demLayer = read(.demLayer, fallback.demLayer)
        fixSummits = read(.fixSummits, fallback.fixSummits)
        demSources = read(.demSources, fallback.demSources)
        levelsID = read(.levelsID, fallback.levelsID)
        zoomPlanID = read(.zoomPlanID, fallback.zoomPlanID)
        // A hand-edited name the form would refuse falls back to the default.
        let name = read(.productName, fallback.productName)
        productName = BuildRecipe.isProductName(name) ? BuildRecipe.storedProductName(name) : fallback.productName
        labelLanguageID = read(.labelLanguageID, fallback.labelLanguageID)
        codePage = read(.codePage, fallback.codePage)
        routable = read(.routable, fallback.routable)
        healRoadEnds = read(.healRoadEnds, fallback.healRoadEnds)
        searchIndex = read(.searchIndex, fallback.searchIndex)
        splitNameIndex = read(.splitNameIndex, fallback.splitNameIndex)
        houseNumbers = read(.houseNumbers, fallback.houseNumbers)
        generateSea = read(.generateSea, fallback.generateSea)
        descriptions = read(.descriptions, fallback.descriptions)
        customPOIs = read(.customPOIs, fallback.customPOIs)
        // Observers do not run inside an initializer.
        hiddenFeatures = BuildChoices.canonical(read(.hiddenFeatures, fallback.hiddenFeatures))
        splitMode = read(.splitMode, fallback.splitMode)
        parts = read(.parts, fallback.parts)
        format = read(.format, fallback.format)
        theme = read(.theme, fallback.theme)
        shapeOverlap = BuildChoices.sane(read(.shapeOverlap, fallback.shapeOverlap))
        landOverlap = min(
            BuildChoices.sane(read(.landOverlap, fallback.landOverlap)),
            shapeOverlap
        )
    }
}
