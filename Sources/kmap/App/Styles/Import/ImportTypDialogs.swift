import Foundation

enum ImportTypDialogs {
    /// For a TYP that is not from a map.
    static func onlyDrawing(_ file: TypToImport) -> Dialog {
        Dialog(
            title: t("Only the drawing"),
            body: [
                t(
                    "A TYP file holds the drawing: colours, patterns, icons. Which"
                        + " code stands for a forest or a trunk road is not in it — that is"
                        + " read out of the map itself."
                ),
                t(
                    "So recovering the style is not available for a TYP on its own."
                        + " If you have the .img this file came from, import that instead:"
                        + " kmap takes the TYP out of it and can work the codes out too."
                )
            ],
            detail: file.detail,
            confirm: t("import anyway"),
            cancel: t("cancel"),
            tone: .plain
        )
    }

    static func rights(_ file: TypToImport) -> Dialog {
        Dialog(
            title: t("Important"),
            body: [
                t(
                    "I confirm that the copyright in the files being imported is mine, or"
                        + " that their author has given me permission, or that they are open"
                        + " source and copying and editing them is allowed."
                ),
                t(
                    "The copy stays on this machine. kmap does not publish it and does not"
                        + " send it anywhere; responsibility for any further use of it rests with"
                        + " the user."
                )
            ],
            detail: file.detail,
            confirm: t("I confirm"),
            cancel: t("cancel")
        )
    }

    /// After a TYP from a map.
    static func recovery(from map: URL) -> Dialog {
        Dialog(
            title: t("Recover the style?"),
            body: [
                t(
                    "A TYP records how type codes are drawn. The map records the"
                        + " other half: which code stands for a forest or a trunk road."
                        + " kmap can read that out of the map — builds with this style"
                        + " then look the same as the original."
                ),
                t("The whole map is read, which takes a few minutes.")
            ],
            detail: [(t("map"), map.lastPathComponent)],
            confirm: t("recover"),
            cancel: t("not now"),
            tone: .plain
        )
    }
}
