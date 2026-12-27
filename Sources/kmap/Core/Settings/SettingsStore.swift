import Foundation

/// The settings of a run. The file is written at the first change, not before.
final class SettingsStore: Sendable {
    private struct State {
        /// What the file holds, and what a save writes.
        var persisted: Settings
        /// Changes for this process only, applied over `persisted` in order; see
        /// `overrideForRun`.
        var overrides: [(inout Settings) -> Void] = []
        /// The stored settings with this run's overrides applied. Derived; never
        /// assigned directly.
        var settings: Settings
        /// Why the last save failed; nil once one succeeds.
        var saveFailure: Error?
        /// The damaged file in its place, or the copy kept of it once a change is saved.
        var damaged: URL?

        mutating func refresh() {
            var effective = persisted
            for override in overrides { override(&effective) }
            settings = effective
        }
    }

    /// The interface writes it and a build reads it from tasks, so every access is under the lock.
    private let state: Locked<State>

    /// Why the settings file cannot be opened. The settings are the default ones, and none is saved.
    let unopened: Error?

    init() {
        let found = SettingsFile.opened()
        var persisted = found.settings ?? .default
        Self.addFirstProfileIfNone(to: &persisted)
        unopened = found.refusal
        state = Locked(
            State(persisted: persisted, settings: persisted, damaged: found.isDamaged ? Paths.settingsFile : nil)
        )
    }

    /// The stored settings with this run's overrides applied.
    var settings: Settings { state.withLock { $0.settings } }

    /// Why the last change could not be written, for a caller that did not keep the result.
    var saveFailure: Error? { state.withLock { $0.saveFailure } }

    /// Where the content of a damaged settings file is: what could not be read has its default value.
    var damaged: URL? { state.withLock { $0.damaged } }

    /// A durable change, saved to the file, and in effect unless an override covers the field. Made
    /// to the current file under a lock: with the older copy of this run the change of another run
    /// would be lost.
    @discardableResult
    func update(_ mutate: (inout Settings) -> Void) -> Result<Void, Error> {
        Paths.bootstrap()
        return SettingsFile.locked {
            let found = SettingsFile.read()
            let changed = state.withLock {
                if let fresh = found.settings { $0.persisted = fresh }
                // A file without profiles gets one before the change, which may be to it, and after.
                Self.addFirstProfileIfNone(to: &$0.persisted)
                mutate(&$0.persisted)
                Self.addFirstProfileIfNone(to: &$0.persisted)
                $0.refresh()
                return $0.persisted
            }
            // The failure is for the caller to show: a read-only home or a full disk must not pass
            // as saved.
            do {
                let copy = try SettingsFile.replace(found, with: changed)
                state.withLock {
                    $0.saveFailure = nil
                    // The file itself is whole now.
                    if copy != nil || $0.damaged == Paths.settingsFile { $0.damaged = copy }
                }
                return .success(())
            } catch {
                state.withLock { $0.saveFailure = error }
                return .failure(error)
            }
        }
    }

    /// For this process only, as the flags of the command line. A layer over the stored settings,
    /// so a later saved change does not include it.
    func overrideForRun(_ mutate: @escaping (inout Settings) -> Void) {
        state.withLock {
            $0.overrides.append(mutate)
            $0.refresh()
        }
    }

    /// The family id of a map, given at the first use and kept.
    /// - Parameter key: the id of a region, or the joined ids of several.
    func familyID(for key: String) -> Int {
        if let known = settings.familyIDs[key], !BuildRecipe.reservedFamilyIDs.contains(known) { return known }
        // Chosen in the update, from the ids given by all runs so far.
        var chosen = 0
        update { settings in
            if let known = settings.familyIDs[key] {
                // An id handed out before it was reserved is moved, once.
                guard BuildRecipe.reservedFamilyIDs.contains(known) else {
                    chosen = known
                    return
                }
                settings.movedFamilyIDs[key] = known
            }
            chosen = Self.nextFreeFamilyID(in: settings)
            settings.familyIDs[key] = chosen
        }
        return chosen
    }

    /// Its own id, or the next free one, which is not saved. For a form before the build.
    func previewFamilyID(for key: String) -> Int {
        let settings = settings
        if let known = settings.familyIDs[key], !BuildRecipe.reservedFamilyIDs.contains(known) { return known }
        return Self.nextFreeFamilyID(in: settings)
    }

    /// From 6300, clear of Garmin's own product ids. Past the end the search goes on from the start
    /// of the range, so that 2 maps do not get 1 id.
    static func nextFreeFamilyID(in settings: Settings) -> Int {
        let taken = Set(settings.familyIDs.values).union(BuildRecipe.reservedFamilyIDs)
        let range = BuildRecipe.familyIDRange
        let order = Array(6300...range.upperBound) + Array(range.lowerBound..<6300)
        return order.first { !taken.contains($0) } ?? range.lowerBound
    }

    /// The reserved id that the map had before, if no build has reported the change yet.
    func movedFamilyID(for key: String) -> Int? {
        settings.movedFamilyIDs[key]
    }
}
