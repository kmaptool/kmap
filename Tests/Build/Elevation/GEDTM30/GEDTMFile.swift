import Foundation

@testable import kmap

/// A file in memory that notes the ranges read.
final class GEDTMFile: ByteSource {
    private let data: Data
    private let state = Locked<(asked: [(offset: Int64, count: Int)], forgotten: Int)>(([], 0))

    init(_ data: Data) {
        self.data = data
    }

    var asked: [(offset: Int64, count: Int)] { state.withLock { $0.asked } }
    var forgotten: Int { state.withLock { $0.forgotten } }

    func bytes(at offset: Int64, count: Int) async throws -> Data {
        state.withLock { $0.asked.append((offset, count)) }
        guard (0..<Int64(data.count)).contains(offset), count >= 0 else { return Data() }
        return data.subdata(in: Int(offset)..<min(data.count, Int(offset) + count))
    }

    func forget() {
        state.withLock { $0.forgotten += 1 }
    }
}
