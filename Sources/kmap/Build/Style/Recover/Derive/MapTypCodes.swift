enum MapTypCodes {
    /// Only a code their TYP paints can paint the wrong thing.
    static func of(_ typ: TypBinary?) -> [ElementKind: Set<Int>] {
        guard let typ else { return [:] }
        return [
            .area: Set(typ.polygons.map(\.code)),
            .line: Set(typ.lines.map(\.code)),
            .point: Set(typ.points.map(\.code))
        ]
    }
}
