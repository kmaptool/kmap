struct PatchState: Equatable {
    /// 0 for a stock jar, 1 for a marker without a number.
    var version = 0
    /// The Java its classes are compiled for, nil in an older marker.
    var release: Int?

    var isPresent: Bool { version > 0 }

    var isCurrent: Bool { version >= MkgmapPatch.version }

    /// Not for a Java older than the patch can be compiled for: a rebuild would not help.
    func isTooNew(for runtime: Int?) -> Bool {
        guard let release, let runtime, runtime >= PatchTarget.oldest else { return false }
        return runtime < release
    }
}
