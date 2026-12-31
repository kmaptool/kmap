import Foundation

/// The question before a section is deleted.
enum TypeSectionRemoval {
    static func dialog(for row: StyleTypeRow, _ section: TypSection, russian: Bool) -> Dialog {
        var body = [
            t(
                "The section for %@ will be deleted: its drawing, its colours and"
                    + " its names. The device will then draw this type its own way.",
                row.hex
            )
        ]
        if row.kind == .polygon { body.append(t("Its entry in the draw order will be deleted too.")) }
        body.append(
            t(
                "The file is rewritten at once. A new section can be created with a, but the current colours and drawing will be lost."
            )
        )
        var detail = [(t("type"), row.hex)]
        if let name = section.name(preferringRussian: russian) { detail.append((t("name"), name)) }
        if let tag = row.tags.first { detail.append((t("drawn for"), tag)) }
        return Dialog(
            title: t("Delete the section"),
            body: body,
            detail: detail,
            confirm: t("delete"),
            cancel: t("cancel")
        )
    }
}
