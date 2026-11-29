const std = @import("std");
const build = @import("build");

const Io = std.Io;

const actions = @import("actions.zig");

const Options = union(enum) {
    // Start a new session (stops any existing session)
    start: struct {
        session: []const u8 = "",

        h: bool = false,
        help: bool = false,
    },
    // Stop the current session
    stop: struct {
        h: bool = false,
        help: bool = false,
    },
    // Show the total time for all sessions
    total: struct {
        h: bool = false,
        help: bool = false,
    },
    // Query the current session or total time for a specific session
    query: struct {
        session: []const u8 = "",

        h: bool = false,
        help: bool = false,
    },
    // Reset all session data (dangerous)
    reset: struct {
        yes: bool = false,

        h: bool = false,
        help: bool = false,
    },

    help: bool,
    h: bool,
    version: bool,
    V: bool,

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
        .start => |opts| {
            if (opts.help or opts.h) {
                try @import("help.zig").printHelp(stdout_writer, .start);
            } else {
                try actions.startSession(io, init.gpa, init.environ_map, stdout_writer, opts.session);
            }
        },
        .stop => |opts| {
            if (opts.help or opts.h) {
                try @import("help.zig").printHelp(stdout_writer, .stop);
            } else {
                try actions.stopSession(io, init.gpa, init.environ_map, stdout_writer);
            }
        },
        .reset => |opts| {
            if (opts.help or opts.h) {
                try @import("help.zig").printHelp(stdout_writer, .reset);
            } else {
                try actions.resetSessions(io, init.gpa, init.environ_map, stdout_writer, opts.yes);
            }
        },
        .total => |opts| {
            if (opts.help or opts.h) {
                try @import("help.zig").printHelp(stdout_writer, .total);
            } else {
                try actions.totalTime(io, init.gpa, init.environ_map, stdout_writer);
            }
        },
        .query => |opts| {
            if (opts.help or opts.h) {
                try @import("help.zig").printHelp(stdout_writer, .query);
            } else {
                try actions.querySession(io, init.gpa, init.environ_map, stdout_writer, opts.session);
            }
        },
        .help, .h => {
            try @import("help.zig").printHelp(stdout_writer, .none);
        },
        .version, .V => {
            try printVersion(stdout_writer);
        },
        else => unreachable,
    }
    try stdout_writer.flush();
}

fn printVersion(writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print("tkr version {s}\n", .{build.version});
}

fn parseArgs(args: []const []const u8) !Options {
    if (args.len == 0) return error.MissingArgument; // TODO: Should print help menu

    const union_info = @typeInfo(Options).@"union";
    inline for (union_info.field_names, union_info.field_types) |field_name, field_type| {
        if (@typeInfo(field_type) == .@"struct" and std.mem.eql(u8, args[0], field_name)) {
            var payload: field_type = .{};
            try parseStructFields(field_type, &payload, args[1..]);
            return @unionInit(Options, field_name, payload);
        } else if (@typeInfo(field_type) == .bool and
            (args[0].len > 3 and std.mem.startsWith(u8, args[0], "--") or
                (args[0].len == 2 and std.mem.startsWith(u8, args[0], "-"))))
        {
            var cli_name = args[0][1..];
            if (args[0].len > 3) cli_name = cli_name[1..];

            if (matchesFlagName(field_name, cli_name)) {
                return @unionInit(Options, field_name, true);
            }
        }
    }

    // TODO: Add a fuzzy catch to this? "Did you mean '...'"
    return error.UnknownOption;
}

fn parseStructFields(comptime S: type, target: *S, args: []const []const u8) !void {
    const info = @typeInfo(S).@"struct";
    var pos_index: usize = 0; // number of positionals consumed so far (runtime)
    var i: usize = 0;

    while (i < args.len) : (i += 1) {
        const arg = args[i];

        // --flag handling: bools are switches, everything else takes a value
        if ((arg.len > 3 and std.mem.startsWith(u8, arg, "--")) or
            (arg.len == 2 and std.mem.startsWith(u8, arg, "-")))
        {
            var flag_name = arg[1..];
            if (arg.len > 3) flag_name = flag_name[1..];

            var matched = false;
            inline for (info.field_names, info.field_types) |name, T| {
                if (!matched and matchesFlagName(name, flag_name)) {
                    matched = true;
                    if (T == bool) {
                        @field(target, name) = true;
                    } else {
                        i += 1;
                        if (i >= args.len) return error.MissingFlagValue;
                        @field(target, name) = try parseValue(T, args[i]);
                    }
                }
            }
            if (!matched) {
                std.log.err("Unknown flag: {s}", .{arg});
                return error.UnknownFlag;
            }
            continue;
        }

        // Positional: assign to the pos_index-th non-bool field
        var seen: usize = 0;
        var assigned = false;
        inline for (info.field_names, info.field_types) |name, T| {
            if (T != bool and !assigned) {
                if (seen == pos_index) {
                    @field(target, name) = try parseValue(T, arg);
                    assigned = true;
                }
                seen += 1;
            }
        }
        if (!assigned) return error.ExtraPositionalArgument;
        pos_index += 1;
    }
}

fn parseValue(comptime V: type, raw: []const u8) !V {
    return switch (@typeInfo(V)) {
        .int => try std.fmt.parseInt(V, raw, 10),
        .float => try std.fmt.parseFloat(V, raw),
        .pointer => |ptr| if (ptr.size == .slice and ptr.child == u8)
            raw
        else
            @compileError("Unsupported pointer type"),
        else => @compileError("Unsupported CLI field type: " ++ @typeName(V)),
    };
}

fn matchesFlagName(comptime field_name: []const u8, cli_name: []const u8) bool {
    if (field_name.len != cli_name.len) return false;
    for (field_name, cli_name) |a, b| {
        const expected = if (a == '_') '-' else a;
        if (expected != b) return false;
    }
    return true;
}
