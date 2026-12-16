import Foundation

extension ArraySlice {
    /// `Array(slice)` may share the buffer of the source, with its spare capacity.
    var exactly: [Element] {
        [Element](unsafeUninitializedCapacity: count) { out, made in
            _ = out.initialize(fromContentsOf: self)
            made = count
        }
    }
}
