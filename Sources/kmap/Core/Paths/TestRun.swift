import Foundation

enum TestRun {
    /// By a variable of Xcode, the process name `xctest` or a `.xctest` binary as argument 0.
    static let isOn: Bool = {
        let info = ProcessInfo.processInfo
        if info.environment["XCTestConfigurationFilePath"] != nil || info.processName == "xctest" { return true }
        return CommandLine.arguments.first?.contains(".xctest") ?? false
    }()

    /// Replaces the folder of kmap. 1 per run, removed at the end, but left by a crash.
    static let root: URL = {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kmap-tests-\(ProcessInfo.processInfo.processIdentifier)",
            isDirectory: true
        )
        atexit { try? FileManager.default.removeItem(at: TestRun.root) }
        return root
    }()
}
