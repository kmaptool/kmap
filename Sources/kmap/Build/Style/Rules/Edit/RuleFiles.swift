import Foundation

/// The rule files of 1 style folder. A file that is not there is left out, and a marked block goes
/// in once.
struct RuleFiles {
    static let drawing = ["points", "lines", "polygons"]

    let directory: URL

    var missing: [String] { Self.drawing.filter { !FileTools.exists(url($0)) } }

    func url(_ name: String) -> URL { directory.appendingPathComponent(name) }

    func text(_ name: String) -> String? { try? String(contentsOf: url(name), encoding: .utf8) }

    func write(_ text: String, to name: String) throws { try FileTools.write(text, to: url(name)) }

    /// - Parameter change: false where the text is as it was.
    /// - Returns: whether the file was written.
    @discardableResult
    func amend(_ name: String, unlessMarked marker: String? = nil, change: (inout String) -> Bool) throws -> Bool {
        guard var text = text(name) else { return false }
        if let marker, text.contains(marker) { return false }
        guard change(&text) else { return false }
        try write(text, to: name)
        return true
    }

    @discardableResult
    func insertBeforeFinalize(_ rules: String, marked marker: String, into name: String) throws -> Bool {
        try amend(name, unlessMarked: marker) { text in
            RuleText.insertBeforeFinalize(rules, into: &text)
            return true
        }
    }

    /// Ahead of the stock rule for every value of `key`, which would claim these first, or else of
    /// `<finalize>`.
    @discardableResult
    func insert(_ rules: String, marked marker: String, aheadOfEvery key: String, into name: String) throws -> Bool {
        try amend(name, unlessMarked: marker) { text in
            if let at = RuleText.catchAll(for: key, in: text) {
                RuleText.insert(rules, at: at, in: &text)
            } else {
                RuleText.insertBeforeFinalize(rules, into: &text)
            }
            return true
        }
    }

    /// In `<finalize>` where there is one.
    @discardableResult
    func append(_ rules: String, marked marker: String, to name: String) throws -> Bool {
        try amend(name, unlessMarked: marker) { text in
            RuleText.insert(rules, at: text.endIndex, in: &text)
            return true
        }
    }

    /// Ahead of every stock rule.
    @discardableResult
    func prepend(_ rules: String, marked marker: String, to name: String) throws -> Bool {
        try amend(name, unlessMarked: marker) { text in
            RuleText.insert(rules, at: text.startIndex, in: &text)
            return true
        }
    }

    @discardableResult
    func insert(
        _ rules: String,
        marked marker: String,
        beforeLineWith anchor: String,
        into name: String
    ) throws -> RuleInsertion {
        var outcome = RuleInsertion.leftAlone
        try amend(name, unlessMarked: marker) { text in
            guard let hit = text.range(of: anchor) else {
                outcome = .missingAnchor
                return false
            }
            let start = text[..<hit.lowerBound].lastIndex(where: \.isNewline).map(text.index(after:)) ?? text.startIndex
            RuleText.insert(rules, at: start, in: &text)
            outcome = .added
            return true
        }
        return outcome
    }

    /// - Returns: how many were found.
    func replace(_ edits: [(old: String, new: String)], in name: String) throws -> Int {
        var done = 0
        try amend(name) { text in
            done = RuleText.replace(edits, in: &text)
            return done > 0
        }
        return done
    }
}
