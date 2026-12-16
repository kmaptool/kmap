import XCTest

@testable import kmap

class PBFTestCase: XCTestCase {
    private(set) var folder = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("pbf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func path(_ name: String = "file.osm.pbf") -> URL { folder.appendingPathComponent(name) }

    @discardableResult
    func read(_ url: URL) throws -> CollectedElements {
        var collected = CollectedElements()
        try PBFReader(url: url).read(into: &collected)
        return collected
    }

    func write(_ bytes: [UInt8], to url: URL) throws {
        try FileTools.write(Data(bytes), to: url)
    }

    @discardableResult
    func roundTrip(_ write: (PBFWriter) -> Void, file: URL? = nil) throws -> CollectedElements {
        let url = file ?? path()
        try written(to: url, write)
        return try read(url)
    }

    func bytes(_ name: String, _ write: (PBFWriter) -> Void) throws -> Data {
        try written(to: path(name), write)
        return try Data(contentsOf: path(name))
    }

    func rawBlob(kind: String, payload: [UInt8]) -> [UInt8] {
        PBFBytes.rawBlob(kind: kind, payload: payload)
    }

    func framed(header: [UInt8]) -> [UInt8] { PBFBytes.framed(header: header) }

    /// 1 node, with the numbers of its tags as given.
    func blockWithDenseTags(_ keysVals: [Int64], strings: [String]) -> [UInt8] {
        var w = ProtoWriter()
        w.message(1) { table in
            for s in strings { table.stringField(1, s) }
        }
        w.message(2) { group in
            group.message(2) { dense in
                var ids = ProtoWriter(); ids.zigzag(1)
                var lats = ProtoWriter(); lats.zigzag(0)
                var lons = ProtoWriter(); lons.zigzag(0)
                var tags = ProtoWriter()
                for value in keysVals { tags.varint(UInt64(bitPattern: value)) }
                dense.bytesField(1, ids.bytes)
                dense.bytesField(8, lats.bytes)
                dense.bytesField(9, lons.bytes)
                dense.bytesField(10, tags.bytes)
            }
        }
        return w.bytes
    }

    func blobKinds(of url: URL) throws -> [String] {
        let data = try Data(contentsOf: url)
        var kinds: [String] = []
        var at = 0
        while at + 4 <= data.count {
            let length = Int(data[at..<(at + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
            at += 4
            guard at + length <= data.count else { break }
            var kind = ""
            var size = 0
            data.withUnsafeBytes { file in
                var reader = ProtoReader(UnsafeRawBufferPointer(rebasing: file[at..<(at + length)]))
                while let field = reader.nextField() {
                    switch field.number {
                    case 1: kind = String(decoding: reader.lengthDelimited(), as: UTF8.self)
                    case 3: size = Int(reader.varint())
                    default: reader.skip(wire: field.wire)
                    }
                }
            }
            kinds.append(kind)
            at += length + size
        }
        return kinds
    }

    func written(to url: URL, _ write: (PBFWriter) -> Void) throws {
        let writer = try PBFWriter(to: url)
        writer.header()
        write(writer)
        try writer.finish()
    }
}
