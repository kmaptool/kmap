import Foundation
import XCTest

@testable import kmap

/// Made by this code in the test root: the style of a past build can be months old.
enum RealBaseStyle {
    static func directory() async throws -> URL {
        try RealMkgmap.install()
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        let plain = try XCTUnwrap(StyleCatalog().style(id: "plain"))
        try await StyleMaker(toolchain: toolchain).prepare(plain, log: Log(), runner: ProcessRunner())
        return StyleFolders.base
    }

    static func preparedDirectory() throws -> URL {
        try blocking { try await directory() }
    }
}
