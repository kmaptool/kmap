import Foundation

enum JavaProbe {
    /// Tried in order. WSL1 cannot reserve the space for compressed class pointers.
    static let rescueOptions: [[String]] = [[], ["-XX:-UseCompressedClassPointers"]]

    static func runtime(at java: String, compilerNeeded: Bool = false) -> JavaRuntime? {
        guard FileTools.isExecutable(java), !compilerNeeded || JavaKit(java: java).isWhole else { return nil }
        for options in rescueOptions {
            guard let output = ProcessProbe.capture(java, options + ["-version"]),
                let version = versionLine(of: output)
            else { continue }
            return JavaRuntime(
                path: java,
                version: version,
                options: options,
                isOpenJ9: output.contains("OpenJ9")
            )
        }
        return nil
    }

    /// Not always the first line: a JVM prints `_JAVA_OPTIONS` before it. Nil for a launcher
    /// without a JVM.
    static func versionLine(of output: String) -> String? {
        output.split(whereSeparator: \.isNewline)
            .first { $0.lowercased().contains("version \"") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
