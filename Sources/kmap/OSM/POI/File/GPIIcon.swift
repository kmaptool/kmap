import Foundation

/// The picture of the points on the map: a byte a pixel, the top row first, with indices in
/// `palette`.
struct GPIIcon {
    var width: Int
    var height: Int
    var pixels: [UInt8]
    var palette: [(red: UInt8, green: UInt8, blue: UInt8)]
    /// The colour drawn as nothing.
    var transparent: UInt32 = 0x00ff_00ff

    /// The mark of kmap: a disc with a white ring. Drawn and not stored, so there is no artwork.
    static var dot: GPIIcon {
        let side = 24
        let centre = Double(side - 1) / 2
        let outer = Double(side) / 2 - 1.5
        let inner = outer - 2.5
        var pixels = [UInt8](repeating: 0, count: side * side)
        for y in 0..<side {
            for x in 0..<side {
                let dx = Double(x) - centre, dy = Double(y) - centre
                let distance = (dx * dx + dy * dy).squareRoot()
                pixels[y * side + x] = distance <= inner ? 1 : distance <= outer ? 2 : 0
            }
        }
        return GPIIcon(
            width: side,
            height: side,
            pixels: pixels,
            // The first one is `transparent`.
            palette: [
                (red: 0xff, green: 0x00, blue: 0xff),
                (red: 0x1f, green: 0x6f, blue: 0xd0),
                (red: 0xff, green: 0xff, blue: 0xff)
            ]
        )
    }
}
