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

    /// mkgmap takes at most 8. More at the coarse end, so far zooms stay drawn: on a receiver
    /// level 24 is about 300 m, 23 600 m, 22 1.2 km, 21 3 km.
    static let smooth = LevelsProfile(
        id: "smooth",
        nameKey: "Smooth (8 levels)",
        levels: "0:24, 1:23, 2:22, 3:21, 4:19, 5:18, 6:17",
        // In the overview: 1 submap replaces many at the far zooms.
        overviewLevels: "7:16, 8:15, 9:14, 10:13",
        noteKey: "smooth zoom close in; the overview never goes empty"
    )

    static let all = [standard, smooth]

    /// The coarse levels' spacings, finest first. Goes with `DEMOptions.overviewDistance`: the
    /// last sets the farthest zoom with hillshading.
    private static let demBands = [26496, 52992, 106048]
    private static let spacingOneArcSecond = 3312.0, spacingThreeArcSeconds = 9936.0
    /// mkgmap rounds a spacing to a multiple of this anyway.
    private static let demDistStep = 16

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

    func demDists(oneArcSecond: Bool) -> String {
        // Up from the source's spacing to the first band, so the ladder stays monotonic.
        let start =
            oneArcSecond
            ? LevelsProfile.spacingOneArcSecond
            : LevelsProfile.spacingThreeArcSeconds
        let head = max(0, levelCount - LevelsProfile.demBands.count)
        let span = Double(LevelsProfile.demBands[0]) / start
        var out: [Int] = []
        for step in 0..<head {
            let value = start * pow(span, Double(step) / Double(head))
            out.append(
                Int((value / Double(LevelsProfile.demDistStep)).rounded())
                    * LevelsProfile.demDistStep
            )
        }
        return (out + LevelsProfile.demBands.suffix(levelCount - head))
            .map(String.init).joined(separator: ",")
    }
}
