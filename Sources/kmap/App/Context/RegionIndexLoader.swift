import Foundation

/// Loads the index of the Geofabrik regions in the background.
@MainActor
final class RegionIndexLoader {
    let index: RegionIndex

    private(set) var state: RegionIndexState
    /// False for the cached copy.
    private(set) var isFromServer = false
    private var again = false

    init(_ index: RegionIndex) {
        self.index = index
        state = index.regions.isEmpty ? .idle : .ready
    }

    /// Called every frame, so after a failure only a forced load runs.
    func loadIfNeeded(force: Bool = false) {
        switch state {
        case .loading:
            // A forced load runs after the current one.
            again = again || force
            return
        case .ready, .failed:
            guard force else { return }
        case .idle:
            break
        }
        state = .loading
        Task { [weak self, index] in
            do {
                let isFromServer = try await index.load(forceRefresh: force)
                self?.end(.ready, isFromServer: isFromServer)
            } catch {
                self?.end(.failed(error.localizedDescription))
            }
        }
    }

    private func end(_ state: RegionIndexState, isFromServer: Bool? = nil) {
        self.state = state
        if let isFromServer { self.isFromServer = isFromServer }
        guard again else { return }
        again = false
        loadIfNeeded(force: true)
    }
}
