import Foundation

/// Shared by the pass that writes them and the hide catalogue, which finds them by their text.
enum BarrierRules {
    static let note =
        "# kmap: one rule per context, so each can be hidden on"
        + " its own, and one per group, so each wears its own number."

    /// Together the list of the stock rule.
    static let groups = [
        BarrierGroup(
            barriers: "barrier=gate | barrier=swing_gate | barrier=kissing_gate | barrier=stile"
                + " | barrier=cycle_barrier",
            code: 0x3200
        ),
        BarrierGroup(barriers: "barrier=lift_gate", code: 0x3201),
        BarrierGroup(barriers: "barrier=bollard | barrier=block | barrier=bus_trap", code: 0x3202)
    ]

    /// Marked as `kmap:on` by the annotate pass; nil for the rest.
    static let contexts: [String?] = ["path", "minor", "fence", nil]

    static func rule(for group: BarrierGroup, context: String?) -> String {
        condition(group, context: context) + "\n" + action(group)
    }

    /// No 2 contexts meet, or another rule would draw a hidden barrier.
    static func condition(_ group: BarrierGroup, context: String?) -> String {
        "(\(group.barriers))"
            + (context.map { " & kmap:on=\($0)" } ?? contexts.compactMap { $0 }.map { " & kmap:on!=\($0)" }.joined())
    }

    static func action(_ group: BarrierGroup) -> String {
        "    {add name='${barrier|subst:\"_=> \"}'} [\(TypeMeaning.hex(group.code)) resolution 24]"
    }
}
