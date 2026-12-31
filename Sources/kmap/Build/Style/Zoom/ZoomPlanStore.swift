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

    /// Adds the plan where the file has none with its id. A built-in one is ignored. Profiles with
    /// the plan follow it to another ladder, also after a refused save or a deletion by another
    /// kmap. If the file has the plan, a profile with its own ladder keeps it, and the plan its name.
    /// - Returns: the number of the changed profiles.
    @discardableResult
    func save(_ plan: ZoomPlan) -> Int {
        guard !plan.isBuiltin else { return 0 }
        var followed = 0
        store.update { settings in
            var old: String?
            if let at = settings.zoomPlans.firstIndex(where: { $0.id == plan.id }) {
                old = settings.zoomPlans[at].levelsID
                let name = settings.zoomPlans[at].name
                settings.zoomPlans[at] = plan
                settings.zoomPlans[at].name = name
            } else {
                settings.zoomPlans.append(plan)
            }
            for at in settings.profiles.indices {
                let choices = settings.profiles[at].choices
                guard choices.zoomPlanID == plan.id, choices.levelsID != plan.levelsID,
                    choices.levelsID == old ?? choices.levelsID
                else { continue }
                settings.profiles[at].choices.levelsID = plan.levelsID
                followed += 1
            }
        }
        return followed
    }

    /// A blank name is ignored.
    func rename(_ id: String, to name: String) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.update {
            guard let at = $0.zoomPlans.firstIndex(where: { $0.id == id }) else { return }
            $0.zoomPlans[at].name = Self.uniqueName(name, among: $0.zoomPlans, ignoring: id)
        }
    }

    /// False for a built-in one, and for one missing in the file.
    @discardableResult
    func delete(_ id: String) -> Bool {
        var isDeleted = false
        // The current file, not this copy.
        store.update {
            let count = $0.zoomPlans.count
            $0.zoomPlans.removeAll { $0.id == id }
            isDeleted = $0.zoomPlans.count < count
        }
        return isDeleted
    }

    /// With a number where another plan has the name. The name of a built-in one counts in every
    /// language.
    func uniqueName(_ wanted: String) -> String { Self.uniqueName(wanted, among: store.settings.zoomPlans) }

    private static func uniqueName(_ wanted: String, among plans: [ZoomPlan], ignoring id: String? = nil) -> String {
        let trimmed = wanted.trimmingCharacters(in: .whitespaces)
        let taken = (ZoomPlan.builtins + plans).filter { $0.id != id }.flatMap { [$0.name, $0.shownName] }
        return FreeName.of(trimmed.isEmpty ? "Zoom plan" : trimmed, among: taken)
    }
}
