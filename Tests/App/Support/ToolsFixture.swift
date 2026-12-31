import Foundation

@testable import kmap

/// The tools of this machine, replaced, as a real probe runs each of them.
enum ToolsFixture {
    @MainActor
    static func context(
        with tools: [ToolStatus],
        packs: PackNewsCheck? = nil,
        patchIsStale: @escaping @Sendable () -> Bool = { false }
    ) -> AppContext {
        let packs = packs ?? PackNewsCheck(packs: [], ask: { _ in nil })
        let ctx = AppContext(packs: packs, probe: { tools }, patchIsStale: patchIsStale)
        ctx.tools.take(tools)
        return ctx
    }

    static func tool(
        _ id: ToolID,
        name: String? = nil,
        isReady: Bool = false,
        isOptional: Bool = false,
        removable: Bool = false
    ) -> ToolStatus {
        var tool = ToolStatus(
            id: id,
            name: name ?? id.rawValue,
            detail: "",
            isReady: isReady,
            installable: true,
            isOptional: isOptional
        )
        tool.removable = removable
        return tool
    }
}
