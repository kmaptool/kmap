struct TypElementDecoder {
    private typealias Label = (labels: [(language: Int, text: String)], font: TypFontInfo)

    let data: [UInt8]
    let kind: MapElementKind
    let offset: Int
    let codePage: Int

    /// The reading that ends at `length`. Else the most likely one, or an empty element, both
    /// marked inexact, as the index has the element.
    func decode(length: Int) -> TypElement? {
        guard offset >= 0, offset < data.count else { return nil }
        let counts = colourCounts()
        for count in counts {
            var cursor = TypCursor(data, at: offset)
            if let element = try? body(from: &cursor, colours: count), cursor.position - offset == length {
                return element
            }
        }
        var cursor = TypCursor(data, at: offset)
        var inexact = (try? body(from: &cursor, colours: counts[0])) ?? element()
        inexact.exact = false
        return inexact
    }

    /// The possible counts of colours, the most likely first. In `ColourInfo.getColourScheme` bit 3
    /// is a bitmap, bit 0 is 4 colours instead of 2, bits 1 and 2 are the transparent slots. 2
    /// solid colours have scheme 7, which is 4 with both backgrounds transparent.
    private func colourCounts() -> [Int] {
        if kind == .point { return [0] }
        let first = Int(data[offset])
        let hasBitmap = kind == .line ? (first >> 3) & 7 > 0 : first & 8 != 0
        if first & 1 != 0 { return [4] }
        if hasBitmap { return [2] }
        return kind == .line ? [2, 1] : [1, 2]
    }

    private func body(from cursor: inout TypCursor, colours: Int) throws -> TypElement {
        switch kind {
        case .point: return try point(from: &cursor)
        case .line: return try line(from: &cursor, colours: colours)
        case .polygon: return try polygon(from: &cursor, colours: colours)
        }
    }

    private func polygon(from cursor: inout TypCursor, colours count: Int) throws -> TypElement {
        let flags = cursor.u1()
        let hasBitmap = flags & 8 != 0
        let colours = try cursor.colours(transparency(scheme: flags & 7, count: count))
        let bitmap = hasBitmap ? try cursor.pattern(height: 32) : nil
        let label = try label(from: &cursor, hasLabels: flags & 0x10 != 0, hasFont: flags & 0x20 != 0)
        if flags & 0x40 != 0 { _ = try cursor.raw(colours.compactMap { $0 }.count) }
        if flags & 0x80 != 0 { _ = try cursor.raw(4) }
        return element(colours: colours, bitmap: bitmap, bitmapHeight: hasBitmap ? 32 : 0, label: label)
    }

    private func line(from cursor: inout TypCursor, colours count: Int) throws -> TypElement {
        let first = cursor.u1()
        let flags = cursor.u1()
        guard first & 0x80 == 0, flags & 0xE8 == 0 else { throw TypReadError.truncated }
        let scheme = first & 7
        let height = (first >> 3) & 7
        let hasBitmap = height > 0
        let colours = try cursor.colours(transparency(scheme: scheme, count: count))

        var bitmap: [[Int]]?
        var width: Int?
        var border: Int?
        if hasBitmap {
            bitmap = try cursor.pattern(height: height)
            // 32 bytes more, only of the extended trail types of Garmin.
            if first & 0x40 != 0 { _ = try cursor.raw(32) }
        } else {
            let own = cursor.u1()
            width = own
            border = scheme & 0xFE == 6 ? 0 : (cursor.u1() - own) / 2
        }
        let label = try label(from: &cursor, hasLabels: flags & 1 != 0, hasFont: flags & 4 != 0)
        if !hasBitmap, first & 0x40 != 0 { _ = try cursor.raw(colours.compactMap { $0 }.count) }
        if flags & 0x10 != 0 { _ = try cursor.raw(2) }
        return element(
            colours: colours,
            bitmap: bitmap,
            bitmapHeight: height,
            label: label,
            widths: (width, border),
            // The flag is for a line without it.
            usesOrientation: flags & 2 == 0
        )
    }

    private func point(from cursor: inout TypCursor) throws -> TypElement {
        let flags = cursor.u1()
        let image = TypPointImageReader(width: cursor.u1(), height: cursor.u1())
        let day = try image.read(from: &cursor)
        let night = flags & 2 != 0 ? try image.read(from: &cursor) : nil
        let label = try label(from: &cursor, hasLabels: flags & 4 != 0, hasFont: flags & 8 != 0)
        return element(images: (day, night), label: label)
    }

    private func label(from cursor: inout TypCursor, hasLabels: Bool, hasFont: Bool) throws -> Label {
        let labels = hasLabels ? try cursor.labels(codePage: codePage) : []
        return (labels, hasFont ? try TypFontInfo(from: &cursor) : TypFontInfo())
    }

    /// By slot, as in `TypElement.colours`. A transparent one is not stored.
    private func transparency(scheme: Int, count: Int) -> [Bool] {
        switch count {
        case 4: return [false, scheme & 2 != 0, false, scheme & 4 != 0]
        case 2: return [false, scheme & 2 != 0]
        default: return Array(repeating: false, count: count)
        }
    }

    private func element(
        colours: [String?] = [],
        bitmap: [[Int]]? = nil,
        bitmapHeight: Int = 0,
        images: (day: TypPointImage?, night: TypPointImage?) = (nil, nil),
        label: Label = ([], TypFontInfo()),
        widths: (line: Int?, border: Int?) = (nil, nil),
        usesOrientation: Bool = false
    ) -> TypElement {
        TypElement(
            kind: kind,
            type: 0,
            subtype: 0,
            colours: colours,
            bitmap: bitmap,
            bitmapHeight: bitmapHeight,
            dayImage: images.day,
            nightImage: images.night,
            labels: label.labels,
            fontStyle: label.font.style,
            dayLabelColour: label.font.day,
            nightLabelColour: label.font.night,
            lineWidth: widths.line,
            borderWidth: widths.border,
            usesOrientation: usesOrientation,
            exact: true
        )
    }
}
