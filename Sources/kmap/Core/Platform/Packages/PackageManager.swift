/// The package manager of the system, for Java and unzip.
enum PackageManager: String, CaseIterable, Equatable {
    case homebrew
    case apt
    case dnf
    case yum
    case pacman
    case zypper
    case apk
    case xbps
    /// Of Windows.
    case winget

    var binary: String {
        switch self {
        case .homebrew: return "brew"
        case .apt: return "apt-get"
        case .dnf: return "dnf"
        case .yum: return "yum"
        case .pacman: return "pacman"
        case .zypper: return "zypper"
        case .apk: return "apk"
        case .xbps: return "xbps-install"
        case .winget: return "winget"
        }
    }

    /// For messages, as `apt-get` is for scripts.
    var spokenName: String { self == .apt ? "apt" : binary }

    /// False for Homebrew, which refuses root, and for winget, which installs for the user.
    var needsRoot: Bool { self != .homebrew && self != .winget }

    /// The first in the order of the platform, nil where there is none. Homebrew on macOS needs no
    /// root.
    static func detect(
        on platform: Platform = Platform.current,
        which: (String) -> String? = { ProgramSearch.which($0) }
    ) -> PackageManager? {
        let order: [PackageManager]
        switch platform {
        case .macOS: order = [.homebrew, .apt, .dnf, .pacman, .zypper, .apk, .xbps, .yum]
        case .windows: order = [.winget]
        case .linux, .wsl: order = [.apt, .dnf, .pacman, .zypper, .apk, .xbps, .yum, .homebrew]
        }
        return order.first { which($0.binary) != nil }
    }

    /// With the options against questions, as there is no terminal to reply on.
    func installArguments(_ packages: [String]) -> [String] {
        switch self {
        case .homebrew: return ["install"] + packages
        case .apt: return ["install", "-y", "--no-install-recommends"] + packages
        case .dnf, .yum: return ["install", "-y"] + packages
        case .pacman: return ["-S", "--needed", "--noconfirm"] + packages
        case .zypper: return ["--non-interactive", "install"] + packages
        case .apk: return ["add", "--no-cache"] + packages
        case .xbps: return ["-Sy"] + packages
        case .winget:
            return [
                "install", "--silent", "--disable-interactivity",
                "--accept-package-agreements", "--accept-source-agreements", "--id"
            ] + packages
        }
    }

    /// Nil where the manager has none.
    func packages(for need: PackageNeed) -> [String]? {
        switch (self, need) {
        case (.homebrew, .java): return ["openjdk"]
        case (.apt, .java): return ["default-jdk"]
        case (.dnf, .java), (.yum, .java): return ["java-latest-openjdk-devel"]
        case (.pacman, .java): return ["jdk-openjdk"]
        case (.zypper, .java): return ["java-openjdk-devel"]
        case (.apk, .java): return ["openjdk21"]
        case (.xbps, .java): return ["openjdk"]
        case (.winget, .java): return ["Microsoft.OpenJDK.21"]
        // Not in winget and not needed: Windows has `tar`.
        case (.winget, .unzip): return nil
        case (_, .unzip): return ["unzip"]
        }
    }
}
