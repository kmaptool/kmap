import Foundation

/// The tags of a way that make it a road, a route or an obstacle.
struct RoadWayTags {
    private static let small = [
        "unclassified", "residential", "living_street", "service", "road", "track", "path", "footway",
        "cycleway", "bridleway", "steps", "pedestrian"
    ]
    private static let large = [
        "motorway", "trunk", "primary", "secondary", "tertiary", "motorway_link", "trunk_link", "primary_link",
        "secondary_link", "tertiary_link", "construction"
    ]

    /// The values of `highway` with a route.
    static let routable = Set(small + large)

    static let classes = KnownWords<RoadClass>(small.map { ($0, .small) } + large.map { ($0, .large) })

    static let keys = KnownWords<RoadWayKey>([
        ("highway", .highway), ("barrier", .barrier), ("natural", .natural), ("waterway", .waterway),
        ("man_made", .manMade), ("building", .building), ("layer", .layer), ("bridge", .bridge),
        ("tunnel", .tunnel), ("height", .height), ("est_height", .estimatedHeight), ("route", .route),
        ("railway", .railway), ("public_transport", .publicTransport), ("oneway", .oneway),
        ("junction", .junction), ("level", .floor)
    ])

    /// The values as strings of the block. The text of each is made only where it is asked for.
    private var highway: Int?, barrier: Int?, natural: Int?, waterway: Int?, manMade: Int?, building: Int?
    private var route: Int?, railway: Int?, publicTransport: Int?
    private var layer: Int?, bridge: Int?, tunnel: Int?, height: Int?, estimatedHeight: Int?
    private var oneway: Int?, junction: Int?, floor: Int?

    @inline(__always)
    init(keys: ArraySlice<Int32>, values: ArraySlice<Int32>, kinds: BlockWords<RoadWayKey>) {
        for (i, key) in keys.enumerated() {
            guard i < values.count else { break }
            let value = Int(values[values.startIndex + i])
            switch kinds[key] {
            case .highway: highway = value
            case .barrier: barrier = value
            case .natural: natural = value
            case .waterway: waterway = value
            case .manMade: manMade = value
            case .building: building = value
            case .layer: layer = value
            case .bridge: bridge = value
            case .tunnel: tunnel = value
            case .height: height = value
            case .estimatedHeight: estimatedHeight = value
            case .route: route = value
            case .railway: railway = value
            case .publicTransport: publicTransport = value
            case .oneway: oneway = value
            case .junction: junction = value
            case .floor: floor = value
            case nil: break
            }
        }
    }

    static func metres(_ text: String) -> Float { WrittenHeight(text).map { Float($0.metres) } ?? .nan }

    func isRoutable(in block: OSMBlock) -> Bool {
        highway.map { Self.routable.contains(block.text($0)) } ?? false
    }

    /// Nil without a route.
    @inline(__always)
    func roadClass(by classes: BlockWords<RoadClass>) -> RoadClass? { highway.flatMap { classes[Int32($0)] } }

    /// Whether a small road that crosses another without a common node is mapped wrong. A dual
    /// carriageway, a roundabout and the floors of a building have bridges, ramps and stairs.
    func isPlain(in block: OSMBlock) -> Bool {
        guard junction == nil, floor == nil, level(in: block) == RoadLevel.ground, !isBuildingPassage(in: block)
        else { return false }
        return oneway.map { block.text($0) == "no" } ?? true
    }

    /// See `RouteTags.follow`.
    func followsMerges(in block: OSMBlock) -> Bool { hasRouteTag(in: block, RouteTags.follow) }

    /// See `RouteTags.areRouted`.
    func isRouted(in block: OSMBlock) -> Bool { hasRouteTag(in: block, RouteTags.areRouted) }

    func obstacle(in block: OSMBlock) -> ObstacleKind? {
        ObstacleKind.of(
            barrier: barrier.map { block.text($0) }.flatMap { $0 == "no" ? nil : $0 },
            natural: natural.map { block.text($0) },
            waterway: waterway.map { block.text($0) },
            manMade: manMade.map { block.text($0) },
            building: building.map { block.text($0) },
            railway: railway.map { block.text($0) }
        )
    }

    func level(in block: OSMBlock) -> Int32 {
        // Of nearly every way.
        if layer == nil, bridge == nil, tunnel == nil { return RoadLevel.ground }
        return RoadLevel.of(
            layer: layer.map { block.text($0) } ?? "0",
            bridge: bridge.map { block.text($0) } ?? "no",
            tunnel: tunnel.map { block.text($0) } ?? "no"
        )
    }

    func isBuildingPassage(in block: OSMBlock) -> Bool {
        tunnel.map { block.text($0) == RoadLevel.buildingPassage } ?? false
    }

    /// Metres, or nan where unknown. The measured one goes before the estimate.
    func height(in block: OSMBlock) -> Float { (height ?? estimatedHeight).map { Self.metres(block.text($0)) } ?? .nan }

    /// The value the obstacle is known by, for the name of a link over it.
    func word(for kind: ObstacleKind, in block: OSMBlock) -> String {
        switch kind {
        case .fence, .barrier: return barrier.map { block.text($0) } ?? "barrier"
        case .cliff, .ravine: return natural.map { block.text($0) } ?? "cliff"
        case .water: return waterway.map { block.text($0) } ?? "water"
        case .embankment: return manMade.map { block.text($0) } ?? "embankment"
        case .building: return "building"
        case .railway: return "railway"
        }
    }

    private func hasRouteTag(in block: OSMBlock, _ holds: (String, String) -> Bool) -> Bool {
        func has(_ key: String, _ value: Int?) -> Bool { value.map { holds(key, block.text($0)) } ?? false }
        return has("highway", highway) || has("route", route) || has("man_made", manMade)
            || has("railway", railway) || has("public_transport", publicTransport)
    }
}
