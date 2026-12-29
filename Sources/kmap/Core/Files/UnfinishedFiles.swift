import Foundation

/// Files to remove where the program ends at once, with no writer left to do it.
final class UnfinishedFiles: Sendable {
    static let shared = UnfinishedFiles()

    private let state = Locked<(files: Set<URL>, isEnding: Bool)>(([], false))

    /// - Returns: false if the program is ending, and the file is removed.
    @discardableResult
    func add(_ file: URL) -> Bool {
        let isEnding = state.withLock { state in
            state.files.insert(file)
            return state.isEnding
        }
        if isEnding { remove(file) }
        return !isEnding
    }

    /// For a file that is whole.
    /// - Returns: false if the program is ending, and the file is gone or about to be.
    @discardableResult
    func forget(_ file: URL) -> Bool {
        state.withLock { state in
            if !state.isEnding { state.files.remove(file) }
            return !state.isEnding
        }
    }

    /// Those added later go too.
    func removeAll() {
        let files = state.withLock { state in
            state.isEnding = true
            return state.files
        }
        for folder in files.filter(FileTools.isDirectoryItself) { remove(folder) }
        FileTools.removeIfPresent(Array(files))
    }

    /// A renamed folder stops a copy into it at the next file. The file being copied may still be
    /// written there, so it is removed 2 times.
    private func remove(_ file: URL) {
        // The name of a copy, which is swept later if the program ends first.
        let renamed = SideNames.copy(of: file)
        guard FileTools.isDirectoryItself(file), (try? FileTools.rename(file, to: renamed)) != nil else {
            return FileTools.removeIfPresent(file)
        }
        for _ in 0..<2 { FileTools.removeIfPresent(renamed) }
    }
}
