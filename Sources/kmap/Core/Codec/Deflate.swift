import CLibdeflate
import Foundation

/// Deflate and inflate of whole zlib streams by libdeflate, as in the blobs of a PBF and the tiles
/// of a GeoTIFF. Thread-safe.
enum Deflate {
    /// The working memory of libdeflate, for 1 call at a time. Kept in a pool, as making it costs
    /// more than a small block. `@unchecked Sendable`: a taken one is out of the pool until it is
    /// returned.
    private struct Worker: @unchecked Sendable {
        let pointer: OpaquePointer
    }

    private typealias Decompress = (
        OpaquePointer?, UnsafeRawPointer?, Int, UnsafeMutableRawPointer?, Int, UnsafeMutablePointer<Int>?
    ) -> libdeflate_result

    /// As in `DeflateFailure.corrupt`.
    static let badData = Int32(LIBDEFLATE_BAD_DATA.rawValue)
    /// Of 1 to 12. On a split, level 2 writes the tiles 4% faster and 0.5% larger, level 9 16%
    /// slower and 0.2% smaller.
    static let level: Int32 = 5

    private static let compressors = Locked<[Worker]>([])
    private static let decompressors = Locked<[Worker]>([])

    /// `out` must be large enough for the stream.
    /// - Returns: the number of bytes written.
    /// - Throws: `DeflateFailure.corrupt`.
    @discardableResult
    static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>
    ) throws -> Int {
        try inflate(input, into: out, by: libdeflate_zlib_decompress)
    }

    /// A stream without a header and a checksum, as in a gzip file.
    @discardableResult
    static func inflateBody(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>
    ) throws -> Int {
        try inflate(input, into: out, by: libdeflate_deflate_decompress)
    }

    /// - Throws: `DeflateFailure.unexpectedSize` where the result is not `expecting` bytes, as the
    ///   size comes from the file.
    static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>,
        expecting: Int
    ) throws {
        let written = try inflate(input, into: out)
        guard written == expecting else { throw DeflateFailure.unexpectedSize(expected: expecting, got: written) }
    }

    /// Nil where libdeflate refuses. The bytes are then stored uncompressed.
    static func deflate(_ payload: UnsafeRawBufferPointer) -> [UInt8]? {
        guard let source = payload.baseAddress, !payload.isEmpty else { return nil }
        return withWorker(of: compressors, or: libdeflate_alloc_compressor(level)) { worker in
            // The worst case by libdeflate: a smaller buffer may not hold the stream.
            let bound = libdeflate_zlib_compress_bound(worker, payload.count)
            let out = [UInt8](unsafeUninitializedCapacity: bound) { buffer, filled in
                filled = libdeflate_zlib_compress(worker, source, payload.count, buffer.baseAddress, bound)
            }
            return out.isEmpty ? nil : out
        } ?? nil
    }

    static func deflate(_ payload: [UInt8]) -> [UInt8]? {
        payload.withUnsafeBytes { deflate($0) }
    }

    private static func inflate(
        _ input: UnsafeRawBufferPointer,
        into out: UnsafeMutableBufferPointer<UInt8>,
        by decompress: Decompress
    ) throws -> Int {
        guard let source = input.baseAddress, !input.isEmpty, let destination = out.baseAddress, !out.isEmpty else {
            throw DeflateFailure.corrupt(badData)
        }
        var written = 0
        let result = withWorker(of: decompressors, or: libdeflate_alloc_decompressor()) { worker in
            decompress(worker, source, input.count, destination, out.count, &written)
        }
        guard let result else { throw DeflateFailure.corrupt(badData) }
        guard result == LIBDEFLATE_SUCCESS else { throw DeflateFailure.corrupt(Int32(result.rawValue)) }
        return written
    }

    /// Nil without memory for a new one.
    private static func withWorker<T>(
        of pool: Locked<[Worker]>,
        or make: @autoclosure () -> OpaquePointer?,
        _ body: (OpaquePointer) -> T
    ) -> T? {
        guard let worker = pool.withLock({ $0.popLast() }) ?? make().map(Worker.init) else { return nil }
        defer { pool.withLock { $0.append(worker) } }
        return body(worker.pointer)
    }
}
