import Foundation

/// The work of the pass over an extract beside the marks of repeated venues, which every map needs.
struct AnnotateScope: Sendable {
    let recipe: BuildRecipe

    var repairsRoads: Bool { recipe.healRoadEnds && recipe.healRadius > 0 && recipe.routable }

    var cleansLabels: Bool { recipe.codePage != CodePage.utf8 }

    var title: String {
        if repairsRoads { return "classifying barriers, and repairing road ends OSM left short" }
        if recipe.needsBarrierContext { return "classifying barriers, and tidying descriptions" }
        if recipe.descriptions != .off { return "removing descriptions that only repeat the name" }
        return cleansLabels ? "taking out of labels what the code page lacks" : "marking places mapped twice"
    }
}
