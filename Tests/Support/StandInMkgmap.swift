#if !os(Windows)
import Foundation
import XCTest

@testable import kmap

/// A script in place of Java: it has the output of mkgmap and makes whole files of the right names.
final class StandInMkgmap {
    let folder: URL
    let settings = SettingsStore()
    let toolchain: Toolchain
    let launcher: MkgmapLauncher

    /// - Parameter java: from 25 a warm start is recorded.
    /// - Parameter patched: skips the test where there is no zip.
    init(in folder: URL, java: Int = 21, patched: Bool = false) throws {
        self.folder = folder
        let script = folder.appendingPathComponent("java"), jar = folder.appendingPathComponent("mkgmap.jar")
        try patched ? Self.patch(jar) : FileTools.write(Data("not a jar".utf8), to: jar)
        try FileTools.write(Data(Self.script(folder.path, java: java).utf8), to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let header = Array("xxGARMIN TRE".utf8) + [UInt8](repeating: 0, count: 600)
        _ = try ImgFixture.container([("63000001", "TRE", header)], into: folder)
        settings.overrideForRun {
            $0.javaBinary = script.path
            $0.mkgmapJar = jar.path
        }
        toolchain = Toolchain(settings: settings)
        launcher = try MkgmapLauncher(toolchain)
    }

    /// Shell lines for a phase, run before its files are written. `$OUT` is their folder; `once` is
    /// true the first time.
    func on(_ phase: StandInPhase, _ lines: String) throws {
        try FileTools.write(Data((lines + "\n").utf8), to: folder.appendingPathComponent("on-\(phase.rawValue)"))
    }

    func runs(_ phase: StandInPhase) -> [String] {
        let text = (try? String(contentsOf: folder.appendingPathComponent("runs"), encoding: .utf8)) ?? ""
        return text.split(separator: "\n").filter { $0.hasPrefix(phase.rawValue + " ") }.map(String.init)
    }

    /// A jar counts as patched by the marker alone.
    private static func patch(_ jar: URL) throws {
        guard Archive.isAvailable, let zip = ProgramSearch.which("zip") else { throw XCTSkip("no zip on this machine") }
        let folder = jar.deletingLastPathComponent()
        let marker = folder.appendingPathComponent(PatchMarker.name)
        try FileTools.write("patch-version: \(MkgmapPatch.version)\n", to: marker)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: zip)
        process.arguments = ["-q", jar.path, PatchMarker.name]
        process.currentDirectoryURL = folder
        try process.run()
        process.waitUntilExit()
    }

    private static func script(_ folder: String, java: Int) -> String {
        """
        #!/bin/sh
        D='\(folder)'
        once() { [ ! -e "$D/once" ] && touch "$D/once"; }
        LAST=''; AT=''
        for a in "$@"; do
            case "$a" in
                --output-dir=*) OUT="${a#--output-dir=}" ;;
                -XX:AOTConfiguration=*) RECORD="${a#-XX:AOTConfiguration=}" ;;
                -XX:AOTCache=*) CACHE="${a#-XX:AOTCache=}" ;;
            esac
            [ "$LAST" = -c ] && AT="$a"
            LAST="$a"
        done
        case "$*" in
            *--version) PHASE=probe ;;
            *-version) echo 'openjdk version "\(java).0.1"' >&2; exit 0 ;;
            *AOTMode=create*) PHASE=assemble ;;
            *--gmapsupp*) PHASE=card ;;
            *--gmapi*) PHASE=gmap ;;
            *) PHASE=compile ;;
        esac
        echo "$PHASE $*" >> "$D/runs"
        [ -f "$D/on-$PHASE" ] && . "$D/on-$PHASE"
        case $PHASE in
            probe) echo 'Mkgmap version 4924'; [ -n "$RECORD" ] && echo trial > "$RECORD" ;;
            assemble) echo cache > "$CACHE" ;;
            compile)
                while read -r key value; do
                    [ "$key" = mapname: ] && cp "$D/map.img" "$OUT/$value.img"
                done < "$AT"
                echo 'Number of ExitExceptions: 0'
                case "$*" in *AOTMode=record*) echo record > "$RECORD" ;; esac ;;
            card) cp "$D/map.img" "$OUT/gmapsupp.img" ;;
            gmap) mkdir -p "$OUT/map.gmap"; echo info > "$OUT/map.gmap/Info.xml" ;;
        esac
        exit 0

        """
    }
}
#endif
