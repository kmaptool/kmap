import Foundation

/// The rules a person moved, in the format of the shipped substitutions and applied by the same
/// code, so one that no longer matches is said in the log.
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

    static func entries(in file: URL = RuleReassignments.file) -> [SubstitutionEntry] {
        SubstitutionSheet.parse(text(in: file))
    }

    static func isEmpty(in file: URL = RuleReassignments.file) -> Bool {
        entries(in: file).isEmpty
    }

    /// Part of the identity of the rules, so a new reassignment makes them again.
    static func fingerprint(in file: URL = RuleReassignments.file) -> String {
        let list = entries(in: file)
        guard !list.isEmpty else { return "" }
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in list.map({ "\($0.file)\($0.old.joined())\($0.new.joined())" })
            .joined().utf8
        {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return "+reassign-\(list.count)-" + String(hash & 0xFFFFFF, radix: 16)
    }

    static func add(
        _ reassignment: RuleReassignment,
        to file: URL = RuleReassignments.file
    ) throws {
        // Of 2 entries with the same `-` line the second would find nothing.
        let old = reassignment.oldLines
        guard !entries(in: file).contains(where: { $0.old == old }) else {
            throw RuleReassignmentError.alreadyMoved(old.first ?? "")
        }

        // Written over, every entry in it would go.
        if FileTools.exists(file), (try? String(contentsOf: file, encoding: .utf8)) == nil {
            throw RuleReassignmentError.failed(t("%@ is not UTF-8 text, so it is left as it is", Paths.display(file)))
        }
        var body = text(in: file)
        if body.isEmpty { body = header }
        // A hand edit may have changed the line ends.
        let newline = newline(of: body)
        var block = ["", "@@ \(reassignment.file)"]
        block += old.map { "- " + $0 }
        block += reassignment.newLines.map { "+ " + $0 }
        body += block.dropFirst().reduce(block[0]) { $0 + newline + $1 } + newline
        try write(body, to: file)
    }

    /// Only its own lines go: the comments are the user's.
    static func remove(_ entry: SubstitutionEntry, from file: URL = RuleReassignments.file) throws {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return }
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
        Paths.ensure(file.deletingLastPathComponent())
        do {
            try FileTools.write(body, to: file)
        } catch {
            throw RuleReassignmentError.failed(error.localizedDescription)
        }
    }
}
