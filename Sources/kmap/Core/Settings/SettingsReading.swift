import Foundation

/// What is at the place of the settings file.
enum SettingsReading {
    case absent
    case whole(Settings)
    /// Something of it does not read: the settings that do, nil where none does, and the content.
    case damaged(Settings?, Data)
    /// It may be whole, or behind a link to a disk that is not there now.
    case unopened(Error)

    var settings: Settings? {
        switch self {
        case .whole(let settings): return settings
        case .damaged(let settings, _): return settings
        case .absent, .unopened: return nil
        }
    }

    /// Why the file cannot be opened.
    var refusal: Error? {
        guard case .unopened(let error) = self else { return nil }
        return error
    }

    var isDamaged: Bool {
        guard case .damaged = self else { return false }
        return true
    }
}
