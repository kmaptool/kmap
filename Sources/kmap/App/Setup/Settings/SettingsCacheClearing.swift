import Foundation

/// The caches emptied from the settings, after a question.
@MainActor
struct SettingsCacheClearing {
    private static var clearing: Set<SettingsField> = []

    let screen: SettingsScreen

    static func buildOrDownloadRunning(in locks: URL = Paths.locks) -> Bool {
        FileTools.contents(of: locks).contains { lock in
            let name = lock.lastPathComponent
            guard name.hasPrefix(FolderLock.workPrefix) || name.hasPrefix(DownloadLock.prefix) else { return false }
            return HeldLock(trying: lock) == nil
        }
    }

    /// By a build, a download or a recovery, of another kmap too.
    static func isInUse(elevation: Bool) -> Bool {
        buildOrDownloadRunning() || HeldLock(trying: CacheClearing.inUseLock(elevation: elevation)) == nil
    }

    nonisolated static func cleared(_ gone: (files: Int, bytes: Int64), elevation: Bool) -> String {
        let size = Fmt.bytes(gone.bytes)
        return elevation
            ? tn("cleared %d tile(s), %@", gone.files, size) : tn("cleared %d extract(s), %@", gone.files, size)
    }

    func ask(_ field: SettingsField, _ ctx: AppContext) {
        guard !Self.clearing.contains(field) else {
            screen.message = t("clearing…")
            return
        }
        let elevation = field == .clearElevation
        let folder = elevation ? Paths.hgtCache : Paths.pbfCache
        // Counted on the key: the overview may be late.
        let found = CacheClearing.preview(folder, elevation: elevation)
        guard found.any else {
            screen.message = t("the cache is empty — nothing to clear")
            return
        }
        let held = found.bytes
        guard !Self.isInUse(elevation: elevation) else {
            screen.refuse(t("the cache is in use by another kmap process — retry later"))
            return
        }
        let size = Fmt.bytes(held)
        screen.asking = Question(
            dialog: Dialog(
                title: t("Clear the cache"),
                body: [
                    elevation
                        ? t(
                            "%@ of elevation tiles will be deleted. A build fetches them again, which can take hours.",
                            size
                        )
                        : t("%@ of downloaded extracts will be deleted. A build downloads them again.", size)
                ],
                confirm: t("clear"),
                cancel: t("cancel")
            ),
            subject: field
        )
    }

    func clear(_ field: SettingsField, _ ctx: AppContext) {
        guard !Self.buildOrDownloadRunning() else {
            screen.refuse(t("the cache is in use by another kmap process — retry later"))
            return
        }
        screen.message = t("clearing…")
        // 1 clear at a time per cache.
        guard Self.clearing.insert(field).inserted else { return }
        let elevation = field == .clearElevation
        let cache = elevation ? Paths.hgtCache : Paths.pbfCache
        Paths.ensure(Paths.locks)
        // Checked again under the lock: a build may have started since the question.
        guard let inUse = HeldLock(trying: CacheClearing.inUseLock(elevation: elevation)), inUse.isHeld,
            !Self.buildOrDownloadRunning()
        else {
            Self.clearing.remove(field)
            screen.refuse(t("the cache is in use by another kmap process — retry later"))
            return
        }
        Task { @MainActor [weak screen] in
            let gone = await Task.detached(priority: .utility) {
                withExtendedLifetime(inUse) { CacheClearing.clear(cache, elevation: elevation) }
            }.value
            Self.clearing.remove(field)
            screen?.message = Self.cleared(gone, elevation: elevation)
            ctx.refreshOverview(force: true)
        }
    }
}
