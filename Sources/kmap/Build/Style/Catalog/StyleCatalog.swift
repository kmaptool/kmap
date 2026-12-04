import Foundation

struct StyleCatalog {
    private static let ownFamilyID = 6324

    /// `dir:recovered-x` is an old name of the library style whose rules that folder holds.
    static func find(_ id: String, in styles: [MapStyle]) -> MapStyle? {
        if let found = styles.first(where: { $0.id == id }) { return found }
        guard id.hasPrefix("dir:recovered-") else { return nil }
        return styles.first { style in
            guard case .importedTYP = style.origin, let folder = style.styleDirectory else { return false }
            return "dir:" + FileTools.slugify(folder.lastPathComponent) == id
        }
    }

    static func isID(_ id: String, of style: MapStyle) -> Bool { find(id, in: [style]) != nil }

    /// Nil where the file is no TYP. With a sheet the style has rules of its own.
    static func libraryStyle(at url: URL) -> MapStyle? {
        guard let info = TypInfo.read(url) else { return nil }
        let name = url.deletingPathExtension().lastPathComponent
        let hasSheet = TypLibrary.sheet(of: url) != nil
        return MapStyle(
            id: "typ:" + FileTools.slugify(name),
            name: name,
            summary: (info.isBinary ? t("compiled TYP") : t("editable TYP source"))
                + " · " + t("family %d", info.familyID) + " · \(Fmt.bytes(FileTools.size(of: url)))"
                + (hasSheet ? " · " + t("rules recovered from its map") : ""),
            origin: .importedTYP(url),
            styleDirectory: hasSheet ? StyleFolders.recovered(for: url) : StyleFolders.base,
            typURL: url,
            familyID: info.familyID,
            productID: info.productID
        )
    }

    func availableStyles() -> [MapStyle] {
        let owners = StyleIDOwners.load()
        let styles = StyleIDs.distinct(builtinStyles() + libraryStyles() + folderStyles(), owners: owners)
        StyleIDOwners.remember(styles, was: owners)
        return styles
    }

    func style(id: String) -> MapStyle? { Self.find(id, in: availableStyles()) }

    private func builtinStyles() -> [MapStyle] {
        func builtin(_ id: String, _ name: String, _ summary: String, typ: URL?, familyID: Int) -> MapStyle {
            MapStyle(
                id: id,
                name: name,
                summary: summary,
                origin: .builtin,
                styleDirectory: StyleFolders.base,
                typURL: typ,
                familyID: familyID,
                productID: 1
            )
        }
        let plain = builtin(
            "plain",
            "Plain",
            "mkgmap's own rendering, no TYP — whatever your device defaults to",
            typ: nil,
            familyID: Self.ownFamilyID
        )
        return [plain]
            + ShippedPalette.all.map { palette in
                // The style screens read the file. A build writes it again and reports a failure.
                try? palette.writeTyp()
                return builtin(
                    palette.id,
                    palette.name,
                    palette.summary,
                    typ: palette.typURL,
                    familyID: palette.familyID
                )
            }
    }

    private func libraryStyles() -> [MapStyle] {
        TypLibrary.contents().compactMap(Self.libraryStyle).sorted { $0.name < $1.name }
    }

    /// Any folder among the styles with a `lines` file that is not kmap's.
    private func folderStyles() -> [MapStyle] {
        let folders =
            (try? FileManager.default.contentsOfDirectory(
                at: Paths.styles,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
        return folders.filter { FileTools.exists($0.appendingPathComponent("lines")) && !StyleFolders.isKmaps($0) }
            .map(folderStyle).sorted { $0.name < $1.name }
    }

    private func folderStyle(at folder: URL) -> MapStyle {
        let typ =
            FileTools.contents(of: folder, extension: "typ").first
            ?? FileTools.contents(of: folder, extension: "txt").first { TypInfo.read($0) != nil }
        let info = typ.flatMap(TypInfo.read)
        return MapStyle(
            id: "dir:" + FileTools.slugify(folder.lastPathComponent),
            name: folder.lastPathComponent,
            summary: "custom style in \(Paths.display(Paths.styles))",
            origin: .customDirectory(folder),
            styleDirectory: folder,
            typURL: typ,
            familyID: info?.familyID ?? Self.ownFamilyID,
            productID: info?.productID ?? 1
        )
    }
}
