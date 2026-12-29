import Foundation

struct RecoverRequest: Sendable {
    let path: String
    let extracts: [URL]
    let downloadsMore: Bool
    let out: String?
    let sheet: String?

    var map: URL { PathText.expand(path) }

    func overwriting(_ libraryStyle: URL?) -> String? {
        OverwriteCheck.refusal(
            "recover",
            writing: [out.map(PathText.expand), sheet.map(PathText.expand), libraryStyle],
            reading: [map] + (extracts.isEmpty ? CachedExtracts.files : extracts)
        )
    }

    func refusal() -> String? {
        if downloadsMore, !extracts.isEmpty {
            return "--more is used only without --extract"
        }
        if let refusal = overwriting(nil) { return refusal }
        let folders = [out, sheet].compactMap { $0.map(PathText.expand)?.deletingLastPathComponent() }
        return folders.first { !FileTools.isDirectory($0) }.map { "folder not found: \(PathText.display($0))" }
    }
}
