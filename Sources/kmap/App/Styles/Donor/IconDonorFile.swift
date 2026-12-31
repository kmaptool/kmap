import Foundation

/// The typed path of a picture file, and the icon read from it.
struct IconDonorFile {
    private static let extensions = ["png", "jpg", "jpeg", "svg", "gif", "tif", "tiff", "bmp"]

    private(set) var path = ""
    private(set) var icon: ImportedIcon?
    /// The reason of a failed read.
    private(set) var message: String?

    var hints: [Hint] {
        [Hint(key: Glyph.enter, label: icon == nil ? t("load") : t("use this one"))]
            + (FilePicker.isAvailable ? [Hint(key: "^O", label: t("browse"))] : [])
            + [Hint(key: Glyph.tab, label: t("back to the styles")), Hint(key: "esc", label: t("back"))]
    }

    /// The first Enter loads the picture, the second uses it.
    /// - Parameter size: the side of the icon.
    mutating func take(_ key: KeyEvent, size: Int) -> IconDonorFileOutcome {
        switch key {
        case .ctrl("o"):
            let wanted = FilePickerWanted.file(extensions: Self.extensions)
            if let file = FilePicker.choose(wanted, startingAt: nil, prompt: t("take an icon from a file")) {
                path = file.nativePath
                icon = nil
                message = nil
            }
        case .enter:
            if let icon { return .accepted(icon.block) }
            load(size: size)
        case .tab, .backTab, .esc:
            message = nil
            return .cancelled
        default:
            if path.type(key) { icon = nil }
        }
        return .typing
    }

    private mutating func load(size: Int) {
        let typed = path.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return }
        do {
            icon = try IconImport.load(PathText.expand(typed), size: size)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}
