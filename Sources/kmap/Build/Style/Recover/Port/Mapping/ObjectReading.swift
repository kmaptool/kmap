/// What the rules of ours make of an object.
struct ObjectReading {
    /// Nil where no rule draws it.
    var numbers: RuledNumbers?
    /// The rule that ends the reading, by its place among those of the kind.
    var rule: Int?
    /// The rules that drew it before that and went on.
    var passed: [Int] = []
    /// The first rule that makes it a road.
    var road: Int?
    /// Whether a rule had a condition on the area.
    var isByArea = false
    /// Whether a rule for lines ends the reading of an area: mkgmap draws no area then.
    var isLine = false
    /// The rules for lines that draw the edge of an area by a tag that it has, not one that ours give it, and
    /// that the rule for the area does not go by: the fence of a school.
    var edges: [Int] = []
}
