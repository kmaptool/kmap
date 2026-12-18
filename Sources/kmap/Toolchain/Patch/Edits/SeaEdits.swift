/// The precompiled sea, for the overlap of a tile and across 180 degrees.
/// GPL as mkgmap, see NOTICE.md.
enum SeaEdits {
    private static let sea = "uk/me/parabola/mkgmap/reader/osm/SeaGenerator.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            sea,
            "\tprivate Area tileBounds;",
            "\tprivate Area tileBounds;\n\t/** kmap: how far past its frame a tile paints a shape. */\n\tprivate int kmapOverlap;"
        ),
        PatchEdit(
            sea,
            "\t\tthis.saver = saver;\n",
            "\t\tthis.saver = saver;\n\t\tkmapOverlap = props.getProperty(\"shape-clip-overlap\", 0);\n"
        ),
        PatchEdit(
            sea,
            "\tprivate List<String> getPrecompKeyNames() {\n\t\tArea bounds = saver.getBoundingBox();",
            """
            \tprivate List<String> getPrecompKeyNames() {
            \t\tArea kmapTile = saver.getBoundingBox();
            \t\tArea bounds = kmapOverlap <= 0 ? kmapTile : new Area(
            \t\t\t\tMath.max(MIN_LAT, kmapTile.getMinLat() - kmapOverlap), kmapTile.getMinLong() - kmapOverlap,
            \t\t\t\tMath.min(MAX_LAT, kmapTile.getMaxLat() + kmapOverlap), kmapTile.getMaxLong() + kmapOverlap);
            """
        ),
        PatchEdit(
            sea,
            "\tprivate static String getTileName(String precompKey){\n",
            """
            \t/** kmap: a cell's longitude on the circle. */
            \tprivate static int kmapOnCircle(int lon) {
            \t\tif (lon >= MAX_LON)
            \t\t\treturn lon - 2 * MAX_LON;
            \t\tif (lon < MIN_LON)
            \t\t\treturn lon + 2 * MAX_LON;
            \t\treturn lon;
            \t}

            \t/** kmap: how far a key's cell lies from its stored cell. */
            \tprivate static int kmapShift(String precompKey) {
            \t\tint lon = Integer.parseInt(KEY_SPLITTER.split(precompKey)[1]);
            \t\treturn lon - kmapOnCircle(lon);
            \t}

            \tprivate static String getTileName(String precompKey){

            """
        ),
        PatchEdit(
            sea,
            "\t\tint lonIndex = (MAX_LON-lon) / PRECOMP_RASTER;\n",
            "\t\tint lonIndex = (MAX_LON-kmapOnCircle(lon)) / PRECOMP_RASTER;\n"
        ),
        PatchEdit(
            sea,
            "\t\tcase MIXED_TILE: return pi.precompSeaPrefix + precompKey + pi.precompSeaExt; \n",
            "\t\tcase MIXED_TILE: return pi.precompSeaPrefix + lat + \"_\" + kmapOnCircle(lon) + pi.precompSeaExt;\n"
        ),
        PatchEdit(
            sea,
            "loadMixedTile(pd, tileName, landWays, seaWays, commonCoordMap);",
            "loadMixedTile(pd, tileName, landWays, seaWays, commonCoordMap, kmapShift(precompKey));"
        ),
        PatchEdit(
            sea,
            "\t\t\tLong2ObjectOpenHashMap<Coord> commonCoordMap) {\n\t\ttry {",
            "\t\t\tLong2ObjectOpenHashMap<Coord> commonCoordMap, int kmapShift) {\n\t\ttry {"
        ),
        PatchEdit(
            sea,
            "Collection<Way> seaPrecompWays = loadPrecompTile(is, tileName);\n",
            """
            Collection<Way> seaPrecompWays = loadPrecompTile(is, tileName);
            \t\t\t\tif (kmapShift != 0) {
            \t\t\t\t\t// A shared point stays shared: a ring stays closed.
            \t\t\t\t\tjava.util.Map<Coord, Coord> kmapMoved = new java.util.IdentityHashMap<>();
            \t\t\t\t\tfor (Way w : seaPrecompWays)
            \t\t\t\t\t\tw.getPoints().replaceAll(p -> kmapMoved.computeIfAbsent(p, q -> Coord.makeHighPrecCoord(
            \t\t\t\t\t\t\t\tq.getHighPrecLat(), q.getHighPrecLon() + (kmapShift << Coord.DELTA_SHIFT))));
            \t\t\t\t}

            """
        )
    ]
}
