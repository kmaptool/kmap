/// What their style shows for a number.
enum TheirLook {
    case picture
    /// Drawn with nothing.
    case blank
    /// No section in the TYP: the receiver draws it by the number.
    case device

    init(_ kind: MapElementKind, _ code: Int, in typ: TypSource?) {
        if let typ {
            let section = typ.section(kind, code)
            // A blank icon is the name alone.
            let isPicture = kind == .point || PortCoverage.draws(section)
            self = section == nil ? .device : isPicture ? .picture : .blank
        } else {
            self = .picture
        }
    }

    /// Whether pictures are the look of what is seen bare too: most of it must have one.
    static func isPicture(seen pictures: Double, bare: Double) -> Bool {
        pictures > 0 && pictures >= PortThresholds.most * bare
    }
}
