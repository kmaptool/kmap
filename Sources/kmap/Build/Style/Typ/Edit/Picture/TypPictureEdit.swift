import Foundation

/// Replaces the picture of a section.
enum TypPictureEdit {
    /// - Parameter tag: nil is the day picture.
    static func setPicture(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        to block: XpmBlock,
        tag: String? = nil
    ) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        guard let range = TypPictureLines.range(in: source, section: section, tag: tag) else {
            throw TypEditError.noPicture(code)
        }
        var lines = source.lines
        lines.replaceSubrange(range, with: TypPictureLines.rendered(block, over: range, in: lines))
        return lines.joined(separator: "\n")
    }
}
