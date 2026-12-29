/// The advice for a program that kmap cannot install.
enum InstallHint {
    /// The command of the package manager, or the page to download from.
    static func text(
        for need: PackageNeed,
        manager: PackageManager? = PackageManager.detect(),
        privilege: Privilege? = nil
    ) -> String {
        if let manager,
            let command = PackageCommand.spoken(
                need,
                with: manager,
                privilege: privilege ?? Privilege.forInstalling(with: manager)
            )
        {
            return command
        }
        if let site = need.homepage { return t("download %@ from %@", need.spokenName, site) }
        return t("install %@ with this machine's package manager", need.spokenName)
    }
}
