enum ToolUpdateAction: Equatable {
    case fetch
    case install
    case nothing(String)

    /// Only a data pack goes out of date.
    @MainActor
    init(for tool: ToolStatus, _ ctx: AppContext) {
        guard let pack = DataPack.named(tool.id) else {
            self = .nothing(t("%@ is not something kmap updates", tool.name))
            return
        }
        guard tool.isReady else {
            self = .install
            return
        }
        if let news = ctx.packs.news[tool.id], !news.isInstalled(as: pack) {
            self = .fetch
        } else if ctx.packs.unreached.contains(tool.id) {
            self = .nothing(t("server not reached"))
        } else {
            self = .nothing(
                ctx.packs.isDone ? t("%@ is already the published one", tool.name) : t("still checking…")
            )
        }
    }
}
