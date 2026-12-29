import Foundation

/// The zoom plans: the built-in ones and those in the settings.
struct ZoomPlanStore {
    private let store: SettingsStore

    init(_ store: SettingsStore) { self.store = store }

    /// The built-in ones, then the others by name.
    var all: [ZoomPlan] {
        ZoomPlan.builtins + store.settings.zoomPlans.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    func plan(_ id: String) -> ZoomPlan? { all.first { $0.id == id } }

    /// Where the plan is gone or is of another ladder, the built-in one of the ladder.
    func plan(_ id: String, forLevels levelsID: String) -> ZoomPlan {
        guard let found = plan(id), found.levelsID == levelsID else { return ZoomPlan.builtin(forLevels: levelsID) }
        return found
    }

    /// Adds a copy with an id of its own, as a built-in plan cannot be changed. The name is unique in
    /// the current file, not only in this copy.
    func copy(_ plan: ZoomPlan, named name: String) -> ZoomPlan {
        var copy = plan
        copy.id = UUID().uuidString
        store.update {
            copy.name = Self.uniqueName(name, among: $0.zoomPlans)
            $0.zoomPlans.append(copy)
        }
        return copy
    }

    /// Adds the plan where the file has none with its id. A built-in one is ignored.
    func save(_ plan: ZoomPlan) {
        guard !plan.isBuiltin else { return }
        store.update {
            if let at = $0.zoomPlans.firstIndex(where: { $0.id == plan.id }) {
                $0.zoomPlans[at] = plan
            } else {
                $0.zoomPlans.append(plan)
            }
        }
    }

    /// A blank name is ignored.
    func rename(_ id: String, to name: String) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.update {
            guard let at = $0.zoomPlans.firstIndex(where: { $0.id == id }) else { return }
            $0.zoomPlans[at].name = Self.uniqueName(name, among: $0.zoomPlans, ignoring: id)
        }
    }

    /// False for a built-in one.
    @discardableResult
    func delete(_ id: String) -> Bool {
        guard store.settings.zoomPlans.contains(where: { $0.id == id }) else { return false }
        // The file as it is now, not this copy.
        store.update { $0.zoomPlans.removeAll { $0.id == id } }
        return true
    }

    /// With a number where another plan has the name. The name of a built-in one counts in every
    /// language.
    func uniqueName(_ wanted: String, ignoring id: String? = nil) -> String {
        Self.uniqueName(wanted, among: store.settings.zoomPlans, ignoring: id)
    }

    private static func uniqueName(_ wanted: String, among plans: [ZoomPlan], ignoring id: String? = nil) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespaces)
        let taken = (ZoomPlan.builtins + plans).filter { $0.id != id }.flatMap { [$0.name, $0.shownName] }
        return FreeName.of(trimmed.isEmpty ? "Zoom plan" : trimmed, among: taken)
    }
}
