import Foundation

@testable import kmap

struct TagReader: OSMSink {
    private(set) var nodes: [Int64: [String: String]] = [:]
    private(set) var ways: [Int64: [String: String]] = [:]

    static func read(_ url: URL) throws -> TagReader {
        var reader = TagReader()
        try PBFReader(url: url).read(into: &reader)
        return reader
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        var found: [String: String] = [:]
        for at in stride(from: tags.startIndex, to: tags.endIndex, by: 2) {
            found[block.text(Int(tags[at]))] = block.text(Int(tags[at + 1]))
        }
        nodes[id] = found
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        var found: [String: String] = [:]
        for (key, value) in zip(keys, values) { found[block.text(Int(key))] = block.text(Int(value)) }
        ways[id] = found
    }
}
