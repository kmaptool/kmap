import Foundation

enum RecoverLibrary {
    /// Found by the TYP, as it may be renamed; else taken from the map.
    static func entry(forMap path: String) -> RecoverLibraryEntry {
        let map = Paths.expand(path)
        if let typ = RecoveredStyles().style(ofMap: map) { return .style(typ) }
        guard !CLIOutput.isJSON else {
            return .ended(
                CLIOutput.refuse(
                    "--attach: the TYP of this map is not in the library as an editable copy, and making one"
                        + " requires a copyright confirmation, which is not available with --json — run it without --json"
                )
            )
        }
        guard CopyrightQuestion(paths: [path]).isConfirmed() else {
            CLILog.line("nothing was imported")
            return .ended(CLIExit.failed)
        }
        do {
            let taken = try TypLibrary.take(at: map)
            CLILog.line("\(taken.url.lastPathComponent) taken into the library")
            return .style(taken.url)
        } catch {
            return .ended(CLIOutput.failure("--attach: \(ErrorWords.of(error))"))
        }
    }

    static func update(_ typ: URL, with report: RecoveryReport) -> RecoverLibraryEntry {
        let saved: URL
        do {
            saved = try RecoveredStyles().save(report.style, to: typ)
        } catch {
            return .ended(CLIOutput.failure("recover: \(ErrorWords.of(error))"))
        }
        let library = TypLibrary.contents().compactMap(StyleCatalog.libraryStyle(at:)).sorted { $0.name < $1.name }
        let id =
            StyleIDs.distinct(library, owners: StyleIDOwners.load()).first {
                $0.typURL?.standardizedFileURL == saved.standardizedFileURL
            }?.id
            ?? "typ:" + FileTools.slugify(saved.deletingPathExtension().lastPathComponent)
        if saved != typ {
            let kept = typ.lastPathComponent
            CLILog.line(t("%@ has changes and is kept; the recovered style is saved as a new style", kept))
        }
        CLILog.line("the look of this map is saved in \(saved.lastPathComponent) — build with --style=\(id)")
        return .style(saved)
    }
}
