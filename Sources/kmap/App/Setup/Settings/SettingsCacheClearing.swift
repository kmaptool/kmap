import Foundation

/// The clearing of a cache, that of the extracts or that of the elevation.
@MainActor
struct SettingsCacheClearing {
    /// Running ones, of any settings screen.
    private static var active: Set<SettingsField> = []

    let field: SettingsField

    var isUnderWay: Bool { Self.active.contains(field) }

    /// By a build, a download or a recovery, of another kmap too.
    var isInUse: Bool { Self.isBuildOrDownloadRunning() || HeldLock(trying: lock) == nil }

    private var isElevation: Bool { field == .clearElevation }

    private var folder: URL { isElevation ? Paths.hgtCache : Paths.pbfCache }

    private var lock: URL { CacheUseLock.file(elevation: isElevation) }

    static func isBuildOrDownloadRunning(in locks: URL = Paths.locks) -> Bool {
        FolderListing.contents(of: locks).contains { lock in
            let name = lock.lastPathComponent
            guard name.hasPrefix(FolderLock.workPrefix) || name.hasPrefix(DownloadLock.prefix) else { return false }
            return HeldLock.isTaken(lock)
        }
    }

    /// - Returns: nil if there is nothing to clear.
    func question() -> Question<SettingsField>? {
        // Counted again, as the size on screen may be out of date.
        let found = CacheClearing.preview(folder, elevation: isElevation)
        guard found.any else { return nil }
        let size = Fmt.bytes(found.bytes)
        let text =
            isElevation
            ? t("%@ of elevation tiles will be deleted. A build fetches them again, which can take hours.", size)
            : t("%@ of downloaded extracts will be deleted. A build downloads them again.", size)
        let dialog = Dialog(title: t("Clear the cache"), body: [text], confirm: t("clear"), cancel: t("cancel"))
        return Question(dialog: dialog, subject: field)
    }

    /// - Parameter end: gets the text of the result.
    /// - Returns: false if the cache is in use.
    func start(then end: @escaping @MainActor (String) -> Void) -> Bool {
        Folders.ensure(Paths.locks)
        // A build may have started since the question.
        guard let inUse = HeldLock(trying: lock), inUse.isHeld, !Self.isBuildOrDownloadRunning() else { return false }
        Self.active.insert(field)
        Task { [folder, isElevation, field] in
            let gone = await Task.detached(priority: .utility) {
                withExtendedLifetime(inUse) { CacheClearing.clear(folder, elevation: isElevation) }
            }.value
            Self.active.remove(field)
            end(result(gone))
        }
        return true
    }

    func result(_ gone: (files: Int, bytes: Int64)) -> String {
        let size = Fmt.bytes(gone.bytes)
        return isElevation
            ? tn("cleared %d tile(s), %@", gone.files, size) : tn("cleared %d extract(s), %@", gone.files, size)
    }
}
