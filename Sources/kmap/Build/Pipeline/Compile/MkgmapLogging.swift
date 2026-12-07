import Foundation

/// Sends mkgmap's log of the files it packs to `MkgmapFiles.name`.
enum MkgmapLogging {
    static let properties = """
        handlers=java.util.logging.ConsoleHandler
        .level=SEVERE
        java.util.logging.ConsoleHandler.level=WARNING
        java.util.logging.ConsoleHandler.formatter=uk.me.parabola.log.UsefulFormatter
        uk.me.parabola.mkgmap.main.Main.level=INFO
        uk.me.parabola.mkgmap.main.Main.handlers=java.util.logging.FileHandler
        java.util.logging.FileHandler.pattern=\(MkgmapFiles.name)
        java.util.logging.FileHandler.formatter=java.util.logging.SimpleFormatter
        java.util.logging.SimpleFormatter.format=%5$s%n

        """

    /// - Returns: the JVM option, or none if the file could not be written.
    static func install(in workDirectory: URL) -> [String] {
        let url = file(in: workDirectory)
        try? FileTools.write(properties, to: url)
        return FileTools.exists(url) ? ["-Dlog.config=\(url.path)"] : []
    }

    private static func file(in workDirectory: URL) -> URL {
        workDirectory.appendingPathComponent("mkgmap-logging.properties")
    }
}
