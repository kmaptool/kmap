import Foundation

/// Copies a run with some elements changed.
struct RunEdit<Run: ElementRun> {
    var out = Run()
    private let run: Run
    private var copied = 0
    /// The tags of the opened element start here.
    private var start = 0

    init(_ run: Run) {
        self.run = run
    }

    /// Copies everything before element `at`, then its tags, new or its own. The caller adds the
    /// element.
    mutating func open(_ at: Int, tags: [(String, String)]?) {
        if copied == 0 { out.strings = run.strings }
        out.append(run, copied..<at)
        copied = at + 1
        start = out.tags.count
        if let tags {
            for (key, value) in tags { out.add(key, value) }
        } else {
            out.tags.append(contentsOf: run.tags[run.tagRange(at: at)])
        }
    }

    /// Gives the opened element a tag instead of any with the same key.
    mutating func set(_ key: String, _ value: String) {
        for at in stride(from: start, to: out.tags.count, by: 2).reversed()
        where out.strings[Int(out.tags[at])] == key {
            out.tags.removeSubrange(at..<at + 2)
        }
        out.add(key, value)
    }

    /// Nil where nothing was changed.
    mutating func finish() -> Run? {
        guard copied > 0 else { return nil }
        out.append(run, copied..<run.count)
        return out
    }
}
