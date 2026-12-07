import Foundation

struct AnnotateScope: Sendable {
    let recipe: BuildRecipe
    /// Asked only where no other work decides, as it reads the TYP; then kept for every copy.
    private let ferrata = Locked<Bool?>(nil)

    var repairsRoads: Bool { recipe.healRoadEnds && recipe.routable }

    var cleansLabels: Bool { recipe.codePage != CodePage.utf8 }

    var scansFeatures: Bool { recipe.needsBarrierContext || recipe.descriptions != .off || repairsRoads }

    /// The TYP has an icon for it, or a person aimed the rule at another.
    var marksFerrataEnds: Bool {
        ferrata.withLock { known in
            if let known { return known }
            let marks = Self.marksFerrataEnds(recipe.style)
            known = marks
            return marks
        }
    }

    func title(foldsContours: Bool) -> String? {
        if repairsRoads { return "classifying barriers, and repairing road ends OSM left short" }
        if recipe.needsBarrierContext { return "classifying barriers, and tidying descriptions" }
        if recipe.descriptions != .off { return "removing descriptions that only repeat the name" }
        if foldsContours { return "folding the contours in" }
        if cleansLabels { return "taking out of labels what the code page lacks" }
        return marksFerrataEnds ? "marking the ends of via ferratas" : nil
    }

    func covers(region index: Int) -> Bool {
        scansFeatures || cleansLabels || marksFerrataEnds || (index == 0 && recipe.contours)
    }

    private static func marksFerrataEnds(_ style: MapStyle) -> Bool {
        if MapPalette.source(of: style)?.section(.point, FerrataEndPass.code) != nil { return true }
        guard let points = style.styleDirectory?.appendingPathComponent("points"),
            let text = try? String(contentsOf: points, encoding: .utf8)
        else { return false }
        return text.components(separatedBy: "\n").contains {
            $0.hasPrefix(FerrataEndPass.head) && $0.contains(RuleReassignment.mark)
        }
    }
}
