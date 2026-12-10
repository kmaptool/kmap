import Foundation

/// What 1 extract said of 1 element, ranked: the best answer stands, and a name beats a doubt.
enum EvidenceMatch: UInt8 {
    case unmatched = 0
    case ambiguous = 1
    case matched = 2
}
