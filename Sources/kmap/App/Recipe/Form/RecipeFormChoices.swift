import Foundation

/// The options of each row, and their effect on the recipe.
@MainActor
struct RecipeFormChoices {
    private static let intervals = [5, 10, 20, 25, 50]

    private static let codePages = [
        CodePage.westernEuropean, CodePage.cyrillic, CodePage.centralEuropean, CodePage.utf8
    ]

    private static let elevationSources = [
        BuildRecipe.recommendedDEMSources, "copernicus1", "copernicus3", "fabdem1,copernicus1,copernicus3",
        "gedtm1,copernicus1,copernicus3", "view1,view3", "view1", "view3"
    ]

    let form: RecipeForm
    let ctx: AppContext

    private var recipe: BuildRecipe { form.recipe }

    private var profile: RecipeFormChoice {
        let profiles = form.profiles
        let current = profiles.firstIndex { $0.id == form.currentProfileID } ?? 0
        return RecipeFormChoice(options: profiles.map(\.name), current: current) { .profileChosen(profiles[$0]) }
    }

    private var zoomPlan: RecipeFormChoice {
        let plans = ZoomPlanStore(ctx.settings).all
        return choice(plans.map(RecipeLabel.plan), plans.firstIndex(of: recipe.zoomPlan)) { at, recipe in
            recipe.zoomPlan = plans[at]
            // The levels of a plan are of its own ladder.
            recipe.levels = LevelsProfile.with(id: plans[at].levelsID) ?? .smooth
        }
    }

    private var language: RecipeFormChoice {
        let all = LabelLanguage.all
        let current = LabelLanguage.of(tagList: recipe.nameTagList).id
        return choice(all.map(\.name), all.firstIndex { $0.id == current }) { at, recipe in
            recipe.nameTagList = all[at].tagList
        }
    }

    private var splitMode: RecipeFormChoice {
        let count = recipe.splitMode.fileCount > 0 ? recipe.splitMode.fileCount : 2
        let modes: [SplitMode] = [.fitCard, .perRegion, .perCountry, .count(count)]
        let current = modes.firstIndex { $0.settingsID == recipe.splitMode.settingsID }
        return choice(modes.map(\.label), current) { at, recipe in recipe.splitMode = modes[at] }
    }

    private var parts: RecipeFormChoice {
        let options = (1...SplitMode.mostParts).map { tn("%d file(s)", $0) }
        return choice(options, max(0, recipe.splitMode.fileCount - 1)) { at, recipe in
            recipe.splitMode = .count(at + 1)
        }
    }

    private var overlap: RecipeFormChoice {
        let step = BuildChoices.overlapStep
        return choice(overlaps(upTo: BuildChoices.overlapCeiling), recipe.shapeOverlap / step) { at, recipe in
            recipe.shapeOverlap = BuildChoices.sane(at * step)
            // Land past the overlap of the tile has no cover.
            recipe.landOverlap = min(recipe.landOverlap, recipe.shapeOverlap)
        }
    }

    private var landOverlap: RecipeFormChoice {
        let step = BuildChoices.overlapStep
        return choice(overlaps(upTo: recipe.shapeOverlap), recipe.landOverlap / step) { at, recipe in
            recipe.landOverlap = min(BuildChoices.sane(at * step), recipe.shapeOverlap)
        }
    }

    /// - Returns: nil for a row without options or irrelevant now.
    func choice(for field: RecipeField) -> RecipeFormChoice? {
        guard !form.isInert(field) else { return nil }
        switch field {
        case .style, .productName, .familyID, .hide, .output, .build, .save: return nil
        case .profile: return profile
        case .contours: return toggle(\.contours)
        case .dem: return toggle(\.demLayer)
        case .fixSummits: return toggle(\.fixSummits)
        case .routable: return toggle(\.routable)
        case .healRoads: return toggle(\.healRoadEnds)
        case .index: return toggle(\.searchIndex)
        case .houseNumbers: return toggle(\.houseNumbers)
        case .sea: return toggle(\.generateSea)
        case .customPOIs: return toggle(\.customPOIs)
        case .interval: return among(Self.intervals, \.contourInterval) { "\($0) m" }
        case .demSource:
            // A profile may have other sources.
            let known = Self.elevationSources
            let sources = known.contains(recipe.demSources) ? known : known + [recipe.demSources]
            return among(sources, \.demSources) {
                $0 == BuildRecipe.recommendedDEMSources ? $0 + "  " + t("(recommended)") : $0
            }
        case .zoomPlan: return zoomPlan
        case .language: return language
        case .codePage:
            let byRegion = form.mode == .profile ? [0] : []
            return among(byRegion + Self.codePages, \.codePage, label: RecipeLabel.codePage)
        case .descriptions: return among(DescriptionCarrier.allCases, \.descriptions, label: \.label)
        case .theme: return among(TypTheme.allCases, \.theme, label: RecipeLabel.theme)
        case .format: return among(OutputFormat.allCases, \.format, label: \.label)
        case .splitMode: return splitMode
        case .parts: return parts
        case .overlap: return overlap
        case .landOverlap: return landOverlap
        }
    }

    private func overlaps(upTo most: Int) -> [String] {
        stride(from: 0, through: max(0, most), by: BuildChoices.overlapStep).map(RecipeLabel.overlap)
    }

    private func toggle(_ path: WritableKeyPath<BuildRecipe, Bool>) -> RecipeFormChoice {
        among([true, false], path) { $0 ? t("on") : t("off") }
    }

    private func among<T: Equatable>(
        _ values: [T],
        _ path: WritableKeyPath<BuildRecipe, T>,
        label: (T) -> String
    ) -> RecipeFormChoice {
        choice(values.map(label), values.firstIndex(of: recipe[keyPath: path])) { at, recipe in
            recipe[keyPath: path] = values[at]
        }
    }

    private func choice(
        _ options: [String],
        _ current: Int?,
        change: @escaping (Int, inout BuildRecipe) -> Void
    ) -> RecipeFormChoice {
        RecipeFormChoice(options: options, current: current) { at in
            change(at, &form.recipe)
            return .none
        }
    }
}
