/// What a source is expected to do, in cells.
struct FetchWork: Equatable {
    let downloads: Int
    let conversions: Int

    /// Whether no source after `index` has a download.
    static func endsDownloads(at index: Int, of work: [FetchWork]) -> Bool {
        work[(index + 1)...].allSatisfy { $0.downloads == 0 }
    }
}
