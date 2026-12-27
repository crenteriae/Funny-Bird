const std = @import("std");
const builtin = @import("builtin");
const raylib = @import("raylib");
const win32 = @import("os/win32.zig");

pub fn initWindow(w: i32, h: i32, name: [:0]const u8) void {
    raylib.setConfigFlags(.{
        .window_transparent = true,
        .window_undecorated = true,
        .window_topmost = true,
    });
    raylib.initWindow(w, h, name);
    if (builtin.os.tag == .windows) {
        win32.hideFromTaskbar(raylib.getWindowHandle());
    }
}

pub fn deinit() void {
    raylib.closeWindow();
}
