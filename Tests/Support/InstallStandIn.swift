import Foundation

@testable import kmap

/// An install holds until it is released, failed or cancelled.
final class InstallStandIn: @unchecked Sendable {
    private let lock = NSLock()
    private var started: [ToolID] = []
    private var cancelled: [ToolID] = []
    private var released: Set<ToolID> = []
    private var failing: Set<ToolID> = []

    var installer: InstallAction {
        { id, _, _, _ in
            self.lock.withLock { self.started.append(id) }
            while true {
                let (go, fail) = self.lock.withLock {
                    (self.released.contains(id), self.failing.contains(id))
                }
                if fail { throw InstallFailed() }
                if go { return }
                do {
                    try await Task.sleep(nanoseconds: 5_000_000)
                } catch {
                    self.lock.withLock { self.cancelled.append(id) }
                    throw error
                }
            }
        }
    }

    func release(_ id: ToolID) { lock.withLock { _ = released.insert(id) } }
    func fail(_ id: ToolID) { lock.withLock { _ = failing.insert(id) } }

    var startedIDs: [ToolID] { lock.withLock { started } }
    var cancelledIDs: [ToolID] { lock.withLock { cancelled } }
    func timesStarted(_ id: ToolID) -> Int { lock.withLock { started.filter { $0 == id }.count } }
}
