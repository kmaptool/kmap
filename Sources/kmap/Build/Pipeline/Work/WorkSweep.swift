import Foundation

struct WorkSweep {
    private static let abandonedAfter: TimeInterval = 3 * 86_400

    let root: URL
    let keeping: URL

    func run() -> Int64 {
        var freed: Int64 = 0
        func abandoned(_ folder: URL) -> Bool {
            // By the mark alone: a guess could take the user's folder.
            guard !FileTools.exists(folder.appendingPathComponent(KmapsWork.keptMarker)),
                let touched = FileTools.modified(of: folder.appendingPathComponent(KmapsWork.marker))
            else { return false }
            return Date().timeIntervalSince(touched) > Self.abandonedAfter
        }
        for folder in FileTools.contents(of: root)
        where FileTools.isDirectoryItself(folder) && folder.lastPathComponent != keeping.lastPathComponent
            && abandoned(folder)
        {
            // Moved aside under the lock and removed after it, or a build of that map starting
            // meanwhile would be refused.
            var held = HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: folder))
            let aside = held != nil && abandoned(folder) ? WorkRemoval.setAside(folder) : nil
            held = nil
            if let aside { freed += WorkRemoval.remove(aside) }
        }
        return freed
    }
}
