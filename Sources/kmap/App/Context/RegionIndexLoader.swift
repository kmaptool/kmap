import Foundation

/// Loads the index of the Geofabrik regions in the background.
@MainActor
final class RegionIndexLoader {
    let index: RegionIndex

    private(set) var state: RegionIndexState
    /// False for the cached copy.
    private(set) var isFromServer = false
    private let ask: RegionIndex.Request
    private var again = false

    init(_ index: RegionIndex, asking ask: @escaping RegionIndex.Request = RegionIndex.fetching) {
        self.index = index
        self.ask = ask
        state = index.hasOutlines ? .ready : .idle
    }

    /// Called every frame, so after a failure only a forced load runs.
    func loadIfNeeded(force: Bool = false) {
        switch state {
        case .loading:
            // A forced load runs after the current one, if that is not from the server.
            again = again || force
            return
        case .ready, .failed:
            guard force else { return }
        case .idle:
            break
        }
        state = .loading
        Task { [weak self, index, ask] in
            do {
                let isFromServer = try await index.load(forceRefresh: force, namesFirst: true, asking: ask)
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
        if isFromServer != true { loadIfNeeded(force: true) }
    }
}
