/// mkgmap writes a line with several bases to compare the lengths. They are counted instead: the
/// same bytes, sooner.
/// GPL as mkgmap, see NOTICE.md.
enum LineLengthEdits {
    private static let preparer = "uk/me/parabola/imgfmt/app/trergn/LinePreparer.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            preparer,
            "\tpublic BitWriter makeShortestBitStream(int minPointsRequired) {\n"
                + "\t\tBitWriter bsSimple = makeBitStream(minPointsRequired, xBase, yBase);",
            """
            \tpublic BitWriter makeShortestBitStream(int minPointsRequired) {
            \t\tBitWriter bsSimple = makeBitStream(minPointsRequired, xBase, yBase);
            \t\tif (bsSimple == null)
            \t\t\treturn bsSimple;
            \t\tint bestBits = bsSimple.getBitPosition();
            \t\tint xBestBase = xBase;
            \t\tint yBestBase = yBase;
            \t\tif (xBase > 0) {
            \t\t\tint notBetter = 0;
            \t\t\tint xTestBase = xBase - 1;
            \t\t\tboolean xSameSignBak = xSameSign;
            \t\t\tif (xSameSign) {
            \t\t\t\txSameSign = false;
            \t\t\t\t--xTestBase;
            \t\t\t}
            \t\t\tfor (; xTestBase >= 0; xTestBase--) {
            \t\t\t\tint bits = kmapBitLength(minPointsRequired, xTestBase, yBase);
            \t\t\t\tif (bits >= bestBits) {
            \t\t\t\t\tif (++notBetter >= 2)
            \t\t\t\t\t\tbreak;
            \t\t\t\t} else {
            \t\t\t\t\txBestBase = xTestBase;
            \t\t\t\t\tbestBits = bits;
            \t\t\t\t\txSameSignBak = false;
            \t\t\t\t}
            \t\t\t}
            \t\t\txSameSign = xSameSignBak;
            \t\t}
            \t\tif (yBase > 0) {
            \t\t\tint notBetter = 0;
            \t\t\tint yTestBase = yBase - 1;
            \t\t\tboolean ySameSignBak = ySameSign;
            \t\t\tif (ySameSign) {
            \t\t\t\tySameSign = false;
            \t\t\t\t--yTestBase;
            \t\t\t}
            \t\t\tfor (; yTestBase >= 0; yTestBase--) {
            \t\t\t\tint bits = kmapBitLength(minPointsRequired, xBestBase, yTestBase);
            \t\t\t\tif (bits >= bestBits) {
            \t\t\t\t\tif (++notBetter >= 2)
            \t\t\t\t\t\tbreak;
            \t\t\t\t} else {
            \t\t\t\t\tyBestBase = yTestBase;
            \t\t\t\t\tbestBits = bits;
            \t\t\t\t\tySameSignBak = false;
            \t\t\t\t}
            \t\t\t}
            \t\t\tySameSign = ySameSignBak;
            \t\t}
            \t\tif (xBestBase == xBase && yBestBase == yBase)
            \t\t\treturn bsSimple;
            \t\t// The sign flags now are the ones the best trial was counted with.
            \t\tBitWriter bsBest = makeBitStream(minPointsRequired, xBestBase, yBestBase);
            \t\treturn bsSimple.getLength() == bsBest.getLength() ? bsSimple : bsBest;
            \t}

            \t/** kmap: the bit position makeBitStream would end at, counted instead of written.
            \t * A width the writer refuses goes to the writer, so it fails as it would. */
            \tprivate int kmapBitLength(int minPointsRequired, int xb, int yb) {
            \t\tint xbits = base2Bits(xb) + (xSameSign ? 0 : 1);
            \t\tint ybits = base2Bits(yb) + (ySameSign ? 0 : 1);
            \t\tif (xbits >= 24 || ybits >= 24)
            \t\t\treturn makeBitStream(minPointsRequired, xb, yb).getBitPosition();
            \t\tint bits = 8 + (xSameSign ? 2 : 1) + (ySameSign ? 2 : 1) + (extTypeLine ? 1 : 0) + (extraBit ? 1 : 0);
            \t\tfor (int i = 0; i < deltas.length; i += 2) {
            \t\t\tint dx = deltas[i];
            \t\t\tint dy = deltas[i + 1];
            \t\t\tif (dx == 0 && dy == 0 && extraBit && !nodes[i / 2 + 1] && i + 2 != deltas.length)
            \t\t\t\tcontinue;
            \t\t\tbits += xSameSign ? xbits : kmapSignedBits(dx, xbits);
            \t\t\tbits += ySameSign ? ybits : kmapSignedBits(dy, ybits);
            \t\t\tif (extraBit)
            \t\t\t\tbits++;
            \t\t}
            \t\treturn bits;
            \t}

            \t/** kmap: what BitWriter.sputn writes for a value: nb bits, and nb more for every
            \t * extended-range flag put before a value that does not fit. */
            \tprivate static int kmapSignedBits(int v, int nb) {
            \t\tint mask = (1 << (nb - 1)) - 1;
            \t\tint val = Math.abs(v);
            \t\treturn val > mask ? nb * (1 + (val - 1) / mask) : nb;
            \t}

            \t/** kmap: mkgmap's own search, which writes every trial stream out; unused. */
            \tprivate BitWriter kmapWritingEachTrial(int minPointsRequired) {
            \t\tBitWriter bsSimple = makeBitStream(minPointsRequired, xBase, yBase);
            """
        )
    ]
}
