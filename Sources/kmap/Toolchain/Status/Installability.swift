/// The tools that kmap can install.
struct Installability {
    let manager: PackageManager?
    /// Without a password.
    let unattended: Bool

    static func detect() -> Installability {
        guard let manager = PackageManager.detect() else { return Installability(manager: nil, unattended: false) }
        return Installability(
            manager: manager,
            unattended: Privilege.forInstalling(with: manager).canRunUnattended
        )
    }

    func canInstall(_ package: PackageNeed) -> Bool {
        unattended && manager?.packages(for: package) != nil
    }

    /// Java can also be downloaded.
    func canProvide(_ package: PackageNeed) -> Bool {
        canInstall(package) || (package == .java && AdoptiumCatalog.isAvailable())
    }

    func note(_ package: PackageNeed) -> String {
        guard !canProvide(package) else { return t("kmap can install this") }
        return t("install with: %@", InstallHint.text(for: package))
    }
}
