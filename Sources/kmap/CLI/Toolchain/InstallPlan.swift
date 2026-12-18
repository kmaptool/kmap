import Foundation

enum InstallPlan {
    /// An optional pack, and the rest of a ready tool, are installed only by name.
    static func tools(_ status: [ToolStatus], requested: ToolID?, downloading: Bool) -> [ToolStatus] {
        let targets =
            status
            .filter { $0.installable }
            .filter { !$0.isFinished && (!$0.isReady || $0.id == requested) }
            .filter { requested == nil ? !$0.isOptional : $0.id == requested }
        if downloading, targets.isEmpty, let java = status.first(where: { $0.id == .java }) { return [java] }
        return prerequisitesFirst(targets.map(\.id)).compactMap { id in targets.first { $0.id == id } }
    }

    static func nothingToDo(_ status: [ToolStatus], requested: ToolID?) -> Int32 {
        let missing = status.filter { !$0.isReady }
        let wanted = requested.map { id in missing.first { $0.id == id } } ?? missing.first { !$0.isOptional }
        if let wanted {
            let why = wanted.note.map { ": \($0)" } ?? ""
            return CLIOutput.failure("\(wanted.id.rawValue) cannot be installed automatically\(why)")
        }
        // The patch is not listed while there is no mkgmap.
        if let requested, !status.contains(where: { $0.id == requested }),
            let need = missing.first(where: { requested.prerequisites.contains($0.id) })
        {
            return CLIOutput.failure("\(requested.rawValue) cannot be installed before \(need.id.rawValue)")
        }
        CLILog.line(requested.map { "\($0.rawValue) is already installed" } ?? "nothing to install")
        CLIOutput.result(["installed": .array([])])
        return 0
    }

    static func prerequisitesFirst(_ ids: [ToolID]) -> [ToolID] {
        var placed: [ToolID] = []
        func place(_ id: ToolID) {
            guard !placed.contains(id) else { return }
            for need in id.prerequisites where ids.contains(need) { place(need) }
            placed.append(id)
        }
        ids.forEach(place)
        return placed
    }
}
