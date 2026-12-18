/// Classes of a newer Java do not load on an older one.
struct PatchTarget {
    /// The first that mkgmap runs on.
    static let oldest = 8

    /// That compiles.
    let kit: Int?
    /// That runs mkgmap.
    let runtime: Int?

    /// A JDK 8 has no `--release`.
    var options: [String] {
        guard let lowered else { return [] }
        return ["--release", String(lowered)]
    }

    var release: Int? { lowered ?? kit }

    private var lowered: Int? {
        guard let kit, kit > Self.oldest, let runtime, runtime < kit else { return nil }
        return max(runtime, Self.oldest)
    }
}
