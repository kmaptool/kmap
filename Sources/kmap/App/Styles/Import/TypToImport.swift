import Foundation

/// A file to import, with the facts for the questions.
struct TypToImport {
    let url: URL
    let detail: [(label: String, value: String)]

    init(_ url: URL, candidate: TypCandidate?) {
        self.url = url
        var detail = [
            (label: t("file"), value: url.lastPathComponent),
            (label: t("from"), value: PathText.display(url.deletingLastPathComponent()))
        ]
        if let candidate {
            detail.append((t("size"), Fmt.bytes(candidate.size)))
            detail.append((t("family"), "\(candidate.familyID) · \(candidate.productID)"))
        }
        self.detail = detail
    }
}
