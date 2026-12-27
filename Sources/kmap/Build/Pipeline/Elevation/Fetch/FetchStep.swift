/// The turn of a source.
struct FetchStep {
    /// Among the sources of the build.
    let index: Int
    /// Whether nothing is left to download after it.
    let endsDownloads: Bool
    let report: ProgressReport
}
