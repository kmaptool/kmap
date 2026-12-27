import Foundation

struct RepairAdditions {
    let plan: RepairPlan
    let language: String

    var isEmpty: Bool { plan.bridges.isEmpty && plan.landings.isEmpty }

    /// Their ids ascend.
    var nodes: [PBFNode] {
        let links = plan.bridges.flatMap { bridge in
            [
                PBFNode(id: bridge.node, lat: bridge.lat, lon: bridge.lon, tags: []),
                PBFNode(
                    id: bridge.node + 1,
                    lat: bridge.middle.lat,
                    lon: bridge.middle.lon,
                    tags: [
                        (KmapTag.repair, bridge.word),
                        ("name", RepairLabel.sign(bridge.word, bridge.length, bridge.height, language))
                    ]
                )
            ]
        }
        let landings = plan.landings.map { PBFNode(id: $0.node, lat: $0.lat, lon: $0.lon, tags: []) }
        return (links + landings).sorted { $0.id < $1.id }
    }

    var ways: [PBFWay] {
        plan.bridges.map { bridge in
            PBFWay(
                id: bridge.node,
                refs: [bridge.end, bridge.node],
                tags: [
                    ("highway", "path"),
                    (KmapTag.repair, bridge.word),
                    ("name", RepairLabel.link(bridge.word, bridge.length, bridge.height, language))
                ]
            )
        }
    }
}
