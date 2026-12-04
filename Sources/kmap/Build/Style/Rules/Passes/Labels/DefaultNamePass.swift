import Foundation

/// mkgmap's `default_name` labels in Russian.
struct DefaultNamePass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let words = WordList.rows(of: StyleAssets.defaultNameTranslations)
            .map { (old: "default_name '\($0.key)'", new: "default_name '\($0.value)'") }
        var translated: Set<String> = []
        for file in RuleFiles.drawing {
            guard let text = files.text(file) else { continue }
            let found = words.filter { text.contains($0.old) }
            _ = try files.replace(found, in: file)
            translated.formUnion(found.map(\.old))
        }
        if !translated.isEmpty { log.append("default labels translated: \(translated.count) of \(words.count)") }
    }
}
