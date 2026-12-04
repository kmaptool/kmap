import Foundation

/// The stock barrier rule split by what it stands on, so each can be hidden, and by number.
struct BarrierSplitPass: RulePass {
    private static let stock = """
        barrier=bollard | barrier=bus_trap | barrier=gate | barrier=block | barrier=cycle_barrier |
            barrier=stile | barrier=kissing_gate | barrier=lift_gate | barrier=swing_gate
            {add name='${barrier|subst:"_=> "}'} [0x3200 resolution 24]
        """

    func apply(to files: RuleFiles, log: Log) throws {
        let split = BarrierRules.contexts.flatMap { context in
            BarrierRules.groups.map { BarrierRules.rule(for: $0, context: context) }
        }
        let rules = ([BarrierRules.note] + split).joined(separator: "\n")
        guard try files.replace([(Self.stock, rules)], in: "points") > 0 else { return }
        log.append("barrier rule split by context and into gates, booms and bollards")
    }
}
