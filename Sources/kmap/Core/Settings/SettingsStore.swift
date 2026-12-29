import Foundation

/// The settings of a run. The file is not written before the first change.
final class SettingsStore: Sendable {
    private struct State {
        /// The content of the file, and of the next save.
        var persisted: Settings
        /// Of `overrideForRun`, in order.
        var overrides: [(inout Settings) -> Void] = []
        /// `persisted` with the overrides.
        var settings: Settings
        /// Of the last save. Nil after one that succeeds.
        var saveFailure: Error?
        /// The damaged file, or the copy kept of it once a change is saved.
        var damaged: URL?

        mutating func refresh() {
            var effective = persisted
            for override in overrides { override(&effective) }
            settings = effective
        }
    }

    /// Under a lock, as the interface writes it and a build reads it from tasks.
    private let state: Locked<State>

    /// The reason why the settings file cannot be opened. The settings are then the defaults, and
    /// none is saved.
    let unopened: Error?

    init() {
        let found = SettingsFile.opened()
        var persisted = found.settings ?? .default
        ProfileStore.addFirstIfNone(to: &persisted)
        unopened = found.refusal
        state = Locked(
            State(persisted: persisted, settings: persisted, damaged: found.isDamaged ? Paths.settingsFile : nil)
        )
    }

    /// With the overrides of this run.
    var settings: Settings { state.withLock { $0.settings } }

    /// The reason why the last change could not be written.
    var saveFailure: Error? { state.withLock { $0.saveFailure } }

    /// The content of a damaged settings file. What could not be read has its default value.
    var damaged: URL? { state.withLock { $0.damaged } }

    /// A durable change, saved to the file, and in effect unless an override covers the field. Made
    /// to the current file under a lock, or the change of another run would be lost.
    @discardableResult
    func update(_ mutate: (inout Settings) -> Void) -> Result<Void, Error> {
        Paths.bootstrap()
        return SettingsFile.locked {
            let found = SettingsFile.read()
            let changed = state.withLock {
                if let fresh = found.settings { $0.persisted = fresh }
                // Before the change, which may be to that profile.
                ProfileStore.addFirstIfNone(to: &$0.persisted)
                mutate(&$0.persisted)
                ProfileStore.addFirstIfNone(to: &$0.persisted)
                $0.refresh()
                return $0.persisted
            }
            // The caller shows the failure, as of a read-only home or a full disk.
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
}
