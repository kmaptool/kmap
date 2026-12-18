/// Those of 1 file are applied in this order.
enum PatchEdits {
    static let all: [PatchEdit] =
        LineLengthEdits.all
        + LineOrderEdits.all
        + ShapeLiftEdits.all
        + EmptyLevelEdits.all
        + ClipOverlapEdits.all
        + HeightEdits.all
        + GeorgianEdits.all
        + OverviewWrapEdits.all
        + WrappedHeightEdits.all
        + SeaEdits.all
}
