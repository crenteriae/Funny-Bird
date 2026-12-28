const builtin = @import("builtin");
const std = @import("std");
const raylib = @import("raylib");
const funny_bird = @import("funny_bird");
const win32 = @import("os/win32.zig");
const x11 = @import("os/x11.zig");
const input_mask = @import("input_mask.zig");

const Vec2 = funny_bird.bird.Vec2;

var conn: ?x11.Connection = null;

pub fn init(window_w: i32, window_h: i32, window_name: [:0]const u8) !void {
    raylib.setConfigFlags(.{
        .window_transparent = true,
        .window_undecorated = true,
        .window_topmost = true,
    });
    raylib.initWindow(window_w, window_h, window_name);
    switch (builtin.os.tag) {
        .windows => win32.hideFromTaskbar(raylib.getWindowHandle()),
        .linux => conn = x11.Connection.init() orelse return error.X11ConnectionFailed,
        else => {},
    }
}

// raylib getMousePosition() returns cursor relative to the window
// therefore it is impossible to consistently determine mouse position on drag events
// cursor position must then be determined via screen coordinates
pub fn globalMousePosition() Vec2 {
    switch (builtin.os.tag) {
        .linux => {
            const c = &conn.?;
            const pos = c.globalMousePosition();
            return .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
        },
        .windows => {
            const p = win32.getCursorPos();
            return .{ .x = @floatFromInt(p.x), .y = @floatFromInt(p.y) };
        },
        else => {
            const win = raylib.getWindowPosition();
            const mouse = raylib.getMousePosition();
            return .{ .x = win.x + mouse.x, .y = win.y + mouse.y };
        },
    }
}

pub fn applyInputMask(
    allocator: std.mem.Allocator,
    mask: *const input_mask.SheetMask,
    frame: u32,
    flip_x: bool,
    window_w: u32,
    window_h: u32,
) void {
    var rects: std.ArrayList(input_mask.Rect) = .empty;
    defer rects.deinit(allocator);
    mask.appendFrameRects(allocator, &rects, frame, flip_x, window_w, window_h) catch {
        clearInputMask(window_w, window_h);
        return;
    };

    if (rects.items.len == 0) { // fully transparent frame
        clearInputMask(window_w, window_h);
        return;
    }

    switch (builtin.os.tag) {
        .linux => {
            const c = &conn.?;
            var xrects: std.ArrayList(x11.XRectangle) = .empty;
            defer xrects.deinit(allocator);
            for (rects.items) |r| {
                xrects.append(allocator, .{
                    .x = @intCast(r.left),
                    .y = @intCast(r.top),
                    .width = @intCast(r.right - r.left),
                    .height = @intCast(r.bottom - r.top),
                }) catch {
                    clearInputMask(window_w, window_h);
                    return;
                };
            }

            c.setInputRegion(x11WindowId(), xrects.items) catch {
                clearInputMask(window_w, window_h);
                return;
            };
        },
        .windows => {
            var wrects: std.ArrayList(win32.RECT) = .empty;
            defer wrects.deinit(allocator);
            for (rects.items) |r| {
                wrects.append(allocator, .{
                    .left = @intCast(r.left),
                    .top = @intCast(r.top),
                    .right = @intCast(r.right),
                    .bottom = @intCast(r.bottom),
                }) catch {
                    clearInputMask(window_w, window_h);
                    return;
                };
            }
            win32.setInputRegion(raylib.getWindowHandle(), wrects.items);
        },
        else => {},
    }
}

pub fn deinit() void {
    if (builtin.os.tag == .linux) {
        if (conn) |*c| c.deinit();
        conn = null;
    }
    raylib.closeWindow();
}

fn x11WindowId() c_ulong {
    if (builtin.os.tag != .linux) unreachable;
    const handle = raylib.getWindowHandle();
    return @as(*const c_ulong, @ptrCast(@alignCast(handle))).*;
}

fn clearInputMask(window_w: u32, window_h: u32) void {
    switch (builtin.os.tag) {
        .linux => {
            const c = &conn.?;
            c.clearInputRegion(x11WindowId(), window_w, window_h);
        },
        .windows => {
            win32.clearInputRegion(raylib.getWindowHandle(), window_w, window_h);
        },
        else => {},
    }
}
