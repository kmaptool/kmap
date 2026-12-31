import Foundation

struct LevelsProfile: Equatable {
    /// 4 levels: smaller maps, visible jumps when zooming.
    static let standard = LevelsProfile(
        id: "standard",
        nameKey: "Standard (4 levels)",
        levels: "0:24, 1:22, 2:20, 3:18",
        overviewLevels: "4:17, 5:16, 6:15, 7:14, 8:13",
        noteKey: "mkgmap's default — smaller maps, coarser zoom steps"
    )

    /// 8 levels is the limit of mkgmap. On a device, level 24 is about 300 m, 23 is 600 m, 22 is
    /// 1.2 km and 21 is 3 km.
    static let smooth = LevelsProfile(
        id: "smooth",
        nameKey: "Smooth (8 levels)",
        levels: "0:24, 1:23, 2:22, 3:21, 4:19, 5:18, 6:17",
        overviewLevels: "7:16, 8:15, 9:14, 10:13",
        noteKey: "smooth zoom close in; the overview never goes empty"
    )

    static let all = [standard, smooth]

    let id: String
    let nameKey: String
    let levels: String
    let overviewLevels: String
    let noteKey: String

    var name: String { t(nameKey) }
    var note: String { t(noteKey) }

    var levelCount: Int { levels.split(separator: ",").count }

    var finest: Int {
        levels.split(separator: ",").compactMap {
            $0.split(separator: ":").last.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        }
        .max() ?? 24
    }

    static func with(id: String) -> LevelsProfile? { all.first { $0.id == id } }
}
