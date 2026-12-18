/// What becomes of the patched jar in the choice of a mkgmap.
enum PatchUse {
    case absent
    case inUse
    /// A jar in the settings goes before it.
    case overridden
    /// It does not run: it is damaged, or compiled for a newer Java.
    case passedOver
}
