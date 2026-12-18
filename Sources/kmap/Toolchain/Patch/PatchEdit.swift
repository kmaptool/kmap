struct PatchEdit: Equatable {
    /// Under `src/`.
    let file: String
    /// Absent in another release, for which the patch is to be revised.
    let anchor: String
    let replacement: String

    init(_ file: String, _ anchor: String, _ replacement: String) {
        self.file = file
        self.anchor = anchor
        self.replacement = replacement
    }
}
