import Foundation

struct PatchBuild: InstallStep {
    let context: InstallContext
    /// By revision.
    var sources = MkgmapRelease.sources
    var edits = PatchEdits.all

    var replaces: URL? { MkgmapPatch.jar }

    func run() async throws {
        guard let java = toolchain.findJavaKit() else {
            throw InstallError(
                toolchain.findJava() == nil
                    ? t("Java is needed to build the patch")
                    : t("this Java is a runtime — install a full JDK, or build without the patch")
            )
        }
        let stock = try await stockJar()
        progress?.step(t("building the patched mkgmap"))
        // Or the classes would not fit the jar.
        guard let revision = MkgmapJar.revision(of: stock) else {
            throw InstallError("could not read the mkgmap revision from \(stock.lastPathComponent)")
        }
        log.step("patching mkgmap r\(revision)")

        let staging = Paths.tools.appendingPathComponent("\(StagingSweep.patch)\(UUID().uuidString.prefix(8))")
        Paths.ensure(staging)
        defer { FileTools.removeIfPresent(staging) }

        let src = try await PatchSource(
            context: context,
            releases: sources,
            revision: revision,
            staging: staging
        )
        .prepare(edits)
        let target = PatchTarget(kit: java.major, runtime: toolchain.findJava()?.major)
        let classes = staging.appendingPathComponent("classes")
        try await compile(src, into: classes, against: stock, with: java, for: target)
        try FileTools.write(
            PatchMarker.text(revision: revision, release: target.release),
            to: classes.appendingPathComponent(PatchMarker.name)
        )
        let built = try await pack(classes, over: stock, in: staging, with: java)
        // Before the old patch is replaced, and with the Java in use, not only the compiler.
        guard MkgmapSearch.version(of: built, with: toolchain.findJava() ?? java) != nil else {
            throw InstallError(t("the patched mkgmap does not run"))
        }
        try install(built, with: libraries(of: stock, in: staging))
        log.ok("patched mkgmap at \(Paths.display(MkgmapPatch.jar))")
    }

    private func stockJar() async throws -> URL {
        if let stock = toolchain.mkgmapSearch.stock(of: Set(sources.keys)) { return stock }
        log.step("fetching a stock mkgmap to patch")
        try await MkgmapInstall(context: context).run()
        toolchain.invalidate()
        guard let stock = toolchain.mkgmapSearch.stock(of: Set(sources.keys)) else {
            throw InstallError("no unpatched mkgmap.jar to build from")
        }
        return stock
    }

    private func compile(
        _ src: URL,
        into classes: URL,
        against stock: URL,
        with java: JavaRuntime,
        for target: PatchTarget
    ) async throws {
        Paths.ensure(classes)
        let libraries = FileTools.contents(of: MkgmapJar.libraries(beside: stock), extension: "jar")
        let classpath = ([stock] + libraries).map(\.nativePath).joined(separator: Platform.current.listSeparator)
        let files = Set(edits.map(\.file)).sorted().map { src.appendingPathComponent($0).nativePath }
        log.step("compiling")
        try await runner.run(
            java.kit.javac,
            java.toolOptions + target.options
                + ["-nowarn", "-classpath", classpath, "-d", classes.nativePath] + files
        ) { log.output($0) }
    }

    private func pack(
        _ classes: URL,
        over stock: URL,
        in staging: URL,
        with java: JavaRuntime
    ) async throws -> URL {
        let built = staging.appendingPathComponent(MkgmapPatch.jarName)
        try FileTools.copy(stock, to: built)
        try await runner.run(
            java.kit.jar,
            java.toolOptions
                + ["uf", built.nativePath, "-C", classes.nativePath, "uk", "-C", classes.nativePath, PatchMarker.name]
        ) { log.output($0) }
        guard PatchedJar.state(of: built).isCurrent else {
            throw InstallError("the patched jar came out without its marker")
        }
        return built
    }

    /// Nil where both jars are in 1 folder.
    private func libraries(of stock: URL, in staging: URL) throws -> URL? {
        let theirs = MkgmapJar.libraries(beside: stock)
        let ours = MkgmapJar.libraries(beside: MkgmapPatch.jar)
        guard FileTools.exists(theirs), theirs.path != ours.path else { return nil }
        let fresh = staging.appendingPathComponent("lib", isDirectory: true)
        FileTools.removeIfPresent(fresh)
        try FileTools.copy(theirs, to: fresh)
        return fresh
    }

    /// Both or none.
    private func install(_ built: URL, with libraries: URL?) throws {
        Paths.ensure(MkgmapRelease.folder)
        var pairs = [(destination: MkgmapPatch.jar, fresh: built)]
        if let libraries { pairs.insert((MkgmapJar.libraries(beside: MkgmapPatch.jar), libraries), at: 0) }
        try place(pairs)
        if libraries != nil { log.append("copied lib/ beside the patched jar") }
        WarmStartFiles.forgetAll(for: MkgmapPatch.jar)
    }
}
