import Foundation

/// The question before a style is restored to its original.
enum StyleRestoreDialog {
    static func dialog(for style: MapStyle) -> Dialog {
        Dialog(
            title: t("Overwrite"),
            body: [
                t(
                    "%@ will be rewritten from the binary kept when it was"
                        + " imported. Everything changed in it since is lost.",
                    style.name
                ),
                t("The copy kept at import is not touched, so this can be done again.")
            ],
            detail: [(t("style"), style.name)],
            confirm: t("restore"),
            cancel: t("cancel"),
            tone: .plain
        )
    }
}
