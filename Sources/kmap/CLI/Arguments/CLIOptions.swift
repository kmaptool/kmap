struct CLIOptions {
    var json = false
    /// The detail otherwise only in the log file.
    var verbose = false

    var showing: LogSeverity { verbose ? .debug : .info }

    static func take(from arguments: [String]) -> (rest: [String], options: CLIOptions) {
        var options = CLIOptions()
        var rest: [String] = []
        for argument in arguments {
            switch argument {
            case "--json": options.json = true
            case "--verbose": options.verbose = true
            default: rest.append(argument)
            }
        }
        return (rest, options)
    }
}
