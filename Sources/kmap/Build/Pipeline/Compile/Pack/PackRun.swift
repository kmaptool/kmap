import Foundation

struct PackRun: BuildStep {
    let context: BuildContext
    let launcher: MkgmapLauncher

    func run(
        _ arguments: [String],
        in directory: URL,
        inputs: [URL],
        growing output: @escaping @Sendable () -> Int64,
        towards expected: Int64,
        takingIn: ProgressReport,
        writing: ProgressReport
    ) async throws {
        MkgmapFiles.clear(in: directory)
        defer { MkgmapFiles.clear(in: directory) }
        let mentions = Double(max(1, MkgmapFiles.expectedMentions(of: inputs)))
        let watcher = Task {
            while !Task.isCancelled {
                let named = MkgmapFiles.packedCount(in: directory)
                if named > 0 { takingIn(Double(named) / mentions) }
                let written = Double(output()) / Double(max(1, expected))
                if written > 0 { writing(written) }
                try? await Task.sleep(nanoseconds: StageBoard.watchTick)
            }
        }
        defer { watcher.cancel() }
        try await control.makeRunner().run(launcher.java.path, arguments, cwd: directory) { line in
            log.output(line, stage: StageID.compile.rawValue)
        }
    }
}
