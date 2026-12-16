import XCTest

@testable import kmap

class NodeRunTestCase: PBFTestCase {
    /// `doubling` gives every tag strings of its own.
    func run(of nodes: [PBFNode], doubling: Bool = false) -> NodeRun {
        var run = NodeRun()
        var place: [String: Int32] = [:]
        func local(_ word: String) -> Int32 {
            if !doubling, let known = place[word] { return known }
            run.strings.append(word)
            place[word] = Int32(run.strings.count - 1)
            return Int32(run.strings.count - 1)
        }
        for node in nodes {
            for (key, value) in node.tags {
                let keyPlace = local(key), valuePlace = local(value)
                run.tags.append(keyPlace)
                run.tags.append(valuePlace)
            }
            run.append(node.id, node.lat, node.lon)
        }
        return run
    }

    func sampleNodes(_ range: Range<Int>) -> [PBFNode] {
        range.map { i in
            var tags: [(String, String)] = []
            if i % 3 == 0 { tags.append(("name", "Улица \(i % 7)")) }
            if i % 4 == 0 { tags.append(("barrier", i % 8 == 0 ? "gate" : "")) }
            if i % 5 == 0 { tags.append(("caf\u{e9}", "cafe\u{301}")) }
            return PBFNode(
                id: Int64(1000 + i * 3),
                lat: 44 + Double(i) * 1e-4,
                lon: 33 - Double(i) * 2e-4,
                tags: tags
            )
        }
    }
}
