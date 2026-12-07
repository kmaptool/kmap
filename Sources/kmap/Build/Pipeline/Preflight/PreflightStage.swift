import Foundation

struct PreflightStage: BuildStep {
    let context: BuildContext
    let work: WorkFolder
    let packs: [DataPack]

    func run() async throws -> [DataPackUpdate] {
        board.set(.preflight, .running, t("checking tools"))
        log.step("preparing")
        try RecipeCheck(recipe: recipe).run()
        FamilyIDKeeping(context: context).keep()
        try await ToolCheck(context: context).run()

        Paths.bootstrap()
        try work.prepare()
        board.detail(.preflight, t("preparing style"))
        try await StyleSnapshot(context: context).prepareShared()

        LowSpaceWarning(context: context).run()
        RecipeSummary(context: context).run()
        AbandonedDownloads(context: context).sweep()
        // A pack sits in the toolchain for months.
        let updates = await DataPackCheck(context: context, packs: packs).run()
        board.set(.preflight, .done, t("ready"))
        return updates
    }
}
