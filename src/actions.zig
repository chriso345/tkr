//! Interfaces with the saved csv file

const std = @import("std");
const builtin = @import("builtin");

const csv = @import("zig_csv");

const app_name = "tkr";
const session_filename = "session.csv";
const max_file_size = 64 * 1024 * 1024;

const Session = struct {
    name: []const u8,
    start: u64,
    end: ?u64,
};

const columns = [_][]const u8{ "name", "start", "end" };

/// Handle on the persisted session table. Load with `open`, modify through
/// `table`, persist with `save`, and always release with `close`.
const Store = struct {
    io: std.Io,
    allocator: std.mem.Allocator,
    dir: std.Io.Dir,
    table: csv.Table,

    fn open(
        io: std.Io,
        allocator: std.mem.Allocator,
        env: *const std.process.Environ.Map,
    ) !Store {
        const app_dir = try getAppDataDir(allocator, env, app_name);
        defer allocator.free(app_dir);
        const dir = try createAppDir(io, app_dir);
        errdefer dir.close(io);

        var table = csv.Table.init(allocator, csv.LexerSettings.default());
        errdefer table.deinit();

        // A missing file simply means no sessions have been recorded yet.
        const contents = dir.readFileAlloc(io, session_filename, allocator, .limited(max_file_size)) catch |e| switch (e) {
            error.FileNotFound => return .{ .io = io, .allocator = allocator, .dir = dir, .table = table },
            else => {
                std.log.err("Unable to read {s}: {s}", .{ session_filename, @errorName(e) });
                return e;
            },
        };
        defer allocator.free(contents);

        // An empty file has no header row, which the table would reject.
        if (std.mem.trim(u8, contents, " \t\r\n").len > 0) {
            table.parse(contents) catch |e| {
                std.log.err("{s} is malformed ({s}); fix or `tkr reset --yes` it", .{ session_filename, @errorName(e) });
                return error.CorruptSessionFile;
            };
            if (!hasValidHeader(table)) {
                std.log.err("{s} has an unexpected header; expected name,start,end", .{session_filename});
                return error.CorruptSessionFile;
            }
        }

        return .{ .io = io, .allocator = allocator, .dir = dir, .table = table };
    }

    fn hasValidHeader(table: csv.Table) bool {
        if (table.getRowCount() == 0 or table.getColumnCount() != columns.len) return false;
        const header = table.getRowByIndex(0) catch return false;
        for (columns, header) |want, got| {
            if (!std.mem.eql(u8, want, got)) return false;
        }
        return true;
    }

    /// Number of recorded sessions (the header row is not counted).
    fn count(self: *const Store) usize {
        const rows = self.table.getRowCount();
        return if (rows == 0) 0 else rows - 1;
    }

    fn close(self: *Store) void {
        self.table.deinit();
        self.dir.close(self.io);
    }

    /// Atomically replace the session file with the current table contents.
    fn save(self: *Store) !void {
        const data = try self.table.exportCSV(self.allocator);
        defer self.allocator.free(data);

        var atomic = try self.dir.createFileAtomic(self.io, session_filename, .{ .replace = true });
        defer atomic.deinit(self.io);
        try atomic.file.writeStreamingAll(self.io, data);
        try atomic.replace(self.io);
    }

    /// Decode session `index` (0-based, excluding the header). `name` borrows
    /// from the table and stays valid until that row is deleted.
    fn row(self: *Store, index: usize) !Session {
        const fields = try self.table.getRowByIndex(index + 1);
        const bad = struct {
            fn log(i: usize, field: []const u8, value: []const u8) error{CorruptSessionFile} {
                std.log.err("Row {d} is invalid: bad {s} value '{s}'", .{ i + 1, field, value });
                return error.CorruptSessionFile;
            }
        }.log;
        const start = std.fmt.parseInt(u64, fields[1], 10) catch return bad(index, "start", fields[1]);
        const end: ?u64 = if (fields[2].len == 0)
            null
        else
            std.fmt.parseInt(u64, fields[2], 10) catch return bad(index, "end", fields[2]);
        return .{ .name = fields[0], .start = start, .end = end };
    }

    fn setEnd(self: *Store, index: usize, end: u64) !void {
        var buf: [32]u8 = undefined;
        const text = try std.fmt.bufPrint(&buf, "{d}", .{end});
        try self.table.replaceValue(index + 1, 2, text);
    }

    fn append(self: *Store, s: Session) !void {
        if (self.table.getRowCount() == 0) {
            _ = try self.table.insertEmptyRow(null);
            for (columns, 0..) |col, i| {
                _ = try self.table.insertEmptyColumn(null);
                try self.table.replaceValue(0, i, col);
            }
        }
        const r = try self.table.insertEmptyRow(null);
        var start_buf: [32]u8 = undefined;
        try self.table.replaceValue(r, 0, s.name);
        try self.table.replaceValue(r, 1, try std.fmt.bufPrint(&start_buf, "{d}", .{s.start}));
        if (s.end) |end| {
            var end_buf: [32]u8 = undefined;
            try self.table.replaceValue(r, 2, try std.fmt.bufPrint(&end_buf, "{d}", .{end}));
        }
    }

    /// Mark every running session as ended at `now`. Returns how many were stopped.
    /// Running sessions are written to `out` as they are stopped.
    fn stopRunning(self: *Store, out: *std.Io.Writer, now: u64) !usize {
        var stopped: usize = 0;
        for (0..self.count()) |i| {
            const s = try self.row(i);
            if (s.end != null) continue;
            const end = @max(now, s.start);
            try self.setEnd(i, end);
            try out.print("Stopped session {s} after {f}\n", .{ displayName(s.name), fmtDuration(end - s.start) });
            stopped += 1;
        }
        return stopped;
    }
};

pub fn startSession(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
    name: []const u8,
) !void {
    var store = try Store.open(io, allocator, env);
    defer store.close();

    const upper = try std.ascii.allocUpperString(allocator, name);
    defer allocator.free(upper);

    const now = nowSeconds(io);
    _ = try store.stopRunning(out, now);
    try store.append(.{ .name = upper, .start = now, .end = null });
    try store.save();

    try out.print("Started session {s}\n", .{displayName(upper)});
}

pub fn stopSession(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
) !void {
    var store = try Store.open(io, allocator, env);
    defer store.close();

    const stopped = try store.stopRunning(out, nowSeconds(io));
    if (stopped == 0) {
        try out.print("No session is currently running\n", .{});
        return;
    }
    try store.save();
}

pub fn totalTime(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
) !void {
    var store = try Store.open(io, allocator, env);
    defer store.close();

    const now = nowSeconds(io);
    var total: u64 = 0;
    var running: usize = 0;
    const count = store.count();
    for (0..count) |i| {
        const s = try store.row(i);
        total += elapsed(s, now);
        if (s.end == null) running += 1;
    }

    try out.print("Total time: {f} across {d} session{s}", .{ fmtDuration(total), count, plural(count) });
    if (running > 0) try out.print(" (including a running session)", .{});
    try out.print("\n", .{});
}

/// With an empty `name`, report the currently running session. Otherwise
/// report the total time spent in sessions with that name.
pub fn querySession(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
    name: []const u8,
) !void {
    var store = try Store.open(io, allocator, env);
    defer store.close();

    const now = nowSeconds(io);

    if (name.len == 0) {
        var found = false;
        for (0..store.count()) |i| {
            const s = try store.row(i);
            if (s.end != null) continue;
            found = true;
            try out.print("Current session {s}: {f} (running)\n", .{ displayName(s.name), fmtDuration(elapsed(s, now)) });
        }
        if (!found) try out.print("No session is currently running\n", .{});
        return;
    }

    const upper = try std.ascii.allocUpperString(allocator, name);
    defer allocator.free(upper);

    var total: u64 = 0;
    var matches: usize = 0;
    var running = false;
    for (0..store.count()) |i| {
        const s = try store.row(i);
        if (!std.mem.eql(u8, s.name, upper)) continue;
        matches += 1;
        total += elapsed(s, now);
        if (s.end == null) running = true;
    }

    if (matches == 0) {
        try out.print("No sessions named '{s}' found\n", .{upper});
        return;
    }
    try out.print("Session '{s}': {f} across {d} session{s}{s}\n", .{
        upper,
        fmtDuration(total),
        matches,
        plural(matches),
        if (running) " (one still running)" else "",
    });
}

/// Delete all recorded sessions. Requires `confirmed` since this is irreversible.
pub fn resetSessions(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    out: *std.Io.Writer,
    confirmed: bool,
) !void {
    if (!confirmed) {
        try out.print("This permanently deletes all session data. Re-run with `tkr reset --yes` to confirm.\n", .{});
        return;
    }

    const app_dir = try getAppDataDir(allocator, env, app_name);
    defer allocator.free(app_dir);
    const dir = std.Io.Dir.openDirAbsolute(io, app_dir, .{ .access_sub_paths = true }) catch |e| switch (e) {
        error.FileNotFound => {
            try out.print("No session data to delete\n", .{});
            return;
        },
        else => return e,
    };
    defer dir.close(io);

    dir.deleteFile(io, session_filename) catch |e| switch (e) {
        error.FileNotFound => {
            try out.print("No session data to delete\n", .{});
            return;
        },
        else => return e,
    };
    try out.print("All session data deleted\n", .{});
}

fn nowSeconds(io: std.Io) u64 {
    const secs = std.Io.Clock.real.now(io).toSeconds();
    return if (secs < 0) 0 else @intCast(secs);
}

/// Seconds spent in `s`; sessions still running are measured up to `now`.
fn elapsed(s: Session, now: u64) u64 {
    return (s.end orelse now) -| s.start;
}

fn displayName(name: []const u8) []const u8 {
    return if (name.len == 0) "(unnamed)" else name;
}

fn plural(n: usize) []const u8 {
    return if (n == 1) "" else "s";
}

const Duration = struct {
    seconds: u64,

    pub fn format(self: Duration, w: *std.Io.Writer) std.Io.Writer.Error!void {
        const h = self.seconds / 3600;
        const m = (self.seconds % 3600) / 60;
        const s = self.seconds % 60;
        try w.print("{d}:{d:0>2}:{d:0>2}", .{ h, m, s });
    }
};

fn fmtDuration(seconds: u64) Duration {
    return .{ .seconds = seconds };
}

fn createAppDir(io: std.Io, dir: []u8) !std.Io.Dir {
    std.log.debug("App Dir: {s}", .{dir});
    return std.Io.Dir.cwd().createDirPathOpen(io, dir, .{}) catch |e| {
        std.log.err("Encountered error when trying to create directory: {any}", .{e});
        return error.CannotGetDirectory;
    };
}

fn getAppDataDir(
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    name: []const u8,
) ![]u8 {
    switch (builtin.os.tag) {
        .windows => {
            const local_app_data = env.get("LOCALAPPDATA") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ local_app_data, name });
        },
        .macos => {
            const home = env.get("HOME") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ home, "Library", "Application Support", name });
        },
        .linux, .freebsd, .netbsd, .openbsd, .dragonfly => {
            if (env.get("XDG_DATA_HOME")) |xdg| {
                if (xdg.len > 0) {
                    return std.fs.path.join(allocator, &.{ xdg, name });
                }
            }
            const home = env.get("HOME") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ home, ".local", "share", name });
        },
        else => @compileError("Unsupported OS"),
    }
}
