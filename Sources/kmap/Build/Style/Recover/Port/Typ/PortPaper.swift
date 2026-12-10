import Foundation

enum PortPaper {
    /// The ground where their style paints none: a fenix draws land without a fill black.
    static let paper = "#F4F4F0"
    static let paperAtNight = "#40403D"
    static let seaBlue = "#50A8F8"
    static let seaBlueAtNight = "#004C90"

    static let darkBelow = 0.5

    /// Most of its lines and polygons have night colours: the ground follows, or the 2 clash.
    static func paintsNight(_ typ: TypSource) -> Bool {
        let painted = typ.sections.filter { $0.kind != .point && $0.xpm != nil }
        guard !painted.isEmpty else { return false }
        return painted.filter { !$0.colourSlots.night.isEmpty }.count * 2 > painted.count
    }

    /// A style made for the dark has dark colours by day, as a TYP has no night-only mode: light
    /// paper would show as holes.
    static func drawsDark(_ typ: TypSource) -> Bool {
        let fills = typ.sections.filter { $0.kind == .polygon }
            .compactMap { $0.xpm?.dominantColour ?? $0.xpm?.colours.first ?? nil }
        guard !fills.isEmpty else { return false }
        return fills.filter { brightness(of: $0) < darkBelow }.count * 2 > fills.count
    }

    static func brightness(of colour: String) -> Double {
        let hex = colour.hasPrefix("#") ? String(colour.dropFirst()) : colour
        guard hex.count == 6 || hex.count == 8, let value = Int(hex.prefix(6), radix: 16) else { return 1 }
        let r = Double((value >> 16) & 0xff), g = Double((value >> 8) & 0xff)
        let b = Double(value & 0xff)
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255
    }
}
