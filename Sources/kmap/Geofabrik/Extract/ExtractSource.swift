import Foundation

/// The address of an available extract.
struct ExtractSource {
    let url: URL
    /// Of the published checksum.
    let md5: URL?
    let info: RemoteInfo
    /// The name of the dated file, where `-latest` had no answer.
    let standIn: String?

    init(url: URL, info: RemoteInfo, standIn: String? = nil) {
        self.url = url
        md5 = ExtractNames.checksum(of: url)
        self.info = info
        self.standIn = standIn
    }
}
