import Foundation

/// The keys of a way that make it a road, a route or an obstacle.
enum RoadWayKey {
    case highway, route, railway, publicTransport, barrier, natural, waterway, manMade, building
    case layer, bridge, tunnel, height, estimatedHeight
    case oneway, junction, floor
}
