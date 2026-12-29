enum InstallHelp {
    static var text: String {
        """
        kmap install [tool]           install missing tools

          With no tool, everything a build needs that is missing and can be installed
          automatically. The large optional packs are left alone — one of them is a
          344 MB download and one is 2.5 GB — so they are only fetched by name.

        tools
        \(ToolID.allCases.map { "  " + $0.rawValue }.joined(separator: "\n"))

          java and unzip are packages of the system package manager. Where it requires
          a root password, the command is printed instead. Without a package manager a
          JDK is downloaded into \(PathText.display(Paths.tools)).

        options
          --download                  for java: fetch that JDK even where the package
                                      manager could install one, leaving the rest of
                                      the machine untouched
        """
    }
}
