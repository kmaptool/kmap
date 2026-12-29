import Foundation

/// The text of the interface for `key`, the English text.
func t(_ key: String) -> String { L10n.text(key) }

/// With the values in the places of the text, which a translation may have in another order.
func t(_ key: String, _ first: CVarArg, _ rest: CVarArg...) -> String {
    String(format: L10n.text(key), arguments: [first] + rest)
}

/// In the plural form for `count`, the first value.
func tn(_ key: String, _ count: Int, _ rest: CVarArg...) -> String {
    String(format: L10n.text(key, count: count), arguments: [count] + rest)
}
