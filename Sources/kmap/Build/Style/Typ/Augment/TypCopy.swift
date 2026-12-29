import Foundation

/// The TYP of a build while it is made: its text and what was done to it.
struct TypCopy {
    /// With LF alone.
    private let original: String
    /// In a page that kmap has no table for.
    private let byteForByte: Bool
    private let trips: Bool
    private(set) var text: String
    private(set) var themeNote: String?
    private var marks = TypMarks()
    private var woodsLaidOver = false
    private var lifted: OpenGround?
    private var addedAny = false

    init(_ data: Data) {
        let read = TypText(decoding: [UInt8](data))
        byteForByte = read.byteForByte
        original = TextLines.keepingTrailingBlank(read.text).joined(separator: "\n")
        trips = MkgmapCharsetProbe.fails(on: original)
        text = TypNightEdit.givingNightOnlyPointsADay(
            DrawOrderTable.withoutTrailingNotes(trips ? MkgmapCharsetProbe.mended(original) : original)
        )
    }

    /// True where mkgmap would read the original in another way, or the text has changed.
    var isNeeded: Bool {
        !marks.wanted.isEmpty || text != original || trips
            || !(byteForByte || original == TypEncoder.declaringUTF8IfNeeded(original))
    }

    /// Before the marks are added.
    mutating func keep(_ theme: TypTheme) {
        guard theme != .all else { return }
        let pass = TypThemeEdit.keeping(theme, in: text)
        text = pass.text
        themeNote =
            pass.elements > 0
            ? "packed \(theme.rawValue) colours only — \(pass.elements) element(s)"
            : "nothing to change: this TYP names no night colours"
    }

    /// A mark on a number that the style draws, as 0x0d for a pedestrian street, moves to a free one.
    mutating func mark(in source: TypSource, rules: URL?) {
        marks = TypMarks(in: source, rules: rules)
    }

    mutating func layWoodsOverTints() {
        var lines = text.components(separatedBy: "\n")
        woodsLaidOver = DrawOrderLayers.layWoodsOverTints(
            &lines,
            tints: GroundLayers.tints,
            woods: GroundLayers.woods,
            covers: GroundLayers.openCovers
        )
        if woodsLaidOver { text = lines.joined(separator: "\n") }
    }

    /// For a glade under a wood drawn across it.
    mutating func liftOpenGround(in source: TypSource, rules: URL?) {
        lifted = OpenGround(in: source, rules: rules, moved: marks.moved)
        guard let ground = lifted else { return }
        var lines = text.components(separatedBy: "\n")
        if DrawOrderLayers.layOverWoods(&lines, lifted: ground.levels, woods: GroundLayers.woods) {
            text = lines.joined(separator: "\n")
        } else {
            lifted = nil
        }
    }

    /// Of the marks and of the open ground, under a note.
    mutating func appendSections(from typURL: URL, theme: TypTheme) {
        let sections = marks.sections(byteForByte: byteForByte) + (lifted?.sections(byteForByte: byteForByte) ?? [])
        guard !sections.isEmpty else { return }
        addedAny = true
        if !text.hasSuffix("\n") { text += "\n" }
        let rule = "; " + String(repeating: "-", count: 74) + "\n"
        text += "\n" + rule
        text += "; Added by kmap for this build. Not part of \(typURL.lastPathComponent);\n"
        text += "; the file you own is untouched.\n"
        text += rule + "\n" + sections.joined(separator: "\n\n")
        if !text.hasSuffix("\n") { text += "\n" }
        // The added ones in the same theme too.
        text = TypThemeEdit.keeping(theme, in: text).text
    }

    func written(from typURL: URL, into folder: URL) -> AugmentedTyp {
        let copy = folder.appendingPathComponent(typURL.lastPathComponent)
        // The copy has the name of the original and would overwrite it.
        guard copy.standardizedFileURL != typURL.standardizedFileURL else {
            return AugmentedTyp(
                url: typURL,
                theme: themeNote,
                refusal: "\(typURL.lastPathComponent) sits where the build writes its own copy, so it is used"
                    + " as it is — kmap will not write over a TYP you own"
            )
        }
        Folders.ensure(folder)
        removeSharedCopies(unlessIn: folder, orOf: typURL)
        do {
            // By its CodePage line mkgmap would garble the Cyrillic of the marks.
            try FileTools.write(TypEncoder.bytes(of: text, declaring: true, byteForByte: byteForByte), to: copy)
        } catch {
            return AugmentedTyp(
                url: typURL,
                refusal: "the build's copy of \(typURL.lastPathComponent) could not be written"
                    + " (\(ErrorWords.of(error))), so it is used as it is, without marks or theme"
            )
        }
        return AugmentedTyp(
            url: copy,
            added: addedAny ? marks.notes : [],
            theme: themeNote,
            moved: marks.moved,
            woodsLaidOver: woodsLaidOver,
            shapeLift: lifted?.option
        )
    }

    /// A build would take old copies in the shared folder by their name.
    private func removeSharedCopies(unlessIn folder: URL, orOf typURL: URL) {
        let shared = TypAugment.directory
        let isStyle = typURL.standardizedFileURL.path.hasPrefix(shared.standardizedFileURL.path)
        if folder != shared, !isStyle { FileTools.removeIfPresent(shared) }
    }
}
