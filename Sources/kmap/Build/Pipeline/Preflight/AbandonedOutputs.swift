import Foundation

/// Copies to another disk that a killed build left unfinished in the folders of the builds.
struct AbandonedOutputs {
    /// A younger one may be of another kmap, on another computer too.
    private static let abandonedAfter: TimeInterval = 3600

    let folder: URL

    func sweep(now: Date = Date()) {
        for build in FolderListing.contents(of: folder)
        where OutputFolder.isName(build.lastPathComponent) && FileTools.isDirectoryItself(build) {
            let copies = ((try? FolderListing.entries(of: build)) ?? []).filter {
                SideNames.isCopy($0.lastPathComponent)
            }
            let abandoned = copies.filter { now.timeIntervalSince(changed($0) ?? now) > Self.abandonedAfter }
            guard !abandoned.isEmpty else { continue }
            for copy in abandoned { FileTools.removeIfPresent(copy) }
            if Folders.isEmpty(build) { FileTools.removeIfPresent(build) }
        }
    }

    /// The date of the newest file: a folder keeps its own while a file in it grows.
    private func changed(_ copy: URL) -> Date? {
        ([copy] + FolderListing.allFiles(under: copy)).compactMap { FileTools.modified(of: $0) }.max()
    }
}
