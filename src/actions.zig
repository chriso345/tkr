//! Interfaces with the saved csv file
const std = @import("std");
const builtin = @import("builtin");

pub fn createSession(
    io: std.Io,
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
) !void {
    const app_dir = try getAppDataDir(allocator, env, "tkr");
    defer allocator.free(app_dir);
    const dir = try createAppDir(io, app_dir);
    const file = try createSessionFile(dir, io, "session.csv");
    _ = file; // autofix
}

fn createAppDir(io: std.Io, dir: []u8) !std.Io.Dir {
    std.log.debug("App Dir: {s}", .{dir});
    std.Io.Dir.createDirAbsolute(io, dir, .default_dir) catch |e| {
        if (e != std.Io.Dir.CreateDirError.PathAlreadyExists) {
            std.log.err("Encountered error when trying to create directory: {any}", .{e});
            return error.CannotGetDirectory;
        }
    };
    return try std.Io.Dir.openDirAbsolute(io, dir, .{ .access_sub_paths = true });
}

fn createSessionFile(dir: std.Io.Dir, io: std.Io, filename: []const u8) !std.Io.File {
    std.log.debug("Filename: {s}", .{filename});
    return try dir.createFile(io, filename, .{ .read = true, .truncate = false });
}

fn getAppDataDir(
    allocator: std.mem.Allocator,
    env: *const std.process.Environ.Map,
    app_name: []const u8,
) ![]u8 {
    switch (builtin.os.tag) {
        .windows => {
            const local_app_data = env.get("LOCALAPPDATA") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ local_app_data, app_name });
        },
        .macos => {
            const home = env.get("HOME") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ home, "Library", "Application Support", app_name });
        },
        .linux, .freebsd, .netbsd, .openbsd, .dragonfly => {
            if (env.get("XDG_DATA_HOME")) |xdg| {
                if (xdg.len > 0) {
                    return std.fs.path.join(allocator, &.{ xdg, app_name });
                }
            }
            const home = env.get("HOME") orelse return error.AppDataDirUnavailable;
            return std.fs.path.join(allocator, &.{ home, ".local", "share", app_name });
        },
        else => @compileError("Unsupported OS"),
    }
}
