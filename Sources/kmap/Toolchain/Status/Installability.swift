/// What kmap can install without a question.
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

    func canInstall(_ package: PackageManager.Need) -> Bool {
        unattended && manager?.packages(for: package) != nil
    }

    /// Java can also be downloaded.
    func canProvide(_ package: PackageManager.Need) -> Bool {
        canInstall(package) || (package == .java && AdoptiumCatalog.isAvailable())
    }

    func note(_ package: PackageManager.Need) -> String {
        guard !canProvide(package) else { return t("kmap can install this") }
        return t("install with: %@", Platform.installHint(package))
    }
}
