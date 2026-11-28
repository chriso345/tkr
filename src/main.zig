const std = @import("std");
const Io = std.Io;

pub fn main(init: std.process.Init) !void {
    // const arena: std.mem.Allocator = init.arena.allocator();
    // const args = try init.minimal.args.toSlice(arena);
    // if (args.len > 1) {
    //     std.log.err("tkr does not take any arguments, but got {d} arguments", .{args.len - 1});
    //     return;
    // }

    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    try stdout_writer.print("Hello, world!\n", .{});
    try stdout_writer.flush();
}
