import Foundation

/// The cylindrical equal-area projection: degrees along, the sine of the latitude across.
enum EqualArea {
    static func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }

    static func area(of box: BBox) -> Double {
        box.isValid ? (box.maxLon - box.minLon) * (sine(box.maxLat) - sine(box.minLat)) : 0
    }
}
