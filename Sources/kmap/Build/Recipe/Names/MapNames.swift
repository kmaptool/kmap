import Foundation

/// The names of a map, on a device and on the disk.
struct MapNames {
    static let regionsLineLimit = 80

    private let recipe: BuildRecipe

    init(_ recipe: BuildRecipe) { self.recipe = recipe }

    var product: String { recipe.productName.isEmpty ? ProductName.byDefault : recipe.productName }

    /// 1 hyphen for every run of signs and spaces.
    var productSlug: String {
        Slug.of(product).split { $0 == "-" || $0 == "_" }.joined(separator: "-")
    }

    /// `yyyy.MM`
    var month: String { recipe.dateStamp.prefix(7).replacingOccurrences(of: "-", with: ".") }

    /// The name on a device and in the header of the `.img`. The family id distinguishes 2 maps of 1 name.
    var title: String { "\(product) \(month) \(recipe.familyID)" }

    /// The names of the regions. Not translated, as it is written into the map.
    var regions: String {
        let names = recipe.regions.map(\.name), most = 3
        if names.count > most { return names.prefix(most).joined(separator: ", ") + " and \(names.count - most) more" }
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and \(last)"
    }

    /// Every id, or as many as fit and a count. The first is always named.
    var regionsLine: String {
        let ids = recipe.regions.map(\.id)
        let head = ids.count == 1 ? "Region: " : "Regions: "
        for shown in stride(from: ids.count, to: 1, by: -1) {
            let rest = ids.count - shown
            let line = head + ids.prefix(shown).joined(separator: ", ") + (rest > 0 ? " +\(rest) more" : "")
            if line.count <= Self.regionsLineLimit { return line }
        }
        return head + (ids.first ?? "") + (ids.count > 1 ? " +\(ids.count - 1) more" : "")
    }

    /// The month as Garmin counts it, 2609 for 26.09. A 16-bit field in hundredths, so the century does
    /// not fit.
    var version: Int {
        let stamp = recipe.dateStamp
        let year = Int(stamp.dropFirst(2).prefix(2)) ?? 0
        let month = Int(stamp.dropFirst(5).prefix(2)) ?? 0
        return year * 100 + month
    }

    var versionLabel: String { String(format: "%d.%02d", version / 100, version % 100) }

    var gmap: String { "\(fileStem).gmap" }

    /// The next build of the month has the same name, so on a card it takes the older one's place.
    private var fileStem: String { "\(productSlug)-\(month)-\(recipe.familyID)" }

    func file(ordinal: Int = 1, of total: Int = 1) -> String {
        "\(fileStem)\(total > 1 ? "-p\(ordinal)" : "").img"
    }

    /// `TilePacker` decides the groups and their names.
    func parts(count: Int, axis: SplitAxis) -> [String] {
        TilePacker(mode: recipe.splitMode, axis: axis, slug: recipe.areaSlug).partNames(count: count)
    }
}
