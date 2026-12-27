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
        try OutputFolderCheck(folder: recipe.outputDirectory).run()
        try work.prepare()
        board.detail(.preflight, t("preparing style"))
        try await StyleSnapshot(context: context).prepareShared()

        // First, as they change the free space and the free names.
        AbandonedDownloads(context: context).sweep()
        AbandonedOutputs(folder: recipe.outputDirectory).sweep()
        LowSpaceWarning(context: context).run()
        RecipeSummary(context: context).run()
        // An installed data pack may be months old.
        let updates = await DataPackCheck(context: context, packs: packs).run()
        board.set(.preflight, .done, t("ready"))
        return updates
    }
}
