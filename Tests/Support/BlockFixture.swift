import XCTest

@testable import kmap

extension XCTestCase {
    /// A block with `words` for its strings, freed after the test.
    func block(_ words: [String]) -> OSMBlock {
        let buffers = words.map { word -> UnsafeMutableRawBufferPointer in
            let bytes = Array(word.utf8)
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count, alignment: 1)
            buffer.copyBytes(from: bytes)
            return buffer
        }
        let places = buffers.map { UInt(bitPattern: $0.baseAddress) }
        addTeardownBlock { for place in places { UnsafeMutableRawPointer(bitPattern: place)?.deallocate() } }
        var made = OSMBlock()
        made.strings = StringPool(buffers.map { UnsafeRawBufferPointer($0) })
        return made
    }
}
