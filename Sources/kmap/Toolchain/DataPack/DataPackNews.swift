import Foundation

struct DataPackNews: Equatable {
    let size: Int64
    let lastModified: String?
    let published: Date?

    var describedShortly: String {
        published.map { "\(Fmt.day($0)) · \(Fmt.bytes(size))" } ?? Fmt.bytes(size)
    }

    /// Another kmap may have updated the pack since.
    func isInstalled(as pack: DataPack) -> Bool {
        guard let lastModified else { return false }
        return CacheStamp.read(besides: pack.file)?.lastModified == lastModified
    }
}
