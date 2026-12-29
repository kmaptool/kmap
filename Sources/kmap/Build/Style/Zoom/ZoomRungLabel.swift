/// The text of a rung with its rough scale. A rung past an end of the ladder is that end.
struct ZoomRungLabel {
    let rungs: ZoomRungs

    func name(_ rung: Int) -> String {
        let at = clamp(rung)
        return t("level %d", at) + scale(at)
    }

    /// 1 string, since a language with cases cannot join parts.
    func startsAt(rung: Int) -> String {
        let at = clamp(rung)
        return t("from level %d", at) + scale(at)
    }

    func stopsAt(rung: Int) -> String {
        let at = clamp(rung)
        return t("and stops at level %d", at) + scale(at)
    }

    private func scale(_ rung: Int) -> String { ZoomRungs.scale(bits: rungs.bits[rung]).map { "  ·  " + $0 } ?? "" }

    private func clamp(_ rung: Int) -> Int { max(0, min(rungs.bits.count - 1, rung)) }
}
