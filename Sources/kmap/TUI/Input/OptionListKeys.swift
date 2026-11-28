import Foundation

/// The keys every drop-down list takes: it moves as any list does, Enter or space takes
/// the option, Esc, left or h closes it, ^C quits.
enum OptionListKeys {
    /// What `key` does to the list; nil for a key it leaves alone.
    static func take(_ key: KeyEvent, at: inout Int, count: Int) -> Action? {
        var list = ListState()
        list.selected = at
        if list.navigate(key, count: count) {
            at = list.selected
            return .moved
        }
        switch key.command {
        case .tab:
            list.move(1, count: count)
            at = list.selected
            return .moved
        case .enter, .char(" "): return .choose
        case .esc, .left, .char("h"): return .close
        case .ctrl("c"): return .quit
        default: return nil
        }
    }
}
