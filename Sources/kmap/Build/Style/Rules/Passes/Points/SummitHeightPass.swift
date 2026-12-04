import Foundation

/// Heights in metres, which the stock style turns into feet.
struct SummitHeightPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        guard try files.replace([("${ele|height:m=>ft|def:}", "${ele|def:}")], in: "points") > 0 else { return }
        log.append("summit heights relabelled in metres")
    }
}
