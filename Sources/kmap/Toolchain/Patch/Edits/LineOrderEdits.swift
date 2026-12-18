/// Which line is drawn over another. Each rank is laid out in subdivisions of its own, lowest
/// first: a river and the road over it are rarely in 1 subdivision.
/// GPL as mkgmap, see NOTICE.md.
enum LineOrderEdits {
    private static let builder = "uk/me/parabola/mkgmap/build/MapBuilder.java"
    private static let area = "uk/me/parabola/mkgmap/build/MapArea.java"
    private static let splitter = "uk/me/parabola/mkgmap/build/MapSplitter.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            builder,
            "\t\torderByDecreasingArea = props.getProperty(\"order-by-decreasing-area\", false);",
            "\t\torderByDecreasingArea = props.getProperty(\"order-by-decreasing-area\", false);\n"
                + "\t\t// kmap: --x-line-draw-order=0x0f:2,0x11f14:6 -- a type and its rank.\n"
                + "\t\t// Anything the option leaves out is rank 0, painted under all of them.\n"
                + "\t\tString kmapOrder = props.getProperty(\"line-draw-order\", null);\n"
                + "\t\tif (kmapOrder != null) {\n"
                + "\t\t\tjava.util.Map<Integer, Integer> kmapRanks = new java.util.HashMap<>();\n"
                + "\t\t\tfor (String kmapOne : kmapOrder.split(\",\")) {\n"
                + "\t\t\t\tString kmapItem = kmapOne.trim();\n"
                + "\t\t\t\tint kmapCut = kmapItem.indexOf(':');\n"
                + "\t\t\t\tif (kmapCut < 0)\n"
                + "\t\t\t\t\tcontinue;\n"
                + "\t\t\t\tkmapRanks.put(Integer.decode(kmapItem.substring(0, kmapCut).trim()),\n"
                + "\t\t\t\t\t\tInteger.decode(kmapItem.substring(kmapCut + 1).trim()));\n"
                + "\t\t\t}\n"
                + "\t\t\tMapArea.kmapLineRank = kmapRanks;\n"
                + "\t\t}"
        ),
        PatchEdit(
            area,
            "\tprivate final boolean splitPolygonsIntoArea;",
            "\tprivate final boolean splitPolygonsIntoArea;\n"
                + "\t/** kmap: type -> drawing rank, from --x-line-draw-order. */\n"
                + "\tpublic static volatile java.util.Map<Integer, Integer> kmapLineRank = java.util.Collections.emptyMap();\n"
                + "\t/** kmap: the rank of the lines this area takes, while it is being filled. */\n"
                + "\tprivate int kmapBranch = -1;\n\n"
                + "\t/** kmap: the rank a line is drawn at -- 0 for anything the option leaves out. */\n"
                + "\tstatic int kmapRankOf(MapLine line) {\n"
                + "\t\tInteger kmapR = kmapLineRank.get(line.getType());\n"
                + "\t\treturn kmapR == null ? 0 : kmapR;\n"
                + "\t}"
        ),
        PatchEdit(
            area,
            "\tpublic MapArea(MapDataSource src, int resolution, boolean splitPolygonsIntoArea) {",
            "\t/** kmap: the part of a source drawn at one rank. The points and the shapes\n"
                + "\t * travel with rank 0, the branch laid out first, so nothing is counted twice. */\n"
                + "\tpublic MapArea(MapDataSource src, int resolution, boolean splitPolygonsIntoArea,\n"
                + "\t\t\tint kmapBranch) {\n"
                + "\t\tthis.areaResolution = 0;\n"
                + "\t\tthis.bounds = src.getBounds();\n"
                + "\t\tthis.splitPolygonsIntoArea = splitPolygonsIntoArea;\n"
                + "\t\tthis.kmapBranch = kmapBranch;\n"
                + "\t\tif (kmapBranch == 0) {\n"
                + "\t\t\tfor (MapPoint p : src.getPoints()) {\n"
                + "\t\t\t\tif (p.getMaxResolution() < resolution)\n"
                + "\t\t\t\t\tcontinue;\n"
                + "\t\t\t\tif (bounds.contains(p.getLocation()))\n"
                + "\t\t\t\t\taddPoint(p);\n"
                + "\t\t\t}\n"
                + "\t\t}\n"
                + "\t\taddLines(src, resolution);\n"
                + "\t\tif (kmapBranch == 0)\n"
                + "\t\t\taddPolygons(src, resolution);\n"
                + "\t\tthis.areaResolution = resolution;\n"
                + "\t}\n\n"
                + "\tpublic MapArea(MapDataSource src, int resolution, boolean splitPolygonsIntoArea) {"
        ),
        PatchEdit(
            area,
            "\t\tfor (MapLine l : src.getLines()) {\n\t\t\tif (l.getMaxResolution() < resolution)\n\t\t\t\tcontinue;",
            "\t\tfor (MapLine l : src.getLines()) {\n\t\t\tif (l.getMaxResolution() < resolution)\n\t\t\t\tcontinue;\n"
                + "\t\t\tif (kmapBranch >= 0 && kmapRankOf(l) != kmapBranch)\n"
                + "\t\t\t\tcontinue;"
        ),
        PatchEdit(
            splitter,
            "\t\tMapArea ma = initialArea(mapSource, orderByDecreasingArea);\n\t\tMapArea[] origArea = {ma};",
            "\t\t// kmap: one branch of subdivisions per rank, laid out from the lowest up.\n"
                + "\t\t// The receiver paints subdivision by subdivision, so a river -- rank 0,\n"
                + "\t\t// like everything the option does not name -- is painted before any road,\n"
                + "\t\t// and a street before the trunk it joins, wherever on the map they meet.\n"
                + "\t\t// Each branch is split by the same rules, so every size limit still holds.\n"
                + "\t\tint kmapTop = 0;\n"
                + "\t\tfor (int kmapR : MapArea.kmapLineRank.values())\n"
                + "\t\t\tkmapTop = Math.max(kmapTop, kmapR);\n"
                + "\t\tList<MapArea> kmapFirst = new ArrayList<>();\n"
                + "\t\tfor (int kmapR = 1; kmapR <= kmapTop; kmapR++) {\n"
                + "\t\t\tMapArea kmapUp = new MapArea(mapSource, zoom.getResolution(),\n"
                + "\t\t\t\t\torderByDecreasingArea, kmapR);\n"
                + "\t\t\tif (!kmapUp.hasData())\n"
                + "\t\t\t\tcontinue;\n"
                + "\t\t\tMapArea[] kmapAreas = splitMaxSize(kmapUp);\n"
                + "\t\t\tif (kmapAreas == null)\n"
                + "\t\t\t\tkmapFirst.add(kmapUp);\n"
                + "\t\t\telse\n"
                + "\t\t\t\taddAreasToList(kmapAreas, kmapFirst, 0);\n"
                + "\t\t}\n"
                + "\t\tMapArea ma = kmapTop == 0 ? initialArea(mapSource, orderByDecreasingArea)\n"
                + "\t\t\t\t: new MapArea(mapSource, zoom.getResolution(), orderByDecreasingArea, 0);\n"
                + "\t\tMapArea[] origArea = {ma};"
        ),
        PatchEdit(
            splitter,
            "\t\tif (areas == null) {\n\t\t\tlog.warn(\"initial split returned null for\", ma);\n\t\t\treturn origArea;\n\t\t}",
            "\t\tif (areas == null) {\n\t\t\tlog.warn(\"initial split returned null for\", ma);\n"
                + "\t\t\tif (!kmapFirst.isEmpty()) {\n"
                + "\t\t\t\tif (ma.hasData())\n"
                + "\t\t\t\t\tkmapFirst.add(0, ma);\n"
                + "\t\t\t\treturn kmapFirst.toArray(new MapArea[0]);\n"
                + "\t\t\t}\n"
                + "\t\t\treturn origArea;\n\t\t}"
        ),
        PatchEdit(
            splitter,
            "\t\tList<MapArea> alist = new ArrayList<>();\n\t\taddAreasToList(areas, alist, 0);",
            "\t\tList<MapArea> alist = new ArrayList<>();\n\t\taddAreasToList(areas, alist, 0);\n"
                + "\t\t// kmap: the ranked branches follow the unranked one, lowest rank first.\n"
                + "\t\talist.addAll(kmapFirst);"
        )
    ]
}
