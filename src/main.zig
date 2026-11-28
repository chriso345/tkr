const std = @import("std");
const Io = std.Io;

const build = @import("build");

const TKR_HELP =
    \\Usage: tkr COMMAND [OPTIONS]
    \\
    \\Commands:
    \\  start         Start a new session (stops any existing session)
    \\  stop          Stop the current session
    \\  total         Show the total time for all sessions
    \\  query         Query the current session or total time for a specific session
    \\  reset         Reset all session data (dangerous)
    \\
    \\General Options:
    \\  --help        Print this menu and exit
    \\  --version     Print version number and exit
    \\
    \\
;

const Options = union(enum) {
    // Start a new session (stops any existing session)
    start: struct {},
    // Stop the current session
    stop: struct {},
    // Show the total time for all sessions
    total: struct {},
    // Query the current session or total time for a specific session
    query: struct {},
    // Reset all session data (dangerous)
    reset: struct {},

    help: bool,
    version: bool,

    none, // Required for the unreachable branch of switch
};

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    const cmd = parseArgs(args[1..]) catch |err| {
        std.log.err("Argument error: {s}\n", .{@errorName(err)});
        return;
    };

    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    switch (cmd) {
        .start => {
            try stdout_writer.print("START\n", .{});
        },
        .stop => {
            try stdout_writer.print("STOP\n", .{});
        },
        .reset => {
            try stdout_writer.print("RESET\n", .{});
        },
        .total => {
            try stdout_writer.print("TOTAL\n", .{});
        },
        .query => {
            try stdout_writer.print("QUERY\n", .{});
        },
        .help => {
            try printHelp(stdout_writer);
        },
        .version => {
            try printVersion(stdout_writer);
        },
        else => unreachable,
    }
    try stdout_writer.flush();
}

fn printHelp(writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print(TKR_HELP, .{});
}

fn printVersion(writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print("tkr version {s}\n", .{build.version});
}

fn parseArgs(args: []const []const u8) !Options {
    if (args.len == 0) return error.MissingArgument;

    const union_info = @typeInfo(Options).@"union";
    inline for (union_info.field_names, union_info.field_types) |field_name, field_type| {
        if (@typeInfo(field_type) == .@"struct" and std.mem.eql(u8, args[0], field_name)) {
            var payload: field_type = .{};
            try parseStructFields(field_type, &payload, args[1..]);
            return @unionInit(Options, field_name, payload);
        } else if (@typeInfo(field_type) == .bool and std.mem.startsWith(u8, args[0], "--")) {
            const cli_name = args[0][2..];
            if (matchesFlagName(field_name, cli_name)) {
                return @unionInit(Options, field_name, true);
            }
        }
    }

    // TODO: Add a fuzzy catch to this? "Did you mean '...'"
    return error.UnknownOption;
}

fn parseStructFields(comptime S: type, target: *S, args: []const []const u8) !void {
    const struct_info = @typeInfo(S).@"struct";
    var i: usize = 0;

    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (!std.mem.startsWith(u8, arg, "--")) return error.UnexpectedPositionalArg;
        const flag_name = arg[2..];

        var matched = false;
        inline for (struct_info.field_names, struct_info.field_types) |field_name, field_type| {
            if (matchesFlagName(field_name, flag_name)) {
                matched = true;
                if (field_type == bool) {
                    @field(target, field_name) = true;
                } else {
                    i += 1;
                    if (i >= args.len) return error.MissingFlagValue;
                    @field(target, field_name) = try parseValue(field_type, args[i]);
                }
            }
        }
        if (!matched) return error.UnknownFlag;
    }
}

fn matchesFlagName(comptime field_name: []const u8, cli_name: []const u8) bool {
    if (field_name.len != cli_name.len) return false;
    for (field_name, cli_name) |a, b| {
        const expected = if (a == '_') '-' else a;
        if (expected != b) return false;
    }
    return true;
}

fn parseValue(comptime V: type, raw: []const u8) !V {
    return switch (@typeInfo(V)) {
        .int => try std.fmt.parseInt(V, raw, 10),
        .float => try std.fmt.parseFloat(V, raw),
        .pointer => |ptr| if (ptr.size == .slice and ptr.child == u8) raw else @compileError("Unsupported pointer type"),
        else => @compileError("Unsupported CLI field type: " ++ @typeName(V)),
    };
}
