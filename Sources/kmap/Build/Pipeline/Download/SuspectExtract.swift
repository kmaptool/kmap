import Foundation

/// A cached extract gone bad on disk, set aside as `<extract>.suspect` while a new one is fetched.
enum SuspectExtract {
    /// Deleted where it will not move.
    /// - Returns: where it went.
    static func putAside(_ extract: URL) -> URL? {
        holding(extract) {
            let kept = kept(of: extract)
            FileTools.removeIfPresent(kept)
            FileTools.removeIfPresent(keptStamp(besides: extract))
            defer { CacheStamp.remove(besides: extract) }
            guard (try? FileTools.move(extract, to: kept)) != nil else {
                FileTools.removeIfPresent(extract)
                return nil
            }
            try? FileTools.move(CacheStamp.url(for: extract), to: keptStamp(besides: extract))
            return kept
        }
    }

    /// Outside a build, for one that did not decode.
    /// - Returns: false for a file that kmap did not download, and for one that is as it was
    /// published: another would be the same.
    static func putAsideDamaged(_ extract: URL) -> Bool {
        guard let stamp = CacheStamp.read(besides: extract) else { return false }
        if let recorded = stamp.md5 {
            let found = try? FileMD5.of(extract, shouldStop: { Task.isCancelled })
            guard let found, found != recorded else { return false }
        }
        _ = putAside(extract)
        return !FileTools.exists(extract)
    }

    /// Dropped where a fresh extract stands, put back where none came, with an undated stamp so
    /// the next build checks it.
    static func settle(besides extract: URL) {
        holding(extract) {
            let kept = kept(of: extract)
            let stamp = keptStamp(besides: extract)
            FileTools.settleSetAside(of: [extract])
            guard FileTools.exists(kept) else { return FileTools.removeIfPresent(stamp) }
            if FileTools.exists(extract) {
                FileTools.removeIfPresent(kept)
                FileTools.removeIfPresent(stamp)
            } else if (try? FileTools.move(kept, to: extract)) != nil {
                // A stamp that will not read still marks the copy as kmap's.
                let had = FileTools.exists(stamp) || FileTools.exists(CacheStamp.url(for: extract))
                let old = CacheStamp.read(at: stamp) ?? CacheStamp.read(besides: extract)
                FileTools.removeIfPresent(stamp)
                guard had else { return }
                undate(extract, old)
            }
        }
    }

    static func undate(_ extract: URL, _ old: CacheStamp?) {
        CacheStamp(size: old?.size ?? -1, lastModified: nil, md5: old?.md5).write(besides: extract)
    }

    /// So another kmap never meets a copy half moved. Not a download lock, as those are swept when
    /// old.
    static func holding<T>(_ extract: URL, _ body: () throws -> T) rethrows -> T {
        Paths.ensure(Paths.locks)
        let name = "suspect-\(FileTools.slugify(extract.lastPathComponent)).lock"
        return try FileLock.holding(Paths.locks.appendingPathComponent(name), body)
    }

    static func keptStamp(besides extract: URL) -> URL {
        CacheStamp.url(for: extract).appendingPathExtension("suspect")
    }

    private static func kept(of extract: URL) -> URL {
        extract.appendingPathExtension("suspect")
    }
}
