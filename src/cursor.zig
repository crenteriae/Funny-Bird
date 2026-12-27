// raylib getMousePosition() returns cursor relative to the window
// therefore it is impossible to consistently determine mouse position on drag events
// cursor position must then be determined via screen coordinates

const std = @import("std");
const builtin = @import("builtin");
const raylib = @import("raylib");
const funny_bird = @import("funny_bird");
const Vec2 = funny_bird.bird.Vec2;

const x11 = struct {
    var display: ?*anyopaque = null;

    extern fn XOpenDisplay(name: ?[*:0]const u8) ?*anyopaque;
    extern fn XCloseDisplay(display: *anyopaque) c_int;
    extern fn XDefaultRootWindow(display: *anyopaque) c_ulong;
    extern fn XQueryPointer(
        display: *anyopaque,
        w: c_ulong,
        root_return: ?*c_ulong,
        child_return: ?*c_ulong,
        root_x_return: ?*c_int,
        root_y_return: ?*c_int,
        win_x_return: ?*c_int,
        win_y_return: ?*c_int,
        mask_return: ?*c_uint,
    ) c_int;

    fn globalMousePosition() Vec2 {
        if (display == null) display = XOpenDisplay(null);
        const dpy = display orelse return fallback();

        const root = XDefaultRootWindow(dpy);
        var root_ret: c_ulong = 0;
        var child_ret: c_ulong = 0;
        var root_x: c_int = 0;
        var root_y: c_int = 0;
        var win_x: c_int = 0;
        var win_y: c_int = 0;
        var mask: c_uint = 0;
        _ = XQueryPointer(
            dpy,
            root,
            &root_ret,
            &child_ret,
            &root_x,
            &root_y,
            &win_x,
            &win_y,
            &mask,
        );

        return .{ .x = @floatFromInt(root_x), .y = @floatFromInt(root_y) };
    }

    fn deinit() void {
        if (display) |dpy| {
            _ = XCloseDisplay(dpy);
            display = null;
        }
    }
};

const win32 = struct {
    // long is 32-bit on Windows
    const POINT = extern struct {
        x: c_long,
        y: c_long,
    };

    extern fn GetCursorPos(lpPoint: *POINT) c_int;

    fn globalMousePosition() Vec2 {
        var p: POINT = .{ .x = 0, .y = 0 };
        _ = GetCursorPos(&p);
        return .{ .x = @floatFromInt(p.x), .y = @floatFromInt(p.y) };
    }
};

pub fn globalMousePosition() Vec2 {
    switch (builtin.os.tag) {
        .linux => return x11.globalMousePosition(),
        .windows => return win32.globalMousePosition(),
        else => return fallback(),
    }
}

pub fn deinit() void {
    switch (builtin.os.tag) {
        .linux => x11.deinit(),
        else => {},
    }
}

fn fallback() Vec2 {
    const win = raylib.getWindowPosition();
    const mouse = raylib.getMousePosition();
    return .{ .x = win.x + mouse.x, .y = win.y + mouse.y };
}
