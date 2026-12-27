import Foundation

/// Kept by a thread for all its blocks.
struct DecodeBuffers {
    var refs = ReusedBuffer<Int64>(zero: 0)
    var keys = ReusedBuffer<Int32>(zero: 0)
    var values = ReusedBuffer<Int32>(zero: 0)
    var ids = ReusedBuffer<Int64>(zero: 0)
    var lats = ReusedBuffer<Int64>(zero: 0)
    var lons = ReusedBuffer<Int64>(zero: 0)
    var edits = ReusedBuffer<Int64>(zero: 0)
    var tags = ReusedBuffer<Int32>(zero: 0)
    var roles = ReusedBuffer<Int32>(zero: 0)
    var kinds = ReusedBuffer<Int32>(zero: 0)
}
