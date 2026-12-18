/// Heights across 180 degrees.
/// GPL as mkgmap, see NOTICE.md.
enum WrappedHeightEdits {
    private static let demFile = "uk/me/parabola/imgfmt/app/dem/DEMFile.java"
    private static let heights = "uk/me/parabola/mkgmap/reader/hgt/HGTConverter.java"

    static let all: [PatchEdit] = [
        // The limit would cut the frame, which wraps by itself.
        PatchEdit(
            demFile,
            "\t\ttreRight = Math.min(treRight, Utils.MAX_LON_MAP_UNITS);\n",
            "\t\tif (area.getMaxLong() <= Utils.MAX_LON_MAP_UNITS)\n"
                + "\t\t\ttreRight = Math.min(treRight, Utils.MAX_LON_MAP_UNITS);\n"
        ),
        PatchEdit(
            heights,
            "\t\tif (minLon < -180) minLon = -180;\n\t\tif (maxLon > 180) maxLon = 180;\n",
            ""
        ),
        PatchEdit(
            heights,
            "Area rdrBbox = new Area(lat, lon, lat+1.0, lon+1.0); \n",
            "int kmapLon = lon >= 180 ? lon - 360 : lon < -180 ? lon + 360 : lon;\n"
                + "\t\t\t\tArea rdrBbox = new Area(lat, kmapLon, lat+1.0, kmapLon+1.0);\n"
        ),
        PatchEdit(
            heights,
            "\t\tdemArea = demPolygonMapUnits;\n",
            """
            \t\tjava.awt.geom.Area kmapPoly = demPolygonMapUnits;
            \t\tif (kmapPoly != null && (bbox.getMaxLong() > Utils.MAX_LON_MAP_UNITS
            \t\t\t\t|| bbox.getMinLong() < -Utils.MAX_LON_MAP_UNITS)) {
            \t\t\tkmapPoly = new java.awt.geom.Area(demPolygonMapUnits);
            \t\t\tfor (int kmapShift : new int[] { 1 << 24, -(1 << 24) })
            \t\t\t\tkmapPoly.add(demPolygonMapUnits.createTransformedArea(
            \t\t\t\t\t\tjava.awt.geom.AffineTransform.getTranslateInstance(kmapShift, 0)));
            \t\t}
            \t\tdemArea = kmapPoly;

            """
        ),
        // Unwrapped, as the rectangle of its DEM tile.
        PatchEdit(
            heights,
            "double xTest = px / 256.0;",
            "double xTest = ((long) lon32 + (long) x * pointsDistanceLon) / 256.0;"
        ),
        PatchEdit(
            heights,
            "HGTReader rdr = new HGTReader(lat, lon, paths);",
            "HGTReader rdr = new HGTReader(lat, kmapLon, paths);"
        ),
        PatchEdit(
            heights,
            "\t\t\t\t// check for 180\u{00B0} problems, they cause integer overflow \n\t\t\t\tif (lon32 > 0 && px <= 0)\n"
                + "\t\t\t\t\tneedHeight = false;\n",
            ""
        )
    ]
}
