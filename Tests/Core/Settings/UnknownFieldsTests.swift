import XCTest

@testable import kmap

final class UnknownFieldsTests: XCTestCase {
    private func carried(_ file: String, read: String, new: String) -> NSDictionary? {
        let (file, read, new) = (Data(file.utf8), Data(read.utf8), Data(new.utf8))
        return UnknownFields.carried(from: file, read: read, into: new).flatMap {
            (try? JSONSerialization.jsonObject(with: $0)) as? NSDictionary
        }
    }

    func testFieldsAreKeptAtEveryDepth() {
        let found = carried(
            #"{"a":1,"x":[1],"in":{"b":2,"y":true},"list":[{"id":"1","z":"q"},{"id":"2","z":"r"}]}"#,
            read: #"{"a":1,"in":{"b":2},"list":[{"id":"1"},{"id":"2"}]}"#,
            new: #"{"a":5,"in":{"b":3},"list":[{"id":"3"},{"id":"2"}]}"#
        )
        XCTAssertEqual(
            found,
            ["a": 5, "x": [1], "in": ["b": 3, "y": true], "list": [["id": "3"], ["id": "2", "z": "r"]]]
        )
    }

    func testAValueThatWasNotReadIsKeptUntilItIsChanged() {
        let file = #"{"step":"auto","list":[{"id":"1","m":{"a":3},"n":["x"]}],"c":1}"#
        let read = #"{"step":10,"list":[{"id":"1","m":5,"n":[]}],"c":1}"#
        let kept = carried(file, read: read, new: #"{"step":10,"list":[{"id":"1","m":5,"n":[]}],"c":2}"#)
        XCTAssertEqual(kept, ["step": "auto", "list": [["id": "1", "m": ["a": 3], "n": ["x"]]], "c": 2])
        let changed = carried(file, read: read, new: #"{"step":20,"list":[{"id":"1","m":6,"n":["y"]}],"c":1}"#)
        XCTAssertNil(changed)
    }

    func testWhatWasRemovedDoesNotComeBack() {
        XCTAssertNil(carried(#"{"ids":{"a":1,"b":2}}"#, read: #"{"ids":{"a":1,"b":2}}"#, new: #"{"ids":{"b":2}}"#))
    }

    /// An older kmap saves a change to the file of a newer one.
    func testASaveKeepsTheFieldsOfANewerVersion() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        FileTools.removeIfPresent(file)
        SettingsStore().update { $0.dataChecked = ["sea": Date(timeIntervalSinceReferenceDate: 801_234_567.123_456)] }
        let plain = try Data(contentsOf: file)
        SettingsStore().update { _ in }
        XCTAssertEqual(try Data(contentsOf: file), plain, "nothing to keep, nothing changed")

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: plain) as? [String: Any])
        var profiles = try XCTUnwrap(object["profiles"] as? [[String: Any]])
        var choices = try XCTUnwrap(profiles[0]["choices"] as? [String: Any])
        choices["later"] = "x"
        profiles[0]["choices"] = choices
        object["profiles"] = profiles
        object["future"] = ["n": 1]
        try FileTools.write(JSONSerialization.data(withJSONObject: object), to: file)

        let store = SettingsStore()
        store.update { $0.javaHeapGB = 7 }
        ProfileStore(store).add(named: "Two")
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertEqual(saved["future"] as? NSDictionary, ["n": 1])
        let first = try XCTUnwrap((saved["profiles"] as? [[String: Any]])?.first { $0["id"] as? String == "default" })
        XCTAssertEqual((first["choices"] as? [String: Any])?["later"] as? String, "x")
        XCTAssertEqual(SettingsStore().settings.javaHeapGB, 7)
        XCTAssertEqual(SettingsStore().settings.dataChecked, store.settings.dataChecked)
    }

    /// The file is whole after the save, with the value that did not read replaced.
    func testASaveOfADamagedFileKeepsTheFieldsOfANewerVersion() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        try FileTools.write(
            #"{"javaHeapGB": "x", "future": 1, "familyIDs": {"b": "x", "c": 6301}, "dataChecked": {"sea": "x"}}"#,
            to: file
        )
        SettingsStore().update { $0.familyIDs["a"] = 6300 }
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertEqual(saved["future"] as? Int, 1)
        XCTAssertNil(SettingsStore().damaged)
        XCTAssertEqual(SettingsStore().settings.familyIDs, ["a": 6300, "c": 6301])
    }
}
