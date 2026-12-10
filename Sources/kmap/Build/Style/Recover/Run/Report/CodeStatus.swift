import Foundation

enum CodeStatus: String {
    /// 2 or more agreeing identifications and a rule line: in the sheet.
    case resolved
    /// 1 clean identification: in the sheet, flagged for review.
    case singleWitness = "single-witness"
    /// Witnesses agree but no default rule emits the meaning; decided by hand.
    case noRule = "no-rule"
    /// Witnesses disagree beyond the threshold; decided by hand.
    case mixed
    /// Nothing identified on the ground searched.
    case noEvidence = "no-evidence"
}
