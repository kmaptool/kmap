struct JavaRuntime: Equatable {
    let path: String
    /// The line of `java -version`.
    let version: String
    /// What it needs to start, see `JavaProbe`.
    let options: [String]
    /// It takes none of HotSpot's `-XX` options.
    var isOpenJ9 = false

    /// 21 of `"21.0.4"`, 8 of `"1.8.0_292"`.
    var major: Int? {
        guard let open = version.firstIndex(of: "\"") else { return nil }
        let quoted = version[version.index(after: open)...].prefix { $0 != "\"" }
        let parts = quoted.split { !$0.isNumber }.compactMap { Int($0) }
        guard let first = parts.first else { return nil }
        return first == 1 ? parts.dropFirst().first : first
    }

    var kit: JavaKit { JavaKit(java: path) }

    /// For javac and jar, which are JVMs too.
    var toolOptions: [String] { options.map { "-J" + $0 } }

    /// The JVM's options go before `-jar`.
    func command(_ arguments: [String]) -> [String] { options + arguments }
}
