import Foundation

enum OverwriteCheck {
    static func refusal(_ command: String, writing outputs: [URL?], reading inputs: [URL]) -> String? {
        let outputs = outputs.compactMap { $0 }
        if let folder = outputs.first(where: FileTools.isDirectory) {
            return "\(command): \(ErrorWords.of(FolderInTheWay(folder: folder)))"
        }
        if outputs.contains(where: { out in inputs.contains { out.sameFile(as: $0) } }) {
            return "\(command): the output file is the input file — name another file"
        }
        for (at, out) in outputs.enumerated() where outputs[..<at].contains(where: { isOne(out, $0) }) {
            return "\(command): 2 outputs are the same file"
        }
        return nil
    }

    private static func isOne(_ a: URL, _ b: URL) -> Bool {
        if a.sameFile(as: b) { return true }
        let folder = a.deletingLastPathComponent()
        return a.lastPathComponent.caseInsensitiveCompare(b.lastPathComponent) == .orderedSame
            && folder.sameFile(as: b.deletingLastPathComponent()) && FileTools.foldsCase(in: folder)
    }
}
