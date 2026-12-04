import Foundation

/// A `resolution` lands on the coarsest level with at least as many bits, so a step is a rung and
/// not a bit.
struct ZoomRungs {
    /// Finest first, as in `--levels`.
    let bits: [Int]

    /// `0:24, 1:23, ...`. What cannot be read is left out.
    init(levels: String) {
        bits = levels.split(separator: ",").compactMap { entry in
            entry.split(separator: ":").last.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        }
    }

    var isEmpty: Bool { bits.isEmpty }

    /// Nil where no rung is fine enough, and the rule draws nowhere.
    func rung(forResolution resolution: Int) -> Int? {
        bits.lastIndex { $0 >= resolution }
    }

    /// A move past either end stops there.
    func resolution(atRung rung: Int) -> Int? {
        guard !bits.isEmpty else { return nil }
        return bits[max(0, min(bits.count - 1, rung))]
    }

    static func shortScale(bits: Int) -> String? {
        scale(bits: bits)?.replacingOccurrences(of: " ", with: "")
    }

    /// 24 to 21 as measured on a GPSMAP 67; the others are the next steps of its scale bar.
    static func scale(bits: Int) -> String? {
        switch bits {
        case 24: return t("≈300 m")
        case 23: return t("≈600 m")
        case 22: return t("≈1.2 km")
        case 21: return t("≈3 km")
        case 20: return t("≈4 km")
        case 19: return t("≈5 km")
        case 18: return t("≈8 km")
        case 17: return t("≈12 km")
        case 16: return t("≈20 km")
        default: return nil
        }
    }
}
