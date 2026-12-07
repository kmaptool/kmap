import XCTest

@testable import kmap

struct TileContents {
    var nodes: Set<Int64> = []
    var lons: [Int64: Double] = [:]
    var ways: [Int64: [Int64]] = [:]
    var relations: Set<Int64> = []
    var written = 0
}
