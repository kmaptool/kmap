/// An overview map across 180 degrees.
/// GPL as mkgmap, see NOTICE.md.
enum OverviewWrapEdits {
    private static let overview = "uk/me/parabola/mkgmap/combiners/OverviewBuilder.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            overview,
            "\tprivate Area bounds;\n",
            "\tprivate Area bounds;\n\t/** kmap: map units, see --x-overview-wrap. */\n"
                + "\tprivate int kmapWrap = Integer.MIN_VALUE;\n"
        ),
        PatchEdit(
            overview,
            "\t\toverviewMapnumber = args.get(\"overview-mapnumber\", \"63240000\");\n",
            "\t\toverviewMapnumber = args.get(\"overview-mapnumber\", \"63240000\");\n"
                + "\t\tString kmapW = args.get(\"overview-wrap\", null);\n"
                + "\t\tif (kmapW != null)\n\t\t\tkmapWrap = Integer.parseInt(kmapW);\n"
        ),
        PatchEdit(
            overview,
            "\tpublic Area getBounds() {\n\t\tif (bounds != null)",
            """
            \t/** kmap: a coordinate as the overview reads it. */
            \tprivate Coord kmapEast(Coord c) {
            \t\tif (c.getLongitude() >= kmapWrap)
            \t\t\treturn c;
            \t\treturn Coord.makeHighPrecCoord(c.getHighPrecLat(), c.getHighPrecLon() + ((1 << 24) << Coord.DELTA_SHIFT));
            \t}

            \tprivate List<Coord> kmapEast(List<Coord> points) {
            \t\tif (kmapWrap == Integer.MIN_VALUE)
            \t\t\treturn points;
            \t\tList<Coord> out = new ArrayList<>(points.size());
            \t\tfor (Coord c : points)
            \t\t\tout.add(kmapEast(c));
            \t\treturn out;
            \t}

            \tpublic Area getBounds() {
            \t\tif (bounds != null)
            """
        ),
        PatchEdit(
            overview,
            "\t\t\t\tif (!sourceBounds.contains(point.getLocation())){",
            "\t\t\t\tCoord kmapAt = kmapEast(point.getLocation());\n"
                + "\t\t\t\tif (!sourceBounds.contains(kmapAt)){"
        ),
        PatchEdit(
            overview,
            "\t\t\t\tmp.setLocation(point.getLocation());",
            "\t\t\t\tmp.setLocation(kmapAt);"
        ),
        PatchEdit(
            overview,
            "\t\t\t\tml.setPoints(points);",
            "\t\t\t\tml.setPoints(kmapEast(points));"
        ),
        PatchEdit(
            overview,
            "\t\t\t\tms.setPoints(points);",
            "\t\t\t\tms.setPoints(kmapEast(points));"
        ),
        PatchEdit(
            overview,
            "\t\tList<Coord> points = bounds.toCoords();\n\t\tpoints.forEach(overviewSource::addToBounds);\n"
                + "\t\toverviewSource.addToTileAreaPath(points);\n",
            "\t\tList<Coord> kmapPlain = bounds.toCoords();\n"
                + "\t\tList<Coord> points = kmapEast(kmapPlain);\n"
                + "\t\tpoints.forEach(overviewSource::addToBounds);\n"
                + "\t\toverviewSource.addToTileAreaPath(kmapPlain);\n"
        )
    ]
}
