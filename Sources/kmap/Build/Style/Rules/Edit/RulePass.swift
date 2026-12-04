import Foundation

/// 1 change of the rules, made once over a new rule set.
protocol RulePass {
    func apply(to files: RuleFiles, log: Log) throws
}
