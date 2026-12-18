/// A fill on a larger cover takes a type drawn over it: a glade mapped across a wood shows.
/// GPL as mkgmap, see NOTICE.md.
enum ShapeLiftEdits {
    private static let builder = "uk/me/parabola/mkgmap/build/MapBuilder.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            builder,
            "\tprivate boolean orderByDecreasingArea;",
            """
            \tprivate boolean orderByDecreasingArea;
            \t/** kmap: --x-shape-lift=0x55>0x5d,0x4f>0x5e:0x59,0x50 -- each fill with the
            \t * type it takes on a larger cover, and after the colon the covers. */
            \tprivate final java.util.Map<Integer, Integer> kmapLift = new java.util.HashMap<>();
            \tprivate final java.util.Set<Integer> kmapLiftCovers = new java.util.HashSet<>();

            \t/** kmap: a fill lying on a cover larger than itself takes the type drawn over
            \t * the covers. The areas are the ones before any clipping, so a wood cut by the
            \t * tile frame is still as large as it is on the ground. A fill counts as lying
            \t * on a cover when 1/4 of its corners are inside one: a meadow whose edge only
            \t * strays under the treeline stays where it is. */
            \tprivate void kmapLiftShapes(List<MapShape> shapes) {
            \t\tif (kmapLift.isEmpty())
            \t\t\treturn;
            \t\tList<MapShape> fills = new ArrayList<>();
            \t\tList<MapShape> covers = new ArrayList<>();
            \t\tfor (MapShape s : shapes) {
            \t\t\tif (kmapLift.containsKey(s.getType()))
            \t\t\t\tfills.add(s);
            \t\t\telse if (kmapLiftCovers.contains(s.getType()))
            \t\t\t\tcovers.add(s);
            \t\t}
            \t\tif (fills.isEmpty() || covers.isEmpty())
            \t\t\treturn;
            \t\tjava.util.Map<List<Coord>, KmapRing> rings = new java.util.IdentityHashMap<>();
            \t\t// The covers by the cells they reach, 2048 map units a side.
            \t\tfinal int kmapCell = 11;
            \t\tjava.util.Map<Long, List<MapShape>> grid = new java.util.HashMap<>();
            \t\tfor (MapShape c : covers) {
            \t\t\tArea b = c.getBounds();
            \t\t\tfor (int y = b.getMinLat() >> kmapCell; y <= b.getMaxLat() >> kmapCell; y++)
            \t\t\t\tfor (int x = b.getMinLong() >> kmapCell; x <= b.getMaxLong() >> kmapCell; x++)
            \t\t\t\t\tgrid.computeIfAbsent(((long) y << 32) ^ (x & 0xffffffffL),
            \t\t\t\t\t\t\tk -> new ArrayList<>()).add(c);
            \t\t}
            \t\tfinal int kmapMostCorners = 32;
            \t\tfor (MapShape f : fills) {
            \t\t\tlong area = Math.abs(f.getFullArea());
            \t\t\tArea fb = f.getBounds();
            \t\t\tjava.util.Set<MapShape> larger = java.util.Collections.newSetFromMap(
            \t\t\t\t\tnew java.util.IdentityHashMap<>());
            \t\t\tfor (int y = fb.getMinLat() >> kmapCell; y <= fb.getMaxLat() >> kmapCell; y++)
            \t\t\t\tfor (int x = fb.getMinLong() >> kmapCell; x <= fb.getMaxLong() >> kmapCell; x++) {
            \t\t\t\t\tList<MapShape> here = grid.get(((long) y << 32) ^ (x & 0xffffffffL));
            \t\t\t\t\tif (here == null)
            \t\t\t\t\t\tcontinue;
            \t\t\t\t\tfor (MapShape c : here)
            \t\t\t\t\t\tif (Math.abs(c.getFullArea()) > area && c.getBounds().intersects(fb))
            \t\t\t\t\t\t\tlarger.add(c);
            \t\t\t\t}
            \t\t\tif (larger.isEmpty())
            \t\t\t\tcontinue;
            \t\t\tList<Coord> corners = f.getPoints();
            \t\t\tint count = corners.size() - 1;
            \t\t\tif (count < 3)
            \t\t\t\tcontinue;
            \t\t\tint step = Math.max(1, count / kmapMostCorners);
            \t\t\tint tried = 0;
            \t\t\tint inside = 0;
            \t\t\tfor (int i = 0; i < count; i += step) {
            \t\t\t\tCoord corner = corners.get(i);
            \t\t\t\ttried++;
            \t\t\t\tfor (MapShape c : larger) {
            \t\t\t\t\tif (c.getBounds().contains(corner)
            \t\t\t\t\t\t\t&& rings.computeIfAbsent(c.getPoints(), KmapRing::new).isIn(corner)) {
            \t\t\t\t\t\tinside++;
            \t\t\t\t\t\tbreak;
            \t\t\t\t\t}
            \t\t\t\t}
            \t\t\t}
            \t\t\tif (inside * 4 >= tried)
            \t\t\t\tf.setType(kmapLift.get(f.getType()));
            \t\t}
            \t}
            \t/** kmap: IsInUtil.isPointInShape with the same answer, asking only the edges that
            \t * reach the point's latitude: the others can neither cross the ray nor touch the
            \t * point. The edges are kept in bands of latitude, about 8 to a band. */
            \tprivate static final class KmapRing {
            \t\tprivate static final int EPS = 4;
            \t\tprivate final int[] lat;
            \t\tprivate final int[] lon;
            \t\tprivate int base;
            \t\tprivate int top = -1;
            \t\tprivate int shift;
            \t\tprivate int[] bandStart;
            \t\tprivate int[] bandEdges;

            \t\tKmapRing(List<Coord> points) {
            \t\t\tint n = points.size();
            \t\t\tlat = new int[n];
            \t\t\tlon = new int[n];
            \t\t\tfor (int i = 0; i < n; i++) {
            \t\t\t\tlat[i] = points.get(i).getHighPrecLat();
            \t\t\t\tlon[i] = points.get(i).getHighPrecLon();
            \t\t\t}
            \t\t\tint edges = n - 1;
            \t\t\tif (edges < 1)
            \t\t\t\treturn;
            \t\t\tint[] lo = new int[edges];
            \t\t\tint[] hi = new int[edges];
            \t\t\tbase = Integer.MAX_VALUE;
            \t\t\ttop = Integer.MIN_VALUE;
            \t\t\tfor (int i = 0; i < edges; i++) {
            \t\t\t\tlo[i] = Math.min(lat[i], lat[i + 1]) - EPS;
            \t\t\t\thi[i] = Math.max(lat[i], lat[i + 1]) + EPS;
            \t\t\t\tbase = Math.min(base, lo[i]);
            \t\t\t\ttop = Math.max(top, hi[i]);
            \t\t\t}
            \t\t\tlong span = (long) top - base + 1;
            \t\t\twhile ((span >> shift) > Math.max(1, edges / 8))
            \t\t\t\tshift++;
            \t\t\t// Long edges are filed in many bands: widen them until that stays under 4 per edge.
            \t\t\tint bands;
            \t\t\tint[] at;
            \t\t\twhile (true) {
            \t\t\t\tbands = (int) ((span - 1) >> shift) + 1;
            \t\t\t\tat = new int[bands + 1];
            \t\t\t\tlong room = bands == 1 ? Long.MAX_VALUE : 4L * edges;
            \t\t\t\tfor (int i = 0; i < edges && room >= 0; i++) {
            \t\t\t\t\tint last = (hi[i] - base) >> shift;
            \t\t\t\t\tfor (int b = (lo[i] - base) >> shift; b <= last; b++)
            \t\t\t\t\t\tat[b + 1]++;
            \t\t\t\t\troom -= last - ((lo[i] - base) >> shift) + 1;
            \t\t\t\t}
            \t\t\t\tif (room >= 0)
            \t\t\t\t\tbreak;
            \t\t\t\tshift++;
            \t\t\t}
            \t\t\tfor (int b = 0; b < bands; b++)
            \t\t\t\tat[b + 1] += at[b];
            \t\t\tbandStart = at.clone();
            \t\t\tbandEdges = new int[at[bands]];
            \t\t\tfor (int i = 0; i < edges; i++)
            \t\t\t\tfor (int b = (lo[i] - base) >> shift; b <= (hi[i] - base) >> shift; b++)
            \t\t\t\t\tbandEdges[at[b]++] = i;
            \t\t}

            \t\tboolean isIn(Coord node) {
            \t\t\tint nodeLat = node.getHighPrecLat();
            \t\t\tint nodeLon = node.getHighPrecLon();
            \t\t\tif (nodeLat < base || nodeLat > top)
            \t\t\t\treturn false;
            \t\t\tint b = (nodeLat - base) >> shift;
            \t\t\tint rhs = 0;
            \t\t\tfor (int k = bandStart[b]; k < bandStart[b + 1]; k++) {
            \t\t\t\tint r = edge(bandEdges[k], nodeLat, nodeLon);
            \t\t\t\tif (r == 3)
            \t\t\t\t\treturn false;
            \t\t\t\tif (r == 1)
            \t\t\t\t\trhs++;
            \t\t\t}
            \t\t\treturn (rhs & 1) == 1;
            \t\t}

            \t\t/** The body of isPointInShape's loop for the edge from point i to i + 1:
            \t\t * 0 nothing, 1 a crossing on the right, 2 one on the left, 3 ON. */
            \t\tprivate int edge(int i, int nodeLat, int nodeLon) {
            \t\t\tint trailLat = lat[i], trailLon = lon[i];
            \t\t\tint leadLat = lat[i + 1], leadLon = lon[i + 1];
            \t\t\tint dLat = nodeLat - leadLat;
            \t\t\tint dLon = ((nodeLon - leadLon) << 2) >> 2;
            \t\t\tif ((long) dLat * dLat + (long) dLon * dLon < EPS * EPS)
            \t\t\t\treturn 3;
            \t\t\tint minLat = Math.min(leadLat, trailLat), maxLat = Math.max(leadLat, trailLat);
            \t\t\tint minLon = Math.min(leadLon, trailLon), maxLon = Math.max(leadLon, trailLon);
            \t\t\tif (minLat - EPS > nodeLat || maxLat + EPS < nodeLat)
            \t\t\t\treturn 0;
            \t\t\tif (minLon - EPS > nodeLon && minLat < nodeLat && maxLat > nodeLat)
            \t\t\t\treturn 1;
            \t\t\tif (maxLon + EPS < nodeLon && minLat < nodeLat && maxLat > nodeLat)
            \t\t\t\treturn 2;
            \t\t\tdouble lonDif = leadLat == trailLat ? Double.POSITIVE_INFINITY
            \t\t\t\t\t: nodeLon - trailLon - (double) (nodeLat - trailLat) / (leadLat - trailLat) * (leadLon - trailLon);
            \t\t\tif (minLon - EPS <= nodeLon && maxLon + EPS >= nodeLon) {
            \t\t\t\tdouble latDif = leadLon == trailLon ? Double.POSITIVE_INFINITY
            \t\t\t\t\t\t: nodeLat - trailLat - (double) (nodeLon - trailLon) / (leadLon - trailLon) * (leadLat - trailLat);
            \t\t\t\tdouble distSqrd;
            \t\t\t\tif (Double.isInfinite(lonDif))
            \t\t\t\t\tdistSqrd = latDif * latDif;
            \t\t\t\telse if (Double.isInfinite(latDif))
            \t\t\t\t\tdistSqrd = lonDif * lonDif;
            \t\t\t\telse if (Math.abs(lonDif) < EPS || Math.abs(latDif) < EPS)
            \t\t\t\t\treturn 3;
            \t\t\t\telse
            \t\t\t\t\tdistSqrd = lonDif * lonDif * latDif * latDif / (lonDif * lonDif + latDif * latDif);
            \t\t\t\tif (distSqrd < EPS * EPS)
            \t\t\t\t\treturn 3;
            \t\t\t}
            \t\t\tif ((trailLat <= nodeLat && leadLat > nodeLat) || (trailLat > nodeLat && leadLat <= nodeLat))
            \t\t\t\treturn lonDif < 0 ? 1 : 2;
            \t\t\treturn 0;
            \t\t}
            \t}
            """
        ),
        PatchEdit(
            builder,
            "\t\tpathsToHGT = props.getProperty(\"dem\", null);",
            """
            \t\tString kmapLiftOption = props.getProperty("shape-lift", null);
            \t\tint kmapOn = kmapLiftOption == null ? -1 : kmapLiftOption.indexOf(':');
            \t\tif (kmapOn > 0) {
            \t\t\tfor (String kmapPair : kmapLiftOption.substring(0, kmapOn).split(",")) {
            \t\t\t\tint kmapTo = kmapPair.indexOf('>');
            \t\t\t\tif (kmapTo > 0)
            \t\t\t\t\tkmapLift.put(Integer.decode(kmapPair.substring(0, kmapTo).trim()),
            \t\t\t\t\t\t\tInteger.decode(kmapPair.substring(kmapTo + 1).trim()));
            \t\t\t}
            \t\t\tfor (String kmapOne : kmapLiftOption.substring(kmapOn + 1).split(","))
            \t\t\t\tif (!kmapOne.trim().isEmpty())
            \t\t\t\t\tkmapLiftCovers.add(Integer.decode(kmapOne.trim()));
            \t\t}
            \t\tpathsToHGT = props.getProperty("dem", null);
            """
        ),
        PatchEdit(
            builder,
            "\tprivate void makeMapAreas(Map map, LoadableMapDataSource src) {\n",
            "\tprivate void makeMapAreas(Map map, LoadableMapDataSource src) {\n"
                + "\t\tkmapLiftShapes(src.getShapes());\n"
        )
    ]
}
