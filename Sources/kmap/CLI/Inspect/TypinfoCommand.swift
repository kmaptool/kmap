import Foundation

struct TypinfoCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments)
        if let refused = flags.refusal("typinfo") { return refused }
        guard !flags.positionals.isEmpty else {
            return CLIOutput.refuse("usage: kmap typinfo <map.img>…")
        }
        var maps: [JSONValue] = []
        var unreadable = false
        for url in flags.positionals.map(PathText.expand) {
            CLILog.line(url.lastPathComponent)
            if !FileTools.exists(url) {
                CLILog.line("  not found")
                maps.append(["file": .string(url.lastPathComponent), "found": false])
                unreadable = true
            } else if !ImgContainer.isImg(url) {
                CLILog.line("  not a Garmin IMG")
                maps.append(["file": .string(url.lastPathComponent), "found": true, "isIMG": false])
                unreadable = true
            } else {
                maps.append(TypinfoListing(url: url).give())
            }
        }
        CLIOutput.result(["maps": .array(maps)])
        return unreadable ? CLIExit.failed : 0
    }
}
