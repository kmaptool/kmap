import Foundation

/// The heights of a .hgt tile, in metres.
struct ContourGrid {
    var samples: [Int16]
    /// Samples a side.
    var n: Int
    /// South-west corner, whole degrees.
    var lat: Int
    var lon: Int

    init(samples: [Int16], n: Int, lat: Int, lon: Int) {
        self.samples = samples
        self.n = n
        self.lat = lat
        self.lon = lon
    }

    init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let sampleSize = MemoryLayout<Int16>.size
        let count = data.count / sampleSize
        let side = Int(Double(count).squareRoot().rounded())
        // A cell needs corners, and an empty file is square.
        guard side >= 2, side * side * sampleSize == data.count else {
            throw ContourTrouble.notSquare(url.lastPathComponent)
        }
        guard ContourEdges.hold(side) else { throw ContourTrouble.tooFine(url.lastPathComponent, side) }
        guard let corner = DegreeCell(file: url.lastPathComponent) else {
            throw ContourTrouble.noCell(url.lastPathComponent)
        }
        let samples = data.withUnsafeBytes { raw in
            let stored = raw.bindMemory(to: Int16.self)
            // By index, or the loop is not vectorized.
            return [Int16](unsafeUninitializedCapacity: count) { samples, filled in
                for at in 0..<count { samples[at] = Int16(bigEndian: stored[at]) }
                filled = count
            }
        }
        self.init(
            samples: samples,
            n: side,
            lat: corner.lat,
            lon: corner.lon
        )
    }

    func value(_ row: Int, _ column: Int) -> Int {
        Int(samples[row * n + column])
    }

    /// Row 0 is the north edge.
    func latitude(_ row: Double) -> Double {
        Double(lat) + 1 - row / Double(n - 1)
    }

    func longitude(_ column: Double) -> Double {
        Double(lon) + column / Double(n - 1)
    }
}
