import Foundation

/// The choices of the build form, without the regions, the family id and the output folder.
struct BuildChoices: Codable, Equatable {
    /// The coarsest level rounds the land to 128 map units. The ceiling is the grid of the splitter.
    static let overlapStep = 128
    static let overlapCeiling = 2048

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
    /// Empty for the default. See `ProductName`.
    var productName: String = ""
    var descriptions: String = DescriptionCarrier.off.rawValue
    var customPOIs: Bool = false

    /// Sorted and without duplicates, so equal sets compare equal.
    var hiddenFeatures: [String] = [] {
        didSet { hiddenFeatures = BuildChoices.canonical(hiddenFeatures) }
    }

    var splitMode: String = "fit"
    var parts: Int = 1
    var format: String = OutputFormat.img.rawValue
    /// The drawings of the TYP in the map: both, day or night. See `TypTheme`.
    var theme: String = TypTheme.all.rawValue
    /// In map units past the frame of a tile. The same for the splitter and mkgmap.
    var shapeOverlap: Int = Int(TileOverlap.shape)
    var landOverlap: Int = Int(TileOverlap.land)

    init() {}

    /// A missing or unreadable key takes its default: an error here would lose every profile.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = BuildChoices()
        func read<T: Decodable>(_ key: CodingKeys, _ value: T) -> T {
            // Outer optional: the value does not decode as `T`. Inner: the key is absent.
            ((try? box.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? value
        }
        styleID = read(.styleID, fallback.styleID)
        contours = read(.contours, fallback.contours)
        let interval = read(.contourInterval, fallback.contourInterval)
        contourInterval = (1...1000).contains(interval) ? interval : fallback.contourInterval
        demLayer = read(.demLayer, fallback.demLayer)
        fixSummits = read(.fixSummits, fallback.fixSummits)
        demSources = read(.demSources, fallback.demSources)
        levelsID = read(.levelsID, fallback.levelsID)
        zoomPlanID = read(.zoomPlanID, fallback.zoomPlanID)
        let name = read(.productName, fallback.productName)
        productName = ProductName.isValid(name) ? ProductName.stored(name) : fallback.productName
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
        parts = max(1, min(SplitMode.mostParts, read(.parts, fallback.parts)))
        format = read(.format, fallback.format)
        theme = read(.theme, fallback.theme)
        shapeOverlap = BuildChoices.sane(read(.shapeOverlap, fallback.shapeOverlap))
        landOverlap = min(
            BuildChoices.sane(read(.landOverlap, fallback.landOverlap)),
            shapeOverlap
        )
    }

    var levels: LevelsProfile { LevelsProfile.all.first { $0.id == levelsID } ?? .smooth }

    static func canonical(_ features: [String]) -> [String] {
        Array(Set(features)).sorted()
    }

    /// The refusal of a value off the step.
    static func offStep(_ flag: String, _ units: Int) -> String? {
        units % overlapStep == 0 ? nil : "--\(flag)=\(units) is not a multiple of \(overlapStep)"
    }

    static func sane(_ units: Int) -> Int {
        let limited = max(0, min(overlapCeiling, units))
        return min(overlapCeiling, (limited + overlapStep / 2) / overlapStep * overlapStep)
    }

    /// A deleted plan, or one made for another ladder, falls back to the built-in.
    func zoomPlan(among plans: [ZoomPlan]) -> ZoomPlan {
        let levels = levels.id
        return plans.first { $0.id == zoomPlanID && $0.levelsID == levels } ?? ZoomPlan.builtin(forLevels: levels)
    }
}
