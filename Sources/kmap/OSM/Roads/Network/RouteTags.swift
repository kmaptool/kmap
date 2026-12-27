/// The tags of the ways that are more than a line on the map.
enum RouteTags {
    /// The values of `highway`, besides those of the roads, that the base style has a route for.
    static let routedHighways: Set<String> = [
        "via_ferrata", "platform", "corridor", "elevator", "escalator", "stepping_stones", "crossing", "virtual",
        "turning_loop", "turning_circle", "layby", "escape", "emergency_bay", "byway", "unsurfaced", "minor",
        "yes", "driveway", "access", "access_ramp", "trail"
    ]

    /// The values of `man_made` that the base style has a route for.
    private static let routedStructures: Set<String> = ["pier", "piste:halfpipe"]

    /// Whether the way takes the node that replaces a merged one. Any that a style may route over.
    static func follow(_ key: String, _ value: String) -> Bool {
        switch key {
        case "highway": true
        case "route": value == "ferry"
        case "man_made": value == "jetty" || routedStructures.contains(value)
        case "railway", "public_transport": value == "platform"
        default: false
        }
    }

    /// Whether the map has a route over the way, so that it may lead round a gap.
    static func areRouted(_ key: String, _ value: String) -> Bool {
        switch key {
        case "highway": RoadWayTags.routable.contains(value) || routedHighways.contains(value)
        case "route": value == "ferry"
        case "man_made": routedStructures.contains(value)
        case "railway": value == "platform"
        default: false
        }
    }
}
