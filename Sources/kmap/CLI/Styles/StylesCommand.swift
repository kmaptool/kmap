import Foundation

struct StylesCommand: CLICommand {
    private static let idColumnLimit = 46

    let arguments: [String]

    func run() -> Int32 {
        if let extra = arguments.first { return CLIOutput.refuse("unexpected argument for kmap styles: \(extra)") }
        let styles = StyleCatalog().availableStyles()
        let width = min(Self.idColumnLimit, styles.map(\.id.count).max() ?? 0)
        for style in styles {
            CLILog.line("\(style.id.padded(to: width))  \(style.name)")
            CLILog.line("".padded(to: width + 2) + style.summary)
        }
        CLILog.line("\n\(styles.count) style(s)")
        CLIOutput.result([
            "styles": .array(
                styles.map {
                    [
                        "id": .string($0.id), "name": .string($0.name),
                        "summary": .string($0.summary), "origin": .string($0.origin.name),
                        "familyID": .int($0.familyID), "productID": .int($0.productID),
                        "typ": .of($0.typURL?.path)
                    ]
                }
            )
        ])
        return 0
    }
}
