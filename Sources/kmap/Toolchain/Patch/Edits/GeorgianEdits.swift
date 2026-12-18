/// Java capitalises Georgian into Mtavruli, which has no table: read as the small letters.
/// GPL as mkgmap, see NOTICE.md.
enum GeorgianEdits {
    private static let transliterator = "uk/me/parabola/imgfmt/app/labelenc/TableTransliterator.java"

    static let all: [PatchEdit] = [
        PatchEdit(
            transliterator,
            "\t\tfor (char c : s.toCharArray()) {\n\t\t\tif (c <= (useLatin? 0xff: 0x7f)) {",
            """
            \t\tfinal char mtavruli = 0x1c90, mtavruliLast = 0x1cbf, mkhedruli = 0x10d0;
            \t\tfor (char c0 : s.toCharArray()) {
            \t\t\tchar c = c0 >= mtavruli && c0 <= mtavruliLast ? (char) (c0 - mtavruli + mkhedruli) : c0;
            \t\t\tif (c <= (useLatin? 0xff: 0x7f)) {
            """
        )
    ]
}
