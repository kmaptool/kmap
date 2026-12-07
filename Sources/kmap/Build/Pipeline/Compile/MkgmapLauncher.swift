import Foundation

struct MkgmapLauncher: Sendable {
    let java: JavaRuntime
    let jar: URL

    init(java: JavaRuntime, jar: URL) {
        self.java = java
        self.jar = jar
    }

    init(_ toolchain: Toolchain) throws {
        guard let java = toolchain.findJava() else { throw BuildError.noJava }
        guard let jar = toolchain.findMkgmap()?.url else { throw BuildError.noMkgmap }
        self.init(java: java, jar: jar)
    }
}
