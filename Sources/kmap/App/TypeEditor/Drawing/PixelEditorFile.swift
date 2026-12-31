import Foundation

/// The section of the TYP file open in the pixel editor.
struct PixelEditorFile {
    let section: TypSection

    private let document: StyleDocument
    /// As opened or last saved.
    private var pictures: TypePictures

    init?(style: MapStyle, kind: MapElementKind, code: Int) {
        document = StyleDocument.load(style)
        guard let section = document.source?.section(kind, code) else { return nil }
        self.section = section
        pictures = TypePictures(section)
    }

    /// Refused once if another program has changed the drawing.
    mutating func save(_ halves: PixelHalves) throws {
        let change = TypeSectionChange(url: try document.editableURL(), kind: section.kind, code: section.code)
        do {
            pictures = try change.setHalves(halves.day, night: halves.night, over: pictures)
        } catch TypLibraryError.changed {
            pictures = TypePictures(document.reloaded().source?.section(section.kind, section.code))
            throw TypLibraryError.failed(t("not saved: the drawing was changed outside — ^S again replaces it"))
        }
    }
}
