import Foundation

/// The picture of a type in the pixel editor, with the rules of its format and the undo steps.
struct PixelDrawing {
    /// Each step is a copy of the picture.
    private static let mostSteps = 64
    private static var trueColourIsKept: PixelChange {
        .refused(t("a true-colour drawing cannot be edited here"))
    }

    let kind: MapElementKind
    private(set) var halves: PixelHalves
    private(set) var showsNight = false

    private var saved: PixelHalves
    private var steps: [(halves: PixelHalves, showsNight: Bool)] = []

    init?(_ section: TypSection) {
        guard let picture = section.picture ?? NewPattern.picture(for: section), picture.hasValidSize else {
            return nil
        }
        kind = section.kind
        halves = PixelHalves(
            day: picture,
            night: section.nightXpm.flatMap { $0.hasValidSize && !$0.isSolid ? $0 : nil }
        )
        saved = halves
    }

    /// The visible half.
    private(set) var shown: XpmBlock {
        get { showsNight ? halves.night ?? halves.day : halves.day }
        set { if showsNight { halves.night = newValue } else { halves.day = newValue } }
    }

    var isDirty: Bool { halves != saved }
    /// The size of a pattern is fixed.
    var canResize: Bool { kind == .point }
    /// A pattern has exactly 4 colours.
    var canAddColour: Bool { kind == .point }
    var canShowNight: Bool { kind == .point }

    /// The night of a point has the pixels of the day.
    private var isNightOfDay: Bool { showsNight && !halves.isNightApart }

    private var trueColourRefusal: PixelChange? { shown.isTrueColour ? Self.trueColourIsKept : nil }

    // MARK: Changes

    /// - Parameter remembering: false for the rest of a stroke, which is undone as a whole.
    mutating func paint(x: Int, y: Int, with index: Int, remembering: Bool = true) -> PixelChange {
        if let refusal = trueColourRefusal { return refusal }
        guard (0..<shown.width).contains(x), (0..<shown.height).contains(y), shown.palette.indices.contains(index)
        else { return .none }
        guard !isNightOfDay else {
            return .note(t("night shares the day drawing — change its colours, not its pixels"))
        }
        // A pattern has 1 bit per pixel, so the night colours are of the same pixels.
        guard kind == .point || index < 2 else {
            return .refused(
                t("a pattern is painted with its day ink and background — the night pair colours the same pixels")
            )
        }
        var grid = PixelGrid(shown)
        guard grid.rows[y][x] != index else { return .none }
        if remembering { remember() }
        grid.rows[y][x] = index
        shown = grid.picture(like: shown)
        return .made()
    }

    mutating func addColour(_ text: String) -> PixelChange {
        guard canAddColour else {
            return .refused(
                t("a pattern has an ink and a background, by day and by night — change one with c")
            )
        }
        if let refusal = trueColourRefusal { return refusal }
        guard !isNightOfDay else {
            return .refused(t("night shares the day drawing — add the colour by day, then change it here"))
        }
        guard let colour = TypedColour(text) else { return .refused(t("%@ is not a #RRGGBB colour", text)) }
        let used = Set(shown.palette.map(\.key))
        // The key width is that of the file.
        guard shown.charsPerPixel == 1, let key = XpmKey.alphabet.first(where: { !used.contains(String($0)) }) else {
            return .refused(t("this picture has no room for another colour"))
        }
        remember()
        shown = shown.adding((key: String(key), colour: colour.value))
        return .made(t("added %@ — it paints nothing until you use it", colour.value ?? t("none")))
    }

    mutating func changeColour(_ index: Int, to text: String) -> PixelChange {
        if let refusal = trueColourRefusal { return refusal }
        guard let old = shown.palette[safe: index] else { return .none }
        guard let colour = TypedColour(text) else { return .refused(t("%@ is not a #RRGGBB colour", text)) }
        let kept = colour.value.flatMap { TypColourEdit.keepingAlpha($0, typed: text, of: old.colour) }
        let changed = shown.replacingColour(at: index, with: kept)
        // mkgmap would refuse them at the next build.
        if kind != .point, let refusal = TypColourRules.refusal(of: changed.colours) {
            return .refused(refusal.localizedDescription)
        }
        remember()
        shown = changed
        return .made()
    }

    mutating func resize(_ text: String) -> PixelChange {
        guard let size = PixelSize(text) else {
            return .refused(t("write it as 20x20, or one number for a square"))
        }
        guard size.isAllowed else {
            return .refused(t("between 1 and %d — %@", PixelSize.mostSide, PixelSize.rule))
        }
        if halves.day.isTrueColour || halves.night?.isTrueColour == true { return Self.trueColourIsKept }
        let day = halves.day
        guard size.width != day.width || size.height != day.height else { return .none }
        guard let resized = halves.resized(to: size) else {
            return .refused(t("this picture has no room for another colour"))
        }
        remember()
        halves = resized
        let name = "\(size.width)×\(size.height)"
        return .made(
            size.width < day.width || size.height < day.height
                ? t("cropped to %@ — u puts it back", name) : t("grown to %@, the new ground clear", name)
        )
    }

    /// A missing night starts as a copy of the day.
    mutating func toggleNight() -> PixelChange {
        if showsNight {
            showsNight = false
            return .made()
        }
        guard halves.night != nil else {
            if let refusal = trueColourRefusal { return refusal }
            remember()
            halves.night = halves.day
            showsNight = true
            return .made(t("night started from the day drawing — change its colours, then save"))
        }
        halves = halves.joined
        showsNight = true
        return .made(
            halves.isNightApart
                ? t("night: drawn apart from the day, kept as it is") : t("night: the same drawing, its own colours")
        )
    }

    /// Shows the half of the change.
    mutating func undo() -> PixelChange {
        guard let step = steps.popLast() else { return .note(t("nothing to undo")) }
        halves = step.halves
        showsNight = step.showsNight
        return .made()
    }

    mutating func markSaved(_ written: PixelHalves) {
        halves = written
        saved = written
        steps.removeAll()
    }

    private mutating func remember() {
        steps.append((halves, showsNight))
        if steps.count > Self.mostSteps { steps.removeFirst() }
    }
}
