import XCTest

@testable import kmap

/// A blob left out by mistake is objects missing in the map.
final class BlobPartsTests: XCTestCase {
    private func file() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("blob-parts-\(UUID().uuidString).pbf")
        try FileTools.write(Data(repeating: 0, count: 100), to: url)
        return url
    }

    private func blobs(_ bytes: UnsafeRawBufferPointer, cutAt cuts: [Int]) -> [UnsafeRawBufferPointer] {
        zip([0] + cuts, cuts + [bytes.count]).map { UnsafeRawBufferPointer(rebasing: bytes[$0..<$1]) }
    }

    private func learn(_ url: URL, _ blobs: [UnsafeRawBufferPointer], _ parts: [OSMParts]) throws {
        let notes = try BlobParts.select(blobs, of: url, wanted: .nodes, areSorted: false).notes
        for (blob, held) in parts.enumerated() { try notes.note(blob, holds: held) }
        try notes.keep()
    }

    func testALaterPassReadsOnlyTheBlobsHoldingWhatItWants() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        try [UInt8](repeating: 0, count: 100).withUnsafeBytes { bytes in
            let layout = blobs(bytes, cutAt: [40, 70])
            try learn(url, layout, [.nodes, .ways, [.ways, .relations]])
            let ways = try BlobParts.select(layout, of: url, wanted: .ways, areSorted: false)
            guard case .known([.ways, [.ways, .relations]]) = ways.notes else { return XCTFail("\(ways.notes)") }
            XCTAssertEqual(ways.numbers, [1, 2])
            XCTAssertEqual(try BlobParts.select(layout, of: url, wanted: .all, areSorted: false).numbers.count, 3)
        }
    }

    /// As after a rewrite within 1 tick of a coarse clock.
    func testBlobsLaidOutOtherwiseAreReadWhole() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        try [UInt8](repeating: 0, count: 100).withUnsafeBytes { bytes in
            try learn(url, blobs(bytes, cutAt: [40, 70]), [.nodes, .ways, .ways])
            let moved = try BlobParts.select(blobs(bytes, cutAt: [50, 70]), of: url, wanted: .nodes, areSorted: false)
            guard case .learning = moved.notes else { return XCTFail("\(moved.notes)") }
            XCTAssertEqual(moved.numbers.count, 3)
            let fewer = try BlobParts.select(blobs(bytes, cutAt: [40]), of: url, wanted: .nodes, areSorted: false)
            XCTAssertEqual(fewer.numbers.count, 2)
        }
    }

    func testAFileIsKnownAfterAWholePassUntilItIsLaidOutOtherwise() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        try [UInt8](repeating: 0, count: 100).withUnsafeBytes { bytes in
            let layout = blobs(bytes, cutAt: [40, 70])
            XCTAssertFalse(BlobParts.isKnown(layout, of: url))
            try learn(url, layout, [.nodes, .ways, .ways])
            XCTAssertTrue(BlobParts.isKnown(layout, of: url))
            XCTAssertFalse(BlobParts.isKnown(blobs(bytes, cutAt: [50, 70]), of: url))
        }
    }

    func testAFileOfTheSameSizeWrittenLaterIsNotKnown() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        try [UInt8](repeating: 0, count: 100).withUnsafeBytes { bytes in
            let layout = blobs(bytes, cutAt: [40])
            try learn(url, layout, [.nodes, .ways])
            XCTAssertTrue(BlobParts.isKnown(layout, of: url))
            let later = Date(timeIntervalSinceNow: 60)
            try FileManager.default.setAttributes([.modificationDate: later], ofItemAtPath: url.path)
            XCTAssertFalse(BlobParts.isKnown(layout, of: url))
        }
    }

    func testAFileBehindALinkWrittenAgainIsNotKnown() throws {
        let url = try file(), link = url.appendingPathExtension("link")
        defer { for each in [url, link] { try? FileManager.default.removeItem(at: each) } }
        do {
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        } catch {
            throw XCTSkip("no right to make links here: \(error)")
        }
        try [UInt8](repeating: 0, count: 100).withUnsafeBytes { bytes in
            let layout = blobs(bytes, cutAt: [40])
            try learn(link, layout, [.nodes, .ways])
            XCTAssertTrue(BlobParts.isKnown(layout, of: link))
            let later = Date(timeIntervalSinceNow: 60)
            try FileManager.default.setAttributes([.modificationDate: later], ofItemAtPath: url.path)
            XCTAssertFalse(BlobParts.isKnown(layout, of: link))
        }
    }
}
