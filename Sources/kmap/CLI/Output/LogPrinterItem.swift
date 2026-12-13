enum LogPrinterItem {
    case heading(String)
    case stage(StageID, StageStatus, detail: String)
    case line(LogEvent)
}
