import Foundation

/// In the order they run: a later one can look for what an earlier one wrote.
enum RulePasses {
    static func additions(_ words: StyleWords) -> [any RulePass] {
        [
            RepairLinkPass(), BusStopPass(),
            SummitHeightPass(), VolcanoPass(), ClimbingPass(words: words), IconRepairPass(words: words),
            PeakLabelPass(),
            InternetAccessPass(), SportLabelPass(cyrillic: words.cyrillic), AreaPOIPass(),
            ProtectedAreaPass(), MilitaryGroundPass(), CliffPass(), GroundCoverPass(), LandPass(),
            WoodlandZoomPass(), ForestKindPass(words: words), ScrubFloorPass(), PlateauRimPass(),
            ParkingPass(words: words), LandformPass(), AerialwayPass(words: words), TerrainPOIPass(words: words),
            PassCategoryPass(words: words), WaterSourcePass(words: words), SpringPass(words: words),
            // The access rules go ahead of the block the split writes.
            BarrierSplitPass(), BarrierAccessPass(words: words),
            TrailWarningPass(words: words), FerrataEndPass(), AddressPass(),
            // For what no rule above has drawn.
            FoundPointPass(), FoundLinePass(), FoundPolygonPass(),
            // Edits rules the passes above write.
            VocabularyPass(),
            // After every rule that can draw a building first.
            ClaimedBuildingPass(),
            // Ahead of every rule with a condition on a kind.
            AbsentKindPass(),
            // Ahead of every rule that draws.
            MovedNumberPass()
        ]
    }

    /// The zoom plan goes last, as the others find whole rules.
    static func choices(_ choices: StyleChoices) -> [any RulePass] {
        [
            HidePass(hidden: choices.hidden), TrailZoomPass(),
            OverviewPass(words: StyleWords(cyrillic: choices.cyrillic)),
            ZoomPlanPass(plan: choices.zoom.plan, levels: choices.zoom.levels)
        ]
    }

    /// After every pass and sheet that finds a rule by its English label.
    static func labels(_ choices: StyleChoices) -> [any RulePass] {
        [OperatorPass(), DefaultNamePass(cyrillic: choices.cyrillic)]
            // The raw value goes after every word.
            + (choices.cyrillic ? [RussianLabelPass(), RawValuePass()] : [])
            // Adds to the labels of the others.
            + (choices.descriptions == .inName ? [DescriptionLabelPass(cyrillic: choices.cyrillic)] : [])
    }

    static func apply(_ passes: [any RulePass], to files: RuleFiles, log: Log) throws {
        for pass in passes { try pass.apply(to: files, log: log) }
    }
}
