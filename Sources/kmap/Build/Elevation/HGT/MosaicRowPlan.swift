/// Where the nodes of a row are among the samples of a raster. The same for every row.
struct MosaicRowPlan {
    /// Of the raster.
    let originLon: Int
    let stepLon: Int
    /// The sample west of each node, -1 for a node west of the raster.
    private let west: [Int]
    /// How far east of that sample the node is, in units of the lattice.
    private let past: [Double]
    /// The leading nodes that are each on a sample of its own.
    private let straight: Int

    init(_ lattice: ArcLattice, cell: DegreeCell, grid: HGTGrid) {
        originLon = lattice.originLon
        stepLon = lattice.stepLon
        var west = [Int](repeating: -1, count: grid.side)
        var past = [Double](repeating: 0, count: grid.side)
        for column in 0..<grid.side {
            let lon = cell.lon * ArcLattice.perDegree + column * grid.step * ArcLattice.perArcSecond
            let east = lon - lattice.originLon
            guard east >= 0 else { continue }
            west[column] = east / lattice.stepLon
            past[column] = Double(east % lattice.stepLon)
        }
        straight =
            west.indices.first { west[$0] < 0 || west[$0] != west[0] + $0 || past[$0] != 0 } ?? grid.side
        self.west = west
        self.past = past
    }

    /// - Parameters:
    ///   - near: a row of the raster.
    ///   - far: the same row of the raster to the east.
    ///   - out: a height a node, NaN where there is none.
    func interpolate(_ near: [Float], _ far: [Float], into out: UnsafeMutablePointer<Double>) {
        near.withUnsafeBufferPointer { near in
            far.withUnsafeBufferPointer { far in
                west.withUnsafeBufferPointer { west in
                    past.withUnsafeBufferPointer { past in
                        let nearCount = near.count, total = near.count + far.count
                        @inline(__always)
                        func sample(_ x: Int) -> Double {
                            if x < nearCount { return Double(near[x]) }
                            return x < total ? Double(far[x - nearCount]) : .nan
                        }
                        let copied = straight == 0 ? 0 : min(straight, max(0, nearCount - west[0]))
                        if copied > 0 {
                            let first = west[0]
                            for column in 0..<copied { out[column] = Double(near[first + column]) }
                        }
                        let step = Double(stepLon)
                        for column in copied..<west.count {
                            let x = west[column]
                            guard x >= 0 else {
                                out[column] = .nan
                                continue
                            }
                            let left = sample(x), over = past[column]
                            out[column] = over == 0 ? left : left + (sample(x + 1) - left) * over / step
                        }
                    }
                }
            }
        }
    }
}
