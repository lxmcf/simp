package simp

import "core:fmt"
import "core:terminal/ansi"

Log_Proc :: #type proc(level: Log_Level, message: string, line: int = -1)

Log_Level :: distinct enum u8 {
    None,
    Info,
    Warning,
    Error,
    Fatal,
}

@(private = "package")
default_log_proc :: proc(level: Log_Level, message: string, line: int = -1) {
    level_prefix := ""
    #partial switch level {
    case .Info:
        level_prefix = ansi.CSI + ansi.BOLD + ansi.SGR + "[INFO]  " + ansi.CSI + ansi.RESET + ansi.SGR

    case .Warning:
        level_prefix = ansi.CSI + ansi.FG_YELLOW + ";" + ansi.BOLD + ansi.SGR + "[WARN]  " + ansi.CSI + ansi.RESET + ansi.SGR

    case .Error:
        level_prefix = ansi.CSI + ansi.FG_RED + ";" + ansi.BOLD + ansi.SGR + "[ERROR] " + ansi.CSI + ansi.RESET + ansi.SGR

    case .Fatal:
        level_prefix = ansi.CSI + ansi.FG_BRIGHT_RED + ";" + ansi.BOLD + ansi.SGR + "[FATAL] " + ansi.CSI + ansi.RESET + ansi.SGR
    }

    if level == .None {
        fmt.println(message)
        return
    }

    if line >= 0 {
        fmt.printfln("%s -> (Line %d): %s", level_prefix, line, message)
    } else {
        fmt.printfln("%s -> %s", level_prefix, message)
    }
}
