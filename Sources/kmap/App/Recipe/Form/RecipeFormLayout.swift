import Foundation

/// The positions of the rows, with the blank rows between the groups.
struct RecipeFormLayout {
    let rows: [RecipeField: Int]
    let count: Int

    init(fields: [RecipeField]) {
        var rows: [RecipeField: Int] = [:]
        var next = 0
        for (index, field) in fields.enumerated() {
            if index > 0, Self.startsGroup(field) { next += 1 }
            rows[field] = next
            next += 1
        }
        self.rows = rows
        count = next
    }

    /// The first visible row, moved only as far as `field` needs.
    func scroll(from scroll: Int, showing field: RecipeField?, visible: Int) -> Int {
        let row = field.flatMap { rows[$0] } ?? 0
        let shown = max(1, visible)
        let moved = max(min(scroll, row), row - shown + 1)
        return max(0, min(moved, count - shown))
    }

    private static func startsGroup(_ field: RecipeField) -> Bool {
        switch field {
        case .style, .zoomPlan, .routable, .format, .build, .save: true
        default: false
        }
    }
}
