import Foundation

struct RecoverRequest: Sendable {
    let path: String
    let extracts: [URL]
    let downloadsMore: Bool
    let out: String?
    let sheet: String?

    var map: URL { Paths.expand(path) }

    func overwriting(_ libraryStyle: URL?) -> String? {
        OverwriteCheck.refusal(
            "recover",
            writing: [out.map(Paths.expand), sheet.map(Paths.expand), libraryStyle],
            reading: [map] + (extracts.isEmpty ? CachedExtracts.files : extracts)
        )
    }

    func refusal() -> String? {
        if downloadsMore, !extracts.isEmpty {
            return "--more is used only without --extract"
        }
        if let refusal = overwriting(nil) { return refusal }
        let folders = [out, sheet].compactMap { $0.map(Paths.expand)?.deletingLastPathComponent() }
        return folders.first { !FileTools.isDirectory($0) }.map { "folder not found: \(Paths.display($0))" }
    }
}
