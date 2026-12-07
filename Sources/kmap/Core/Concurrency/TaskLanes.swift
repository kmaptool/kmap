import Foundation

enum TaskLanes {
    /// After a stop or a throw nothing new starts.
    static func run(
        _ count: Int,
        atOnce lanes: Int,
        _ body: @escaping @Sendable (Int) async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            while next < min(count, max(1, lanes)) {
                let index = next
                group.addTask { try await body(index) }
                next += 1
            }
            while try await group.next() != nil {
                try Task.checkCancellation()
                guard next < count else { continue }
                let index = next
                group.addTask { try await body(index) }
                next += 1
            }
        }
    }
}
