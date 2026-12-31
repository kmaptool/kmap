import Foundation

/// Whether newer data packs are published. Apart from the schedule of the builds, which may be
/// `never`: opening the screen is the check.
@MainActor
final class PackNewsCheck {
    typealias Ask = @Sendable (DataPack) async throws -> DataPackNews?

    private(set) var news: [ToolID: DataPackNews] = [:]
    /// Those whose server gave no answer.
    private(set) var unreached: Set<ToolID> = []
    private(set) var isDone = false
    private(set) var isRunning = false

    private let packs: [DataPack]
    private let ask: Ask
    private var isAskedAgain = false

    init(packs: [DataPack] = DataPack.all, ask: @escaping Ask = { try await DataPackMirror.news(of: $0) }) {
        self.packs = packs
        self.ask = ask
    }

    func refresh(force: Bool = false) {
        // The running check may have read a pack before it changed.
        if isRunning { isAskedAgain = isAskedAgain || force; return }
        if isDone && !force { return }
        isRunning = true
        let (packs, ask) = (packs, ask)
        Task.detached(priority: .utility) { [weak self] in
            let answers = await withTaskGroup(of: (ToolID, Result<DataPackNews?, Error>).self) { group in
                for pack in packs where pack.isInstalled {
                    group.addTask {
                        do {
                            let news = try await ask(pack)
                            // Not news where another kmap has fetched it.
                            return (pack.id, .success(news.flatMap { $0.isInstalled(as: pack) ? nil : $0 }))
                        } catch {
                            return (pack.id, .failure(error))
                        }
                    }
                }
                return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
            }
            await self?.take(answers)
        }
    }

    /// After an update of the pack.
    func forget(_ id: ToolID) { news.removeValue(forKey: id) }

    private func take(_ answers: [ToolID: Result<DataPackNews?, Error>]) {
        news = answers.compactMapValues { try? $0.get() }
        unreached = Set(answers.filter { if case .failure = $0.value { true } else { false } }.keys)
        isDone = true
        isRunning = false
        guard isAskedAgain else { return }
        isAskedAgain = false
        refresh(force: true)
    }
}
