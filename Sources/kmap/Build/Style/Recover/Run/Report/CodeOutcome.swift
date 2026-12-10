import Foundation

struct CodeOutcome {
    let kind: ElementKind
    let type: Int
    var witnesses: Int
    var elements: Int
    var unmatched: Int
    var ambiguous: Int
    var meaning: String
    var status: CodeStatus
    /// The resolutions the code was seen at. A second vocabulary for the zoomed-out levels shows
    /// here.
    var resolutions: [Int: Int] = [:]
    var meant = 0

    /// The zooms as `res 16` or a range of them; nil where nothing was recorded.
    var zooms: String? {
        guard let low = resolutions.keys.min(), let high = resolutions.keys.max()
        else { return nil }
        return low == high ? "res \(low)" : "res \(low)–\(high)"
    }
}
