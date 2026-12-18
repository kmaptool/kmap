/// The empty level the format requires above the coarsest one: at 12 bits it is below every zoom.
/// GPL as mkgmap, see NOTICE.md.
enum EmptyLevelEdits {
    private static let builder = "uk/me/parabola/mkgmap/build/MapBuilder.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            builder,
            "\t\t\tif (levelInfo.getBits() <= maxBits)\n\t\t\t\tmaxBits = levelInfo.getBits() - 1;",
            "\t\t\tif (levelInfo.getBits() <= maxBits)\n\t\t\t\tmaxBits = levelInfo.getBits() - 1;\n"
                + "\t\t\t// kmap: park the mandatory empty top level far below any real zoom\n"
                + "\t\t\tif (maxBits > 12)\n\t\t\t\tmaxBits = 12;"
        )
    ]
}
