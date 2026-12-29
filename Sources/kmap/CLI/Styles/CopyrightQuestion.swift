import Foundation

struct CopyrightQuestion {
    let paths: [String]

    func isConfirmed() -> Bool {
        CLILog.line("Important")
        CLILog.line("")
        for path in paths {
            CLILog.line("  file  \(PathText.expand(path).lastPathComponent)")
        }
        CLILog.line("")
        CLILog.line(
            "I confirm that the copyright in the files being imported is mine, or that"
                + " their author has given me permission, or that they are open source and"
                + " copying and editing them is allowed."
        )
        CLILog.line("")
        CLILog.line(
            "The copy stays on this machine. kmap does not publish it and does not send"
                + " it anywhere; responsibility for any further use of it rests with the user."
        )
        CLILog.line("")
        CLILog.write("Type y to confirm: ")
        return readLine()?.trimmingCharacters(in: .whitespaces).lowercased() == "y"
    }
}
