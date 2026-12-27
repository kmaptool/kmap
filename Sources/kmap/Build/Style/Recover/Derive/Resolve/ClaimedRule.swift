import Foundation

/// A rule line and every code claiming it: casing, fill and a low-zoom stroke are 3 layers of 1
/// rule.
struct ClaimedRule {
    let kind: ElementKind
    let lines: [DefaultRuleLine]
    var codes: [CodeClaim] = []
}
