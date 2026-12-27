import Foundation

/// The output of `RunCompaction`. Each run is copied by 1 lane into its own stretch, so there is no
/// lock.
struct KeptPoints: @unchecked Sendable {
    let lat: UnsafeMutableBufferPointer<Double>
    let lon: UnsafeMutableBufferPointer<Double>
    var refs: UnsafeMutableBufferPointer<Int64>?
}
