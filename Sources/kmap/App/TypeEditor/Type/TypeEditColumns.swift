/// The columns of a row of the type editor: the pointer, the field name, the day and the night
/// value.
struct TypeEditColumns {
    /// The longest Russian field name is 21 letters.
    private static let labelWidth = 23
    private static let leastLabel = 8
    private static let halfWidth = 18
    /// The pointer, the swatch, a space, `#RRGGBB` and a space.
    private static let leastHalf = 13
    private static let pointer = 2
    private static let gap = 1

    let label: Int
    let half: Int

    /// The values narrow first, then the name, so that the edited colour stays whole.
    init(width: Int) {
        let room = width - Self.pointer - Self.gap
        half = min(Self.halfWidth, max(Self.leastHalf, (room - Self.labelWidth) / 2))
        label = min(Self.labelWidth, max(Self.leastLabel, room - 2 * half))
    }

    /// From the start of the row.
    var dayX: Int { Self.pointer + label }
    var nightX: Int { dayX + half + Self.gap }
}
