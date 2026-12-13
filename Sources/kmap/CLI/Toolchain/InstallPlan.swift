import Foundation

enum InstallPlan {
    /// The missing part of a ready tool, and an optional pack, are installed only by name.
    static func tools(_ status: [ToolStatus], requested: String?, downloading: Bool) -> [ToolStatus] {
        let targets =
            status
            .filter { $0.installable }
            .filter { !$0.isFinished && (!$0.isReady || $0.id == requested) }
            .filter { requested == nil ? !$0.isOptional : $0.id == requested }
        // --download fetches kmap's own Java even where the machine has one.
        if downloading, targets.isEmpty, let java = status.first(where: { $0.id == "java" }) { return [java] }
        return prerequisitesFirst(targets.map(\.id)).compactMap { id in targets.first { $0.id == id } }
    }

    static func nothingToDo(_ status: [ToolStatus], requested: String?) -> Int32 {
        let missing = status.filter { !$0.isReady }
        let wanted = requested.map { id in missing.first { $0.id == id } } ?? missing.first { !$0.isOptional }
        if let wanted {
            let why = wanted.note.map { ": \($0)" } ?? ""
            return CLIOutput.failure("\(wanted.id) cannot be installed automatically\(why)")
        }
        // The patch is not listed while there is no mkgmap to patch.
        if let requested, !status.contains(where: { $0.id == requested }),
            let need = missing.first(where: { Toolchain.prerequisites(of: requested).contains($0.id) })
        {
            return CLIOutput.failure("\(requested) cannot be installed before \(need.id)")
        }
        CLILog.line(requested.map { "\($0) is already installed" } ?? "nothing to install")
        CLIOutput.result(["installed": .array([])])
        return 0
    }

    static func prerequisitesFirst(_ ids: [String]) -> [String] {
        var placed: [String] = []
        func place(_ id: String) {
            guard !placed.contains(id) else { return }
            for need in Toolchain.prerequisites(of: id) where ids.contains(need) { place(need) }
            placed.append(id)
        }
        ids.forEach(place)
        return placed
    }
}
