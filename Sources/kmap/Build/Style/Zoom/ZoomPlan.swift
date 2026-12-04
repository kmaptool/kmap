import Foundation

/// The rungs each family is drawn on. Built-in plans are not edited, only copied.
struct ZoomPlan: Codable, Equatable, Identifiable {
    static let asMeasured = ZoomPlan(
        id: "as-measured",
        name: "Default",
        levelsID: LevelsProfile.smooth.id
    )
    static let standard = ZoomPlan(
        id: "standard-as-is",
        name: "Default, 4 levels",
        levelsID: LevelsProfile.standard.id
    )

    static let builtins = [asMeasured, standard]

    var id: String
    var name: String
    /// A window is a pair of indexes into this ladder.
    var levelsID: String

    /// By family id. Absent is as measured.
    var windows: [String: ZoomWindow] = [:]

    init(id: String, name: String, levelsID: String, windows: [String: ZoomWindow] = [:]) {
        self.id = id
        self.name = name
        self.levelsID = levelsID
        self.windows = windows
    }

    /// Nothing is required: 1 throw would lose every plan in the settings.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try box.decodeIfPresent(String.self, forKey: .name) ?? "Zoom plan"
        levelsID =
            try box.decodeIfPresent(String.self, forKey: .levelsID)
            ?? LevelsProfile.smooth.id
        // An old plan has `shifts`, which cannot become windows without the style.
        windows = try box.decodeIfPresent([String: ZoomWindow].self, forKey: .windows) ?? [:]
    }

    var isBuiltin: Bool { ZoomPlan.builtins.contains { $0.id == id } }

    var shownName: String { isBuiltin ? t(name) : name }

    var movesAnything: Bool { !windows.isEmpty }

    func window(_ family: ZoomFamily) -> ZoomWindow? { windows[family.id] }

    mutating func setWindow(_ window: ZoomWindow?, for family: ZoomFamily) {
        windows[family.id] = window
    }

    /// The built-in one of the ladder.
    static func builtin(forLevels id: String) -> ZoomPlan {
        builtins.first { $0.levelsID == id } ?? asMeasured
    }
}
