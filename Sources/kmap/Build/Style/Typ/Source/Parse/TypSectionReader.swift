import Foundation

/// Entry by entry, as in mkgmap: the later line wins.
struct TypSectionReader {
    let kind: MapElementKind
    private var comments: [String]
    private var labels: [(language: Int, text: String)] = []
    private var fontStyle: String?
    private var dayLabelColour: String?
    private var nightLabelColour: String?
    private var lineWidth: Int?
    private var borderWidth: Int?
    private var usesOrientation = false
    private var xpm: XpmBlock?
    private var dayXpm: XpmBlock?
    private var nightXpm: XpmBlock?
    private var type: Int?
    /// Nil where neither `SubType=` nor a `Type=` of 0x100 or more has set it.
    private var subtype: Int?

    /// - Parameter leadingComments: those above the header.
    init(kind: MapElementKind, leadingComments: [String]) {
        self.kind = kind
        comments = leadingComments
    }

    /// `Type=0x2f` is the point 0x2f00. A line or polygon is its type alone, or with the subtype
    /// where it has one.
    private var code: Int? {
        guard let type else { return nil }
        guard let subtype = subtype ?? (kind == .point ? 0 : nil) else { return type }
        return (type << 8) | subtype
    }

    mutating func read(_ body: [String]) {
        var i = 0
        while i < body.count {
            let line = body[i].trimmingCharacters(in: .whitespaces)
            i += 1
            if line.hasPrefix(";") {
                comments.append(line)
            } else if let (key, value) = TypSyntax.keyValue(line) {
                let key = key.uppercased()
                if ["XPM", "DAYXPM", "NIGHTXPM"].contains(key) {
                    let (block, next) = XpmReader.read(header: value, following: body, from: i)
                    take(block, tag: key)
                    i = next
                } else {
                    take(value, key: key)
                }
            }
        }
    }

    /// Nil for a section without a type.
    func section(lines: Range<Int>) -> TypSection? {
        guard let code else { return nil }
        return TypSection(
            kind: kind,
            code: code,
            lines: lines,
            comments: comments,
            labels: labels,
            fontStyle: fontStyle,
            dayLabelColour: dayLabelColour,
            nightLabelColour: nightLabelColour,
            lineWidth: lineWidth,
            borderWidth: borderWidth,
            usesOrientation: usesOrientation,
            xpm: xpm,
            dayXpm: dayXpm,
            nightXpm: nightXpm
        )
    }

    private mutating func take(_ value: String, key: String) {
        switch key {
        case "TYPE":
            guard let number = TypNumber.decoded(value) else { return }
            type = number >= 0x100 ? number >> 8 : number & 0xFF
            if number >= 0x100 { subtype = number & 0xFF }
        case "SUBTYPE": if let number = TypNumber.decoded(value) { subtype = number & 0xFF }
        case "STRING": labels.append(TypSyntax.label(in: value))
        case "FONTSTYLE": fontStyle = value
        case "DAYCUSTOMCOLOR": dayLabelColour = value
        case "NIGHTCUSTOMCOLOR": nightLabelColour = value
        case "LINEWIDTH": lineWidth = TypNumber.decoded(value)
        case "BORDERWIDTH": borderWidth = TypNumber.decoded(value)
        case "USEORIENTATION": usesOrientation = value.hasPrefix("Y")
        default: break
        }
    }

    /// mkgmap takes the `Xpm=` and `DayXpm=` of a point alike, and only the `Xpm=` of a line or polygon.
    private mutating func take(_ block: XpmBlock?, tag: String) {
        switch tag {
        case "XPM":
            xpm = block
            if kind == .point { dayXpm = nil }
        case "DAYXPM" where kind == .point:
            dayXpm = block
            xpm = nil
        case "NIGHTXPM" where kind == .point: nightXpm = block
        default: break
        }
    }
}
