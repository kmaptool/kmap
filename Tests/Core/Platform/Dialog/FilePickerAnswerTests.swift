import XCTest

@testable import kmap

final class FilePickerAnswerTests: XCTestCase {
    func testTheAnswerSurvivesEvenIfSomethingElseSerialisesItselfOntoTheEnd() {
        // PowerShell writes other text to the error stream in the same form.
        let noisy =
            "#< CLIXML\n" + #"E:\Garmin\style.typ"#
            + #"<Objs Version="1.1.0.1" xmlns="http://x"><Obj S="progress" /></Objs>"#
        XCTAssertEqual(
            FilePickerAnswer.path(from: noisy, by: .powershell)?.path,
            "/mnt/e/Garmin/style.typ"
        )
    }

    func testAPathComesBackAndAnythingElseDoesNot() {
        XCTAssertEqual(
            FilePickerAnswer.path(from: "/Volumes/Disk/style.typ\n", by: .osascript)?.path,
            "/Volumes/Disk/style.typ"
        )
        // A cancel has another answer in each program and is not an error.
        XCTAssertNil(FilePickerAnswer.path(from: "", by: .osascript))
        XCTAssertNil(FilePickerAnswer.path(from: "execution error: User canceled. (-128)\n", by: .osascript))
        XCTAssertNil(FilePickerAnswer.path(from: "kdialog: command not found\n", by: .osascript))
        XCTAssertNil(FilePickerAnswer.path(from: "   \n\n", by: .osascript))
    }

    func testAFolderComesBackWithoutItsTrailingSlash() {
        // osascript ends a folder with a slash.
        XCTAssertEqual(
            FilePickerAnswer.path(from: "/Users/someone/Maps/", by: .osascript)?.path,
            "/Users/someone/Maps"
        )
        XCTAssertEqual(FilePickerAnswer.path(from: "/", by: .osascript)?.path, "/")
    }

    func testAPathWithSpacesSurvivesWhole() {
        let path = "/Volumes/Disk/Garmin/Third Party/1540-Topo-10m/style.typ"
        XCTAssertEqual(FilePickerAnswer.path(from: path + "\n", by: .osascript)?.path, path)
    }

    func testAWindowsPathIsConvertedToOneThisProcessCanOpen() {
        // Windows writes CRLF. The drive letter becomes a mount point.
        let url = FilePickerAnswer.path(
            from: #"E:\Garmin\style.typ"# + "\r\n",
            by: .powershell
        )
        XCTAssertEqual(url?.path, "/mnt/e/Garmin/style.typ")
    }

    func testAWindowsPathWithSpacesAndCyrillicSurvives() {
        let url = FilePickerAnswer.path(
            from: #"E:\Garmin\Карты Региона\style.typ"#,
            by: .powershell
        )
        XCTAssertEqual(url?.path, "/mnt/e/Garmin/Карты Региона/style.typ")
    }

    func testACancelledWindowsDialogPrintsNothingAndMeansNothing() {
        XCTAssertNil(FilePickerAnswer.path(from: "", by: .powershell))
        XCTAssertNil(FilePickerAnswer.path(from: "\r\n", by: .powershell))
    }

    func testSomewhereWindowsCanReachAndLinuxCannotIsRefusedRatherThanGuessed() {
        // A network share has no path under /mnt.
        XCTAssertNil(
            FilePickerAnswer.path(
                from: #"\\server\share\map.typ"#,
                by: .powershell
            )
        )
        XCTAssertNil(FilePickerAnswer.path(from: "Documents", by: .powershell))
    }

    func testTheOtherDialectsAreStillReadAsPosixPaths() {
        XCTAssertNil(
            FilePickerAnswer.path(from: #"E:\Garmin\x.typ"#, by: .zenity),
            "a Windows path from zenity would be nonsense"
        )
        XCTAssertEqual(
            FilePickerAnswer.path(from: "/home/k/x.typ", by: .zenity)?.path,
            "/home/k/x.typ"
        )
    }
}
