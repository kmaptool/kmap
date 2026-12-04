import Foundation

/// 1 line per kind, which the hide catalogue needs, and wireless as Wi-Fi.
struct InternetAccessPass: RulePass {
    private static let yes =
        "internet_access=yes {name 'Internet ${name}' | 'Internet'} [0x2f12 resolution 24 continue]"
    private static let rest = "internet_access=* & internet_access!=no & internet_access!=yes"

    func apply(to files: RuleFiles, log: Log) throws {
        let wireless = ["wlan", "wifi"]
        let split = try files.amend("points") { text in
            guard text.contains(Self.yes), text.contains(Self.rest + "\n") else { return false }
            let rules = wireless.map {
                "internet_access=\($0) {name 'Wi-Fi ${name}' | 'Wi-Fi'} [0x2f12 resolution 24 continue]\n"
            }
            text = text.replacingOccurrences(of: Self.yes, with: rules.joined() + Self.yes)
            text = text.replacingOccurrences(
                of: Self.rest + "\n",
                with: Self.rest + wireless.map { " & internet_access!=\($0)" }.joined() + "\n"
            )
            return true
        }
        if split { log.append("internet access drawn as Wi-Fi where it is, 1 hideable rule per kind") }
    }
}
