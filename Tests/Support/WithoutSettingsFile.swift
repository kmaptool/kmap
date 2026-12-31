import XCTest

@testable import kmap

extension XCTestCase {
    /// With a folder in place of the settings file, so that no change is saved.
    func withoutSettingsFile(_ body: () throws -> Void) throws {
        let file = Paths.settingsFile, aside = file.appendingPathExtension("aside")
        try FileTools.move(file, to: aside)
        Folders.ensure(file)
        defer {
            FileTools.removeIfPresent(file)
            try? FileTools.move(aside, to: file)
        }
        try body()
    }
}
