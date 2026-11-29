const std = @import("std");
const Io = std.Io;

pub const Menu = enum {
    none,

    start,
    stop,
    total,
    query,
    reset,
};

const TKR_HELP =
    \\Usage: tkr COMMAND [OPTIONS]
    \\
    \\Commands:
    \\  start          Start a new session (stops any existing session)
    \\  stop           Stop the current session
    \\  total          Show the total time for all sessions
    \\  query          Query the current session or total time for a specific session
    \\  reset          Reset all session data (dangerous)
    \\
    \\Options:
    \\  --help, -h     Print this menu and exit
    \\  --version, -V  Print version number and exit
    \\
;

const TKR_START_HELP =
    \\Usage: tkr start [SESSION_NAME]
    \\
    \\Start a new session, stopping any existing session.
    \\
    \\Options:
    \\  --session NAME  Name of the session to start
    \\  --help, -h      Print this menu and exit
    \\
;

const TKR_STOP_HELP =
    \\Usage: tkr stop
    \\
    \\Stop the current session.
    \\
    \\Options:
    \\  --help, -h  Print this menu and exit
    \\
;

const TKR_TOTAL_HELP =
    \\Usage: tkr total
    \\
    \\Show the total time accumulated across all sessions.
    \\
    \\Options:
    \\  --help, -h  Print this menu and exit
    \\
;

const TKR_QUERY_HELP =
    \\Usage: tkr query [SESSION_NAME]
    \\
    \\Query the current session or the total time for a specific session.
    \\
    \\Options:
    \\  --session NAME  Name of the session to query
    \\  --help, -h      Print this menu and exit
    \\
;

const TKR_RESET_HELP =
    \\Usage: tkr reset [--yes]
    \\
    \\Reset all session data (dangerous).
    \\
    \\Options:
    \\  --yes       Skip confirmation
    \\  --help, -h  Print this menu and exit
    \\
;

pub fn printHelp(writer: *Io.Writer, context: Menu) Io.Writer.Error!void {
    const help_text = switch (context) {
        .none => TKR_HELP,

        .start => TKR_START_HELP,
        .stop => TKR_STOP_HELP,
        .total => TKR_TOTAL_HELP,
        .query => TKR_QUERY_HELP,
        .reset => TKR_RESET_HELP,
    };

    try writer.writeAll(help_text);
}
