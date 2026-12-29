/// A command of a package manager, with `sudo` where it is needed.
struct PackageCommand: Equatable {
    let executable: String
    let arguments: [String]
    /// False where sudo would ask for a password.
    let runnable: Bool

    private init(_ manager: PackageManager, _ arguments: [String], _ privilege: Privilege) {
        switch privilege {
        case .direct:
            executable = manager.binary
            self.arguments = arguments
        case .passwordlessSudo:
            // sudo drops the environment, and apt then asks for input that cannot be given.
            let quiet = manager == .apt ? ["env", "DEBIAN_FRONTEND=noninteractive"] : []
            executable = "sudo"
            self.arguments = quiet + [manager.binary] + arguments
        case .wouldAsk:
            executable = "sudo"
            self.arguments = [manager.binary] + arguments
        }
        runnable = privilege.canRunUnattended
    }

    /// Nil where `manager` has no package for `need`.
    static func install(
        _ need: PackageNeed,
        with manager: PackageManager,
        privilege: Privilege
    ) -> PackageCommand? {
        manager.packages(for: need).map { PackageCommand(manager, manager.installArguments($0), privilege) }
    }

    /// Updates the package lists, which a new Debian or Ubuntu lacks. Nil where the manager does it
    /// itself.
    static func refresh(_ manager: PackageManager, privilege: Privilege) -> PackageCommand? {
        manager == .apt ? PackageCommand(manager, ["update"], privilege) : nil
    }

    /// The install command as typed by hand.
    static func spoken(_ need: PackageNeed, with manager: PackageManager, privilege: Privilege) -> String? {
        guard let packages = manager.packages(for: need) else { return nil }
        let root = manager.needsRoot && privilege != .direct ? ["sudo"] : []
        return (root + [manager.spokenName] + manager.installArguments(packages)).joined(separator: " ")
    }
}
