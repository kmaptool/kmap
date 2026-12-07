import XCTest

@testable import kmap

struct SplitObjects {
    var nodes: [Int64: MapPoint] = [:]
    var ways: [Int64: [Int64]] = [:]
    var relations: [Int64: PBFWriter.Relation] = [:]
}
