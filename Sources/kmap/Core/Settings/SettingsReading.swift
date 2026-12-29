import Foundation

/// The result of reading the settings file.
enum SettingsReading {
    case absent
    /// With the content, which may have fields of a newer version.
    case whole(Settings, Data)
    /// Some of it does not read: the readable settings with their content, nil where there are none,
    /// and the whole content.
    case damaged((settings: Settings, content: Data)?, Data)
    /// It may be whole, or behind a link to a disk that is absent.
    case unopened(Error)

    var settings: Settings? {
        switch self {
        case .whole(let settings, _): return settings
        case .damaged(let readable, _): return readable?.settings
        case .absent, .unopened: return nil
        }
    }

    /// Without what does not read.
    var content: Data? {
        switch self {
        case .whole(_, let content): return content
        case .damaged(let readable, _): return readable?.content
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
