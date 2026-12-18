/// How far past its frame a tile draws. Roads keep the frame: routing joins the tiles on it.
/// GPL as mkgmap, see NOTICE.md.
enum ClipOverlapEdits {
    private static let clipper = "uk/me/parabola/mkgmap/general/AreaClipper.java"
    private static let converter = "uk/me/parabola/mkgmap/osmstyle/StyledConverter.java"
    private static let relation = "uk/me/parabola/mkgmap/reader/osm/MultiPolygonRelation.java"
    private static let saver = "uk/me/parabola/mkgmap/reader/osm/ElementSaver.java"
    private static let remover = "uk/me/parabola/mkgmap/reader/osm/UnusedElementsRemoverHook.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            clipper,
            "\tprivate final Area bbox;\n\n\tpublic AreaClipper(Area bbox) {\n\t\tthis.bbox = bbox;\n\t}",
            """
            \tprivate final Area bbox;
            \tprivate final Area shapeBbox;
            \tprivate final java.util.Map<Integer, Integer> exactTypes;
            \tprivate final java.util.Map<Integer, Area> narrowBoxes = new java.util.HashMap<>();
            \tprivate final java.util.Set<Integer> wholeTypes;
            \tprivate final java.util.Set<Integer> lineOverlapTypes;

            \tpublic AreaClipper(Area bbox) {
            \t\tthis(bbox, 0, java.util.Collections.emptyMap(), java.util.Collections.emptySet(),
            \t\t\t\tjava.util.Collections.emptySet());
            \t}

            \t/** kmap: shapes clip to a box grown by shapeOverlap and lines to the tile
            \t * exactly, except the drawn-but-not-routed ones named in lineOverlap. */
            \tpublic AreaClipper(Area bbox, int shapeOverlap, java.util.Map<Integer, Integer> exact,
            \t\t\tjava.util.Set<Integer> whole, java.util.Set<Integer> lineOverlap) {
            \t\tthis.bbox = bbox;
            \t\tthis.lineOverlapTypes = lineOverlap == null ? java.util.Collections.emptySet() : lineOverlap;
            \t\tthis.exactTypes = exact == null ? java.util.Collections.emptyMap() : exact;
            \t\tthis.wholeTypes = whole == null ? java.util.Collections.emptySet() : whole;
            \t\tif (bbox == null || shapeOverlap <= 0) {
            \t\t\tthis.shapeBbox = bbox;
            \t\t} else {
            \t\t\tthis.shapeBbox = new Area(bbox.getMinLat() - shapeOverlap,
            \t\t\t\t\tbbox.getMinLong() - shapeOverlap,
            \t\t\t\t\tbbox.getMaxLat() + shapeOverlap,
            \t\t\t\t\tbbox.getMaxLong() + shapeOverlap);
            \t\t}
            \t}

            \t/** kmap: the tile grown by one type's OWN margin. The land layer wants a few
            \t * hundred units -- enough that rounding at the coarse levels cannot pull its
            \t * edge inside the frame, and far short of the shape overlap, which would lay
            \t * opaque ground kilometres into the neighbour. Cached: asked once per shape. */
            \tprivate Area kmapNarrow(int margin) {
            \t\tif (bbox == null || margin <= 0)
            \t\t\treturn bbox;
            \t\treturn narrowBoxes.computeIfAbsent(margin, kmapM -> new Area(
            \t\t\t\tbbox.getMinLat() - kmapM, bbox.getMinLong() - kmapM,
            \t\t\t\tbbox.getMaxLat() + kmapM, bbox.getMaxLong() + kmapM));
            \t}
            """
        ),
        PatchEdit(
            clipper,
            "\t\tif (bbox == null || bbox.contains(shape.getBounds())){",
            "\t\tint kmapT = shape.getType();\n"
                + "\t\t// kmap: a hatch is handed over whole -- every tile that holds any of it\n"
                + "\t\t// gets the same uncut shape, so the copies share a bounding box and the\n"
                + "\t\t// receiver gives them the same pattern phase. Giving it to one tile only,\n"
                + "\t\t// by centre, was tried and lost the parts outside that tile: the device\n"
                + "\t\t// does clip a tile to its own frame when it becomes the active one.\n"
                + "\t\tArea kmapBox = wholeTypes.contains(kmapT) ? null\n"
                + "\t\t\t\t: exactTypes.containsKey(kmapT)\n"
                + "\t\t\t\t\t? kmapNarrow(exactTypes.get(kmapT)) : shapeBbox;\n"
                + "\t\tif (kmapBox == null || kmapBox.contains(shape.getBounds())){"
        ),
        PatchEdit(
            clipper,
            "ShapeSplitter.clipToBounds(shape.getPoints(), bbox, null)",
            "ShapeSplitter.clipToBounds(shape.getPoints(), kmapBox, null)"
        ),
        // Not routed, they may pass the frame.
        PatchEdit(
            clipper,
            "\t\tif (bbox == null || bbox.insideBoundary(line.getBounds())){",
            "\t\tArea kmapLineBox = lineOverlapTypes.contains(line.getType()) ? shapeBbox : bbox;\n"
                + "\t\tif (kmapLineBox == null || kmapLineBox.insideBoundary(line.getBounds())){"
        ),
        PatchEdit(
            clipper,
            "\t\tList<List<Coord>> list = LineClipper.clip(bbox, line.getPoints());",
            "\t\tList<List<Coord>> list = LineClipper.clip(kmapLineBox, line.getPoints());"
        ),
        PatchEdit(
            converter,
            "\t\tdriveOn = props.getProperty(\"drive-on\", null);",
            "\t\tshapeClipOverlap = props.getProperty(\"shape-clip-overlap\", 0);\n"
                + "\t\t// kmap: each entry is a type, optionally with its own margin after a\n"
                + "\t\t// colon -- 0x27:256 means the land clips 256 units past the frame.\n"
                + "\t\t// A bare type means the exact frame, as before.\n"
                + "\t\tshapeClipExact = new java.util.HashMap<>();\n"
                + "\t\tString kmapList = props.getProperty(\"shape-clip-exact\", null);\n"
                + "\t\tif (kmapList != null)\n"
                + "\t\t\tfor (String kmapOne : kmapList.split(\",\")) {\n"
                + "\t\t\t\tString kmapItem = kmapOne.trim();\n"
                + "\t\t\t\tif (kmapItem.isEmpty())\n"
                + "\t\t\t\t\tcontinue;\n"
                + "\t\t\t\tint kmapCut = kmapItem.indexOf(':');\n"
                + "\t\t\t\tString kmapKey = kmapCut < 0 ? kmapItem\n"
                + "\t\t\t\t\t\t: kmapItem.substring(0, kmapCut).trim();\n"
                + "\t\t\t\tint kmapMargin = kmapCut < 0 ? 0\n"
                + "\t\t\t\t\t\t: Integer.decode(kmapItem.substring(kmapCut + 1).trim());\n"
                + "\t\t\t\tshapeClipExact.put(Integer.decode(kmapKey), kmapMargin);\n"
                + "\t\t\t}\n"
                + "\t\tshapeClipWhole = new java.util.HashSet<>();\n"
                + "\t\tString kmapW = props.getProperty(\"shape-clip-whole\", null);\n"
                + "\t\tif (kmapW != null)\n"
                + "\t\t\tfor (String kmapTwo : kmapW.split(\",\"))\n"
                + "\t\t\t\tif (!kmapTwo.trim().isEmpty())\n"
                + "\t\t\t\t\tshapeClipWhole.add(Integer.decode(kmapTwo.trim()));\n"
                + "\t\tlineClipOverlap = new java.util.HashSet<>();\n"
                + "\t\tString kmapL = props.getProperty(\"line-clip-overlap\", null);\n"
                + "\t\tif (kmapL != null)\n"
                + "\t\t\tfor (String kmapThree : kmapL.split(\",\"))\n"
                + "\t\t\t\tif (!kmapThree.trim().isEmpty())\n"
                + "\t\t\t\t\tlineClipOverlap.add(Integer.decode(kmapThree.trim()));\n"
                + "\t\tdriveOn = props.getProperty(\"drive-on\", null);"
        ),
        PatchEdit(
            converter,
            "\tprivate final MapCollector collector;",
            "\tprivate final MapCollector collector;\n\tprivate final int shapeClipOverlap;\n"
                + "\tprivate final java.util.Map<Integer, Integer> shapeClipExact;\n"
                + "\tprivate final java.util.Set<Integer> shapeClipWhole;\n"
                + "\tprivate final java.util.Set<Integer> lineClipOverlap;"
        ),
        PatchEdit(
            converter,
            "\t\tthis.clipper = new AreaClipper(bbox);",
            "\t\tthis.clipper = new AreaClipper(bbox, shapeClipOverlap, shapeClipExact,\n"
                + "\t\t\t\tshapeClipWhole, lineClipOverlap);"
        ),
        // A multipolygon is cut while its relation is put together, not by `AreaClipper`.
        PatchEdit(
            relation,
            "\t\tthis.tileWayMap = wayMap;\n\t\tthis.tileBounds = bbox;\n"
                + "\t\t// create an Area for the bbox to clip the polygons\n"
                + "\t\ttileArea = Java2DConverter.createBoundsArea(tileBounds); ",
            """
            \t\tthis(other, wayMap, bbox, 0);
            \t}

            \t/** kmap: the CLIPPING area is grown; tileBounds stays the real tile. */
            \tpublic MultiPolygonRelation(Relation other, Map<Long, Way> wayMap,
            \t\t\tuk.me.parabola.imgfmt.app.Area bbox, int shapeOverlap) {
            \t\tthis.tileWayMap = wayMap;
            \t\tthis.tileBounds = bbox;
            \t\tuk.me.parabola.imgfmt.app.Area clipBounds = bbox;
            \t\tif (bbox != null && shapeOverlap > 0) {
            \t\t\tclipBounds = new uk.me.parabola.imgfmt.app.Area(bbox.getMinLat() - shapeOverlap,
            \t\t\t\t\tbbox.getMinLong() - shapeOverlap,
            \t\t\t\t\tbbox.getMaxLat() + shapeOverlap,
            \t\t\t\t\tbbox.getMaxLong() + shapeOverlap);
            \t\t}
            \t\tkmapClipBounds = clipBounds;
            \t\ttileArea = Java2DConverter.createBoundsArea(clipBounds); 
            """
        ),
        // A relation without a way inside the tile is dropped before that.
        PatchEdit(
            relation,
            "\tprivate Area tileArea;",
            "\tprivate Area tileArea;\n"
                + "\t/** kmap: the tile frame grown by the shape overlap, or the frame itself. */\n"
                + "\tprivate uk.me.parabola.imgfmt.app.Area kmapClipBounds;"
        ),
        PatchEdit(
            relation,
            "\t\tif (w.getPoints().stream().anyMatch(tileBounds::contains))",
            "\t\tif (w.getPoints().stream().anyMatch(kmapClipBounds::contains))"
        ),
        PatchEdit(
            relation,
            "\t\t\tif (lineCutsBbox(w.getPoints().get(i), w.getPoints().get(i + 1))) {",
            "\t\t\tif (kmapLineCutsClip(w.getPoints().get(i), w.getPoints().get(i + 1))) {"
        ),
        PatchEdit(
            relation,
            "\tprivate boolean lineCutsBbox(Coord p1, Coord p2) {",
            """
            \t/** kmap: lineCutsBbox against the grown frame, for the outside test alone. */
            \tprivate boolean kmapLineCutsClip(Coord p1, Coord p2) {
            \t\tuk.me.parabola.imgfmt.app.Area b = kmapClipBounds;
            \t\tCoord nw = new Coord(b.getMaxLat(), b.getMinLong());
            \t\tCoord sw = new Coord(b.getMinLat(), b.getMinLong());
            \t\tCoord se = new Coord(b.getMinLat(), b.getMaxLong());
            \t\tCoord ne = new Coord(b.getMaxLat(), b.getMaxLong());
            \t\treturn linesCutEachOther(nw, sw, p1, p2)
            \t\t\t\t|| linesCutEachOther(sw, se, p1, p2)
            \t\t\t\t|| linesCutEachOther(se, ne, p1, p2)
            \t\t\t\t|| linesCutEachOther(ne, nw, p1, p2);
            \t}

            \tprivate boolean lineCutsBbox(Coord p1, Coord p2) {
            """
        ),
        PatchEdit(
            saver,
            "\tpublic ElementSaver(EnhancedProperties args) {",
            "\tprivate final int shapeClipOverlap;\n\n"
                + "\tpublic ElementSaver(EnhancedProperties args) {\n"
                + "\t\tshapeClipOverlap = args.getProperty(\"shape-clip-overlap\", 0);"
        ),
        PatchEdit(
            saver,
            "return new MultiPolygonRelation(rel, wayMap, getBoundingBox());",
            "return new MultiPolygonRelation(rel, wayMap, getBoundingBox(), shapeClipOverlap);"
        ),
        // So are ways without a point inside it.
        PatchEdit(
            remover,
            "\tprivate ElementSaver saver;",
            "\tprivate ElementSaver saver;\n"
                + "\t/** kmap: how far past its own frame a tile may paint a shape. */\n"
                + "\tprivate int shapeClipOverlap;"
        ),
        PatchEdit(
            remover,
            "\t\tthis.saver = saver;",
            "\t\tthis.saver = saver;\n"
                + "\t\tshapeClipOverlap = props.getProperty(\"shape-clip-overlap\", 0);"
        ),
        PatchEdit(
            remover,
            "\t\tRectangle bboxRect = new Rectangle(bbox.getMinLong(), bbox.getMinLat(), bbox.getWidth(), bbox.getHeight());",
            "\t\tfinal Area wayBox = shapeClipOverlap <= 0 ? bbox\n"
                + "\t\t\t\t: new Area(bbox.getMinLat() - shapeClipOverlap,\n"
                + "\t\t\t\t\t\tbbox.getMinLong() - shapeClipOverlap,\n"
                + "\t\t\t\t\t\tbbox.getMaxLat() + shapeClipOverlap,\n"
                + "\t\t\t\t\t\tbbox.getMaxLong() + shapeClipOverlap);\n"
                + "\t\tRectangle bboxRect = new Rectangle(wayBox.getMinLong(), wayBox.getMinLat(),\n"
                + "\t\t\t\twayBox.getWidth(), wayBox.getHeight());"
        ),
        PatchEdit(
            remover,
            "\t\t\t\tif (bbox.contains(c)) {",
            "\t\t\t\tif (wayBox.contains(c)) {"
        )
    ]
}
