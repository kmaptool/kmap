enum CLISettings {
    /// Before a command that reads the settings. Reports a damaged file.
    /// - Returns: the reason why the command cannot run.
    static func check() -> String? {
        let found = SettingsFile.opened()
        if found.isDamaged {
            let line =
                "the settings file \(PathText.display(Paths.settingsFile)) is damaged:"
                + " settings that could not be read have default values;"
                + " a copy of the file is kept when the settings are next saved"
            CLILog.error(line)
            CLIOutput.log(LogEvent(text: line, severity: .warn))
        }
        return found.refusal.map(SettingsFile.notOpened)
    }
}
