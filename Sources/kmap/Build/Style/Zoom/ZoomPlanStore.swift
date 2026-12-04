import Foundation

extension SettingsStore {
    /// Those that ship, then the others by name.
    var zoomPlans: [ZoomPlan] {
        ZoomPlan.builtins + settings.zoomPlans.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    func zoomPlan(_ id: String) -> ZoomPlan? { zoomPlans.first { $0.id == id } }

    /// Where the plan is gone, the one that ships for the ladder.
    func zoomPlan(_ id: String, forLevels levelsID: String) -> ZoomPlan {
        guard let found = zoomPlan(id), found.levelsID == levelsID else {
            return ZoomPlan.builtin(forLevels: levelsID)
        }
        return found
    }

    /// Built-in plans are edited so, and new ones made.
    func copyZoomPlan(_ plan: ZoomPlan, named name: String) -> ZoomPlan {
        var copy = plan
        copy.id = UUID().uuidString
        copy.name = uniqueZoomPlanName(name)
        update { $0.zoomPlans.append(copy) }
        return copy
    }

    func saveZoomPlan(_ plan: ZoomPlan) {
        guard !plan.isBuiltin else { return }
        update {
            if let at = $0.zoomPlans.firstIndex(where: { $0.id == plan.id }) {
                $0.zoomPlans[at] = plan
            } else {
                $0.zoomPlans.append(plan)
            }
        }
    }

    func renameZoomPlan(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let unique = uniqueZoomPlanName(trimmed, ignoring: id)
        update {
            guard let at = $0.zoomPlans.firstIndex(where: { $0.id == id }) else { return }
            $0.zoomPlans[at].name = unique
        }
    }

    /// Built-in plans are not in the settings.
    @discardableResult
    func deleteZoomPlan(_ id: String) -> Bool {
        guard settings.zoomPlans.contains(where: { $0.id == id }) else { return false }
        // The file as it is now, not this copy.
        update { $0.zoomPlans.removeAll { $0.id == id } }
        return true
    }

    func uniqueZoomPlanName(_ wanted: String, ignoring id: String? = nil) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespaces)
        let base = trimmed.isEmpty ? "Zoom plan" : trimmed
        // A copy must not read the same as a built-in, in either language.
        let taken = Set(zoomPlans.filter { $0.id != id }.flatMap { [$0.name.lowercased(), $0.shownName.lowercased()] })
        guard taken.contains(base.lowercased()) else { return base }
        var n = 2
        while taken.contains("\(base.lowercased()) \(n)") { n += 1 }
        return "\(base) \(n)"
    }
}
