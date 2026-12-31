import Foundation

/// The typed text of a row: the map name or the output folder.
struct RecipeTextEntry {
    let field: RecipeField
    var text: String

    var hints: [Hint] {
        let browse = field == .output && FilePicker.isAvailable
        return [Hint(key: Glyph.enter, label: t("accept"))]
            + (browse ? [Hint(key: "^O", label: t("browse"))] : [])
            + [Hint(key: "esc", label: t("cancel"))]
    }

    mutating func take(_ key: KeyEvent) -> RecipeTextOutcome {
        switch key {
        case .enter: return .accepted
        case .esc: return .cancelled
        case .ctrl("o") where field == .output:
            let start = PathText.expand(text)
            if let folder = FilePicker.choose(.directory, startingAt: start, prompt: t("Output folder")) {
                text = folder.nativePath
            }
        case .backspace: text = String(text.dropLast())
        case .char(let typed): return .typing(refusal: add(String(typed)))
        case .paste(let pasted): return .typing(refusal: add(pasted))
        default: break
        }
        return .typing(refusal: nil)
    }

    /// A blank folder is ignored.
    /// - Returns: the reason of a refusal.
    func write(to recipe: inout BuildRecipe) -> String? {
        if field == .output {
            let path = text.trimmingCharacters(in: .whitespaces)
            guard !path.isEmpty else { return nil }
            // A relative one depends on the current folder.
            guard PathText.isFull(path) else {
                return t("%@ is not a full path — start it at the root or with ~/", path)
            }
            recipe.outputDirectory = PathText.expand(path)
            return nil
        }
        let name = ProductName.stored(text)
        guard ProductName.isValid(name) else { return t("a map name needs a letter or a digit") }
        recipe.productName = name
        return nil
    }

    /// - Returns: the reason, if a part of `typed` is refused.
    private mutating func add(_ typed: String) -> String? {
        // A copied line ends in a line break.
        let typed = typed.filter { !$0.isNewline }
        guard field == .productName else {
            text += typed
            return nil
        }
        var refusal: String?
        for character in typed {
            guard ProductName.allows(character) else {
                refusal = t("allowed in a map name: Latin letters, digits, spaces and %@", ProductName.spacedSigns)
                continue
            }
            guard text.count < ProductName.limit else {
                return t("a map name is at most %d characters long", ProductName.limit)
            }
            text.append(character)
        }
        return refusal
    }
}
