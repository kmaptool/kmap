import Foundation

/// Every check on 1 map.
struct MapReport {
    let url: URL
    var findings: [MapFinding] = []

    var failed: Bool { findings.contains { $0.level == .fail } }
    var warned: Bool { findings.contains { $0.level == .warn } }
}
