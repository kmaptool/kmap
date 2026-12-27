import Foundation

/// The box and the line of a segment, a little larger, to find what is near it.
struct GroundSegment {
    let south: Double
    let north: Double
    let west: Double
    let east: Double
    private let from: SIMD2<Double>
    private let to: SIMD2<Double>
    private let margin: SIMD2<Double>

    /// - Parameters:
    ///   - from: latitude and longitude, as `to`.
    ///   - margin: in degrees of them.
    @inline(__always)
    init(from: SIMD2<Double>, to: SIMD2<Double>, margin: SIMD2<Double>) {
        (self.from, self.to, self.margin) = (from, to, margin)
        south = min(from.x, to.x) - margin.x
        north = max(from.x, to.x) + margin.x
        west = min(from.y, to.y) - margin.y
        east = max(from.y, to.y) + margin.y
    }

    @inline(__always)
    func isNear(_ place: SIMD2<Double>) -> Bool {
        place.x >= south && place.x <= north && place.y >= west && place.y <= east
    }

    /// Those of the part between 2 parallels, as far as the segment reaches them.
    func longitudes(from low: Double, to high: Double) -> (west: Double, east: Double) {
        guard from.x != to.x else { return (west, east) }
        let slope = (to.y - from.y) / (to.x - from.x)
        func longitude(at lat: Double) -> Double {
            from.y + slope * (min(max(lat, south + margin.x), north - margin.x) - from.x)
        }
        let ends = (longitude(at: low - margin.x), longitude(at: high + margin.x))
        return (min(ends.0, ends.1) - margin.y, max(ends.0, ends.1) + margin.y)
    }
}
