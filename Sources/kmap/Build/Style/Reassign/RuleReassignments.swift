import Foundation

/// The rules a person moved, in the format of the shipped substitutions and applied by the same
/// code. One that no longer matches is logged.
enum RuleReassignments {
    private static let header = """
        # Type reassignments you have made.
        #
        # A rule here moves one thing from the Garmin type code mkgmap's own style puts it
        # on to a different one. The format is kmap's usual exact-line substitution: '@@'
        # names the rule file, '-' is the line as mkgmap writes it, '+' is what it becomes.
        # A '-' line that no longer matches the installed mkgmap is reported in the build
        # log rather than silently skipped.
        #
        # Safe to edit by hand, and safe to delete: deleting a block simply puts that rule
        # back where mkgmap had it.

        """

    static var file: URL { Paths.root.appendingPathComponent("reassignments.txt") }

    /// - Parameter file: for tests.
    static func text(in file: URL = RuleReassignments.file) -> String {
        (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    /// `text` for a change or a build, empty without a file. Throws for one that does not read, as
    /// a new one in its place would lose every entry.
    static func readable(_ file: URL = RuleReassignments.file) throws -> String {
        guard FileTools.exists(file) else { return "" }
        let data: Data
        do { data = try Data(contentsOf: file) } catch {
            throw RuleReassignmentError.failed(error.localizedDescription)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw RuleReassignmentError.failed(
                t("%@ is not UTF-8 text, so it is left as it is", PathText.display(file))
            )
        }
        return text
    }

    static func entries(in file: URL = RuleReassignments.file) -> [SubstitutionEntry] {
        SubstitutionSheet.parse(text(in: file))
    }

    /// Part of the identity of the rules, so a new reassignment makes them again.
    static func fingerprint(in file: URL = RuleReassignments.file) -> String {
        let list = entries(in: file)
        guard !list.isEmpty else { return "" }
        let text = list.map { $0.file + $0.old.joined() + $0.new.joined() }.joined()
        return "+reassign-\(list.count)-" + String(FNV1a.hash(text.utf8) & 0xFF_FFFF, radix: 16)
    }

    static func add(
        _ reassignment: RuleReassignment,
        to file: URL = RuleReassignments.file
    ) throws {
        try alone(with: file) { try append(reassignment, to: file) }
    }

    /// Only its own lines: the comments are the user's.
    static func remove(_ entry: SubstitutionEntry, from file: URL = RuleReassignments.file) throws {
        try alone(with: file) { try takeOut(entry, of: file) }
    }

    /// Keeps other runs out while the file is read and written.
    private static func alone(with file: URL, _ body: () throws -> Void) throws {
        Folders.ensure(Paths.locks)
        try FileLock.holding(FolderLock.url("reassignments-", for: file), body)
    }

    private static func append(_ reassignment: RuleReassignment, to file: URL) throws {
        // Of 2 entries of a rule file with the same `-` line the second would find nothing.
        let old = reassignment.oldLines
        var body = try readable(file)
        guard !SubstitutionSheet.parse(body).contains(where: { $0.file == reassignment.file && $0.old == old }) else {
            throw RuleReassignmentError.alreadyMoved(old.first ?? "")
        }
        if body.isEmpty { body = header }
        // A hand edit may have changed the line ends.
        let newline = newline(of: body)
        var block = ["", "@@ \(reassignment.file)"]
        block += old.map { "- " + $0 }
        block += reassignment.newLines.map { "+ " + $0 }
        body += block.dropFirst().reduce(block[0]) { $0 + newline + $1 } + newline
        try write(body, to: file)
    }

    private static func takeOut(_ entry: SubstitutionEntry, of file: URL) throws {
        let text = try readable(file)
        var lines = TextLines.keepingTrailingBlank(text)
        let located = SubstitutionSheet.located(in: lines)
        guard let at = located.firstIndex(where: { $0.entry == entry }) else { return }
        var going = Set(located[at].lines)
        // A block can hold several.
        if let header = located[at].header, located.filter({ $0.header == header }).count == 1 { going.insert(header) }
        for index in going.sorted(by: >) { lines.remove(at: index) }
        try write(lines.joined(separator: newline(of: text)), to: file)
    }

    private static func newline(of text: String) -> String {
        text.contains("\r\n") ? "\r\n" : "\n"
    }

    private static func write(_ body: String, to file: URL) throws {
        Folders.ensure(file.deletingLastPathComponent())
        do {
            try FileTools.write(body, to: file)
        } catch {
            throw RuleReassignmentError.failed(error.localizedDescription)
        }
    }
}
