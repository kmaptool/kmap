import Foundation

enum RecoverQuestions {
    static func leave(_ route: Route) -> Question<Route?> {
        Question(
            dialog: Dialog(
                title: t("Leave the recovery"),
                body: [
                    t("The look read from this map is not saved: leaving drops it, and reading it again takes as long.")
                ],
                confirm: t("leave"),
                cancel: t("stay")
            ),
            subject: route
        )
    }

    static func overwrite(_ typ: URL) -> Question<Route?> {
        Question(
            dialog: Dialog(
                title: t("Overwrite"),
                body: [
                    t(
                        "%@ will be rewritten with this map's look. Everything changed in it since, and its reassignment list, is lost.",
                        typ.deletingPathExtension().lastPathComponent
                    )
                ],
                confirm: t("save"),
                cancel: t("cancel"),
                tone: .plain
            ),
            subject: nil
        )
    }

    static func download(_ picks: [(region: Region, size: Int64?)]) -> Question<[Region]> {
        let several = picks.count > 1
        return ask(
            title: several ? tn("Download %d region(s)?", picks.count) : t("Download a region?"),
            body: [
                t(
                    "Recovering a style needs OSM data for at least a quarter of the map's area."
                        + " This computer has less."
                ),
                several
                    ? t("The regions offered cover the largest part of the map.")
                    : t("The region offered covers the largest part of the map.")
            ],
            picks
        )
    }

    static func moreGround(
        _ region: Region,
        size: Int64?,
        settling codes: Int,
        of left: RecoveryRemainder
    ) -> Question<[Region]> {
        ask(
            title: t("Download 1 more region?"),
            body: [
                t(
                    "The meaning of %1$d of the map's %2$d codes is not determined: the data read"
                        + " has too few of them or none. This region may determine %3$d of them. After"
                        + " the download the map is read again.",
                    left.unsettled,
                    left.codes,
                    codes
                )
            ],
            [(region, size)]
        )
    }

    private static func ask(
        title: String,
        body: [String],
        _ picks: [(region: Region, size: Int64?)]
    ) -> Question<[Region]> {
        Question(
            dialog: Dialog(
                title: title,
                body: body + [
                    picks.count > 1
                        ? t("The files are kept in the cache and used when building maps.")
                        : t("The file is kept in the cache and used when building maps.")
                ],
                detail: picks.map { ($0.region.name, $0.size.map { "≈ \(Fmt.bytes($0))" } ?? "…") },
                confirm: t("download"),
                cancel: t("not now"),
                tone: .plain
            ),
            subject: picks.map(\.region)
        )
    }
}
