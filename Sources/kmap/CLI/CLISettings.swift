enum CLISettings {
    static func store() -> SettingsStore {
        let store = SettingsStore()
        if let file = store.damaged {
            let line =
                "the settings file is damaged: settings that could not be read have default values;"
                + " the file is kept as \(Paths.display(file))"
            CLILog.error(line)
            CLIOutput.log(LogEvent(text: line, severity: .warn))
        }
        return store
    }
}
