import Foundation

/// A step of the reading on screen. Some steps cover 2 stages.
struct RecoverStageRow {
    let title: String
    let mark: RecoverStageMark

    static func all(at stage: RecoverStage) -> [RecoverStageRow] {
        var titles = [
            t("preparing the map reader"),
            t("reading the map"),
            t("matching against OSM data"),
            t("identifying the rest by place"),
            t("working out what the codes mean")
        ]
        let now: Int
        switch stage {
        case .preparing: now = 0
        case .reading: now = 1
        case .indexing(let name), .matching(let name):
            now = 2
            titles[now] = t("matching against %@", name)
        case .placing(let name):
            now = 3
            titles[now] = t("identifying the rest by place in %@", name)
        case .deriving: now = 4
        }
        return titles.enumerated().map { index, title in
            RecoverStageRow(title: title, mark: index < now ? .done : (index == now ? .running : .pending))
        }
    }
}
