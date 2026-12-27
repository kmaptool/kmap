import CLibdeflate
import Foundation

/// Deflate and inflate of whole zlib streams through libdeflate, as in the blobs of a PBF and the
/// tiles of a GeoTIFF. Thread-safe: each call has working memory of its own.
enum Deflate {
    enum Failure: Error, LocalizedError, Equatable {
        /// The result code of libdeflate.
        case corrupt(Int32)
        /// The stream has another size than declared.
        case unexpectedSize(expected: Int, got: Int)

        var errorDescription: String? {
            switch self {
            case .corrupt(let code): return "a compressed stream would not inflate (\(code))"
            case .unexpectedSize(let expected, let got):
                return "a stream claiming \(expected) bytes inflated to \(got)"
            }
        }
    }

    /// The working memory of libdeflate for 1 call at a time, kept in a pool, as making it costs
    /// more than a small block. `@unchecked Sendable`: a taken one is out of the pool until it is
    /// returned.
    private struct Worker: @unchecked Sendable {
        let pointer: OpaquePointer
    }

    /// As in `Failure.corrupt`.
    static let badData = Int32(LIBDEFLATE_BAD_DATA.rawValue)

    private static let compressors = Locked<[Worker]>([])
    private static let decompressors = Locked<[Worker]>([])

    /// The deflate level, of libdeflate's 1 to 12. Measured on a split: level 2 writes
    /// the tiles 4% faster and 0.5% larger, level 9 16% slower and 0.2% smaller.
    static let level: Int32 = 5

    /// `out` must be large enough for the stream.
    /// - Returns: the number of bytes written.
    /// - Throws: `Failure.corrupt` with the result code of libdeflate.
    @discardableResult
    static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>
    ) throws -> Int {
        try inflate(input, into: out, by: libdeflate_zlib_decompress)
    }

    /// Inflates a stream without a header and a checksum, as in a gzip file.
    @discardableResult
    static func inflateBody(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>
    ) throws -> Int {
        try inflate(input, into: out, by: libdeflate_deflate_decompress)
    }

    /// - Throws: `Failure.unexpectedSize` where the result is not `expecting` bytes: the size comes
    /// from the file and is not trusted.
    static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>,
        expecting: Int
    ) throws {
        let written = try inflate(input, into: out)
        guard written == expecting else {
            throw Failure.unexpectedSize(expected: expecting, got: written)
        }
    }

    /// - Returns: nil where libdeflate declines. The bytes are then stored uncompressed.
    static func deflate(_ payload: UnsafeRawBufferPointer) -> [UInt8]? {
        guard let source = payload.baseAddress, !payload.isEmpty else { return nil }
        let taken =
            compressors.withLock { $0.popLast() }
            ?? libdeflate_alloc_compressor(level).map(Worker.init)
        guard let worker = taken else { return nil }
        defer { compressors.withLock { $0.append(worker) } }
        // The worst case by libdeflate: a smaller buffer may not hold the stream.
        let bound = libdeflate_zlib_compress_bound(worker.pointer, payload.count)
        let out = [UInt8](unsafeUninitializedCapacity: bound) { buffer, filled in
            filled = libdeflate_zlib_compress(worker.pointer, source, payload.count, buffer.baseAddress, bound)
        }
        return out.isEmpty ? nil : out
    }

    static func deflate(_ payload: [UInt8]) -> [UInt8]? {
        payload.withUnsafeBytes { deflate($0) }
    }

    private static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>,
        by decompress: (
            OpaquePointer?, UnsafeRawPointer?, Int, UnsafeMutableRawPointer?, Int, UnsafeMutablePointer<Int>?
        ) -> libdeflate_result
    ) throws -> Int {
        guard let source = input.baseAddress, !input.isEmpty,
            let destination = out.baseAddress, !out.isEmpty
        else {
            throw Failure.corrupt(badData)
        }
        let taken =
            decompressors.withLock { $0.popLast() }
            ?? libdeflate_alloc_decompressor().map(Worker.init)
        guard let worker = taken else { throw Failure.corrupt(badData) }
        defer { decompressors.withLock { $0.append(worker) } }
        var written = 0
        let result = decompress(worker.pointer, source, input.count, destination, out.count, &written)
        guard result == LIBDEFLATE_SUCCESS else { throw Failure.corrupt(Int32(result.rawValue)) }
        return written
    }
}
