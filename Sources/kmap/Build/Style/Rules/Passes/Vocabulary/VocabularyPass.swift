import Foundation

/// Meanings that shared a number, each on 1 of its own. A palette without the new number keeps the
/// old (`OldNumberFallback`).
struct VocabularyPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        var done: [String] = []
        for rule in RenumberedRule.all where try files.replace([(rule.old, rule.new)], in: rule.file) > 0 {
            done.append(rule.name)
        }
        for layer in AddedLayer.all
        where try files.insertBeforeFinalize(layer.text, marked: layer.marker, into: layer.file) {
            done.append(layer.name)
        }
        if !done.isEmpty { log.append("drawn vocabulary widened: \(done.joined(separator: ", "))") }
    }
}
