import Foundation
import XCTest

@testable import kmap

/// Every state of the settings file, read and then written.
final class SettingsFileTests: XCTestCase {
    private enum Reads { case absent, whole, damaged, unopened }

    private struct Case {
        let name: String
        let reads: Reads
        /// Whether a change is saved.
        var saves = true
        /// What a copy must hold after that.
        var copied: String?
        let make: (_ file: URL, _ elsewhere: URL) throws -> Void
    }

    private static let partly = #"{"javaHeapGB": "x", "familyIDs": {"a": 6300}}"#

    private var kept: [String: Data] = [:]

    private static var everywhere: [Case] {
        [
            Case(name: "none", reads: .absent) { _, _ in },
            Case(name: "whole", reads: .whole) { file, _ in
                try FileTools.write(#"{"familyIDs": {"a": 6300}}"#, to: file)
            },
            Case(name: "partly damaged", reads: .damaged, copied: partly) { file, _ in
                try FileTools.write(partly, to: file)
            },
            Case(name: "damaged", reads: .damaged, copied: "not json") { file, _ in
                try FileTools.write("not json", to: file)
            },
            Case(name: "empty", reads: .damaged, copied: "") { file, _ in try FileTools.write("", to: file) },
            Case(name: "a 2nd damaged one", reads: .damaged, copied: "not json") { file, _ in
                try FileTools.write("not json", to: file)
                try FileTools.write("an earlier one", to: Paths.root.appendingPathComponent("settings.unreadable.json"))
            },
            Case(name: "a folder", reads: .unopened, saves: false) { file, _ in
                try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            }
        ]
    }

    #if !os(Windows)
    private static var links: [Case] {
        func link(_ file: URL, _ target: URL) throws {
            try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        }
        return [
            Case(name: "link", reads: .whole) { file, elsewhere in
                try FileTools.write("{}", to: elsewhere)
                try link(file, elsewhere)
            },
            Case(name: "link to a damaged file", reads: .damaged, copied: partly) { file, elsewhere in
                try FileTools.write(partly, to: elsewhere)
                try link(file, elsewhere)
            },
            Case(name: "link to nothing", reads: .unopened, saves: false) { try link($0, $1) },
            Case(name: "link into a missing folder", reads: .unopened, saves: false) {
                try link($0, $1.appendingPathComponent("gone/settings.json"))
            },
            Case(name: "link in a loop", reads: .unopened, saves: false) { file, elsewhere in
                try link(file, elsewhere)
                try link(elsewhere, file)
            },
            Case(name: "the name of the copy is a link to nothing", reads: .damaged, copied: partly) {
                file,
                elsewhere in
                try FileTools.write(partly, to: file)
                try link(Paths.root.appendingPathComponent("settings.unreadable.json"), elsewhere)
            }
        ]
    }

    private static var closed: [Case] {
        func close(_ url: URL, _ rights: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: rights], ofItemAtPath: url.path)
        }
        return [
            Case(name: "no right to read", reads: .unopened, saves: false) { file, _ in
                try FileTools.write("{}", to: file)
                try close(file, 0)
            },
            Case(name: "no room for the copy", reads: .damaged, saves: false) { file, _ in
                try FileTools.write(partly, to: file)
                try close(Paths.root, 0o555)
            },
            Case(name: "no room for the copy, a link", reads: .damaged, saves: false) { file, elsewhere in
                try FileTools.write(partly, to: elsewhere)
                try FileManager.default.createSymbolicLink(at: file, withDestinationURL: elsewhere)
                try close(Paths.root, 0o555)
            }
        ]
    }
    #endif

    override func setUpWithError() throws {
        Paths.bootstrap()
        for file in own() { kept[file.lastPathComponent] = try? Data(contentsOf: file) }
        try clear()
    }

    override func tearDownWithError() throws {
        try clear()
        for (name, data) in kept { try FileTools.write(data, to: Paths.root.appendingPathComponent(name)) }
    }

    func testEveryStateIsReadAsItIsAndNeverWrittenOverWithoutACopy() throws {
        try Self.everywhere.forEach(check)
    }

    #if !os(Windows)
    func testLinksStayLinks() throws { try Self.links.forEach(check) }

    func testARefusalNamesWhereALinkLeads() throws {
        let gone = try scratchFolder().appendingPathComponent("gone.json")
        try FileManager.default.createSymbolicLink(at: Paths.settingsFile, withDestinationURL: gone)
        let why = try XCTUnwrap(SettingsStore().unopened.map(SettingsFile.notOpened))
        XCTAssertTrue(why.contains(gone.path), why)
    }

    func testWhatCannotBeKeptIsNotReplaced() throws {
        try XCTSkipIf(getuid() == 0, "root reads and writes anything")
        try Self.closed.forEach(check)
    }
    #endif

    func testACopyOfTheSameContentIsMadeOnce() throws {
        for _ in 0..<2 {
            try FileTools.write("not json", to: Paths.settingsFile)
            SettingsStore().update { $0.javaHeapGB = 7 }
        }
        XCTAssertEqual(copies().count, 1)
    }

    private func check(_ one: Case) throws {
        try clear()
        let elsewhere = try scratchFolder().appendingPathComponent("real.json"), file = Paths.settingsFile
        try one.make(file, elsewhere)
        let before = try state(elsewhere), link = target(of: file)

        let store = SettingsStore()
        XCTAssertEqual(reads(SettingsFile.opened()), one.reads, one.name)
        XCTAssertEqual(store.unopened != nil, one.reads == .unopened, one.name)
        XCTAssertEqual(store.damaged, one.reads == .damaged ? file : nil, one.name)
        XCTAssertEqual(store.profiles.count, 1, one.name)
        XCTAssertEqual(try state(elsewhere), before, "\(one.name): reading changes nothing")

        let isSaved = (try? store.update { $0.maxNodesPerTile = 1_234_567 }.get()) != nil
        XCTAssertEqual(isSaved, one.saves, one.name)
        XCTAssertEqual(store.saveFailure == nil, one.saves, one.name)
        XCTAssertEqual(target(of: file), link, "\(one.name): a link stays")
        guard one.saves else { return XCTAssertEqual(try state(elsewhere), before, "\(one.name): left as it is") }

        guard case .whole(let saved) = SettingsFile.opened() else { return XCTFail("\(one.name): not whole") }
        XCTAssertEqual(saved.maxNodesPerTile, 1_234_567, one.name)
        if one.copied == Self.partly { XCTAssertEqual(saved.familyIDs["a"], 6300, one.name) }
        XCTAssertEqual(store.damaged.flatMap { try? String(contentsOf: $0, encoding: .utf8) }, one.copied, one.name)
        XCTAssertNotEqual(store.damaged, file, one.name)
    }

    private func reads(_ found: SettingsReading) -> Reads {
        switch found {
        case .absent: return .absent
        case .whole: return .whole
        case .damaged: return .damaged
        case .unopened: return .unopened
        }
    }

    /// The settings file and its copies, the locks aside.
    private func own() -> [URL] {
        FileTools.contents(of: Paths.root).filter {
            $0.lastPathComponent.hasPrefix("settings.") && $0.pathExtension == "json"
        }
    }

    private func copies() -> [URL] { own().filter { $0.lastPathComponent != Paths.settingsFile.lastPathComponent } }

    private func state(_ elsewhere: URL) throws -> [String: String] {
        var state: [String: String] = [:]
        for file in own() + [elsewhere] {
            let content = (try? Data(contentsOf: file)).map { String(decoding: $0, as: UTF8.self) } ?? "closed"
            state[file.path] = (target(of: file) ?? "") + ":" + content
        }
        return state
    }

    private func target(of file: URL) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: file.path)
    }

    private func clear() throws {
        #if !os(Windows)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Paths.root.path)
        #endif
        for file in own() + [Paths.settingsFile] where FileTools.isTaken(file) { try FileTools.remove(file) }
    }
}
