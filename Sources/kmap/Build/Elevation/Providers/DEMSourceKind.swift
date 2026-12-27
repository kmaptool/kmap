/// How a source is published.
enum DEMSourceKind {
    /// A file per cell.
    case tiled(any DEMTileSource)
    /// 1 file for the globe.
    case gedtm(GEDTM30)
    /// Archives of a zone each.
    case viewfinder(ViewfinderDEM)
}
