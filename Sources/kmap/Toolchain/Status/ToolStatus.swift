struct ToolStatus {
    /// In the order to install them.
    private static let required: [ToolID] = [.java, .mkgmap]

    let id: ToolID
    let name: String
    let detail: String
    var isReady: Bool
    var path: String?
    var version: String?
    var note: String?
    var installable: Bool
    /// Installed only by name.
    var isOptional = false
    /// A Java without a compiler.
    var moreToInstall = false
    /// There, and another is used.
    var isUnused = false
    var removable = false

    var isFinished: Bool { isReady && !moreToInstall }

    static func missing(in tools: [ToolStatus]) -> [ToolStatus] {
        required.compactMap { id in tools.first { $0.id == id && !$0.isReady } }
    }
}
