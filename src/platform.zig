const builtin = @import("builtin");
const std = @import("std");
const raylib = @import("raylib");
const funny_bird = @import("funny_bird");
const win32 = @import("os/win32.zig");
const x11 = @import("os/x11.zig");
const input_mask = @import("input_mask.zig");

const Vec2 = funny_bird.bird.Vec2;
const Rect = funny_bird.bird.Rect;

var conn: ?x11.Connection = null;
var xwayland = false;

pub fn init(process_init: std.process.Init, window_w: i32, window_h: i32, window_name: [:0]const u8) !void {
    xwayland = builtin.os.tag == .linux and
        process_init.environ_map.get("WAYLAND_DISPLAY") != null and
        process_init.environ_map.get("DISPLAY") != null;
    raylib.setConfigFlags(.{
        .window_transparent = true,
        .window_undecorated = true,
        .window_topmost = true,
        .window_hidden = xwayland,
    });
    raylib.initWindow(window_w, window_h, window_name);
    switch (builtin.os.tag) {
        .windows => win32.hideFromTaskbar(raylib.getWindowHandle()),
        .linux => conn = x11.Connection.init() orelse return error.X11ConnectionFailed,
        else => {},
    }
}

pub fn isXWayland() bool {
    return xwayland;
}

pub fn monitorBounds(index: i32) Rect {
    const p = raylib.getMonitorPosition(index);
    if (builtin.os.tag == .windows) {
        if (win32.workAreaForPoint(p.x, p.y)) |wa| {
            return .{
                .x = @floatFromInt(wa.left),
                .y = @floatFromInt(wa.top),
                .w = @floatFromInt(wa.right - wa.left),
                .h = @floatFromInt(wa.bottom - wa.top),
            };
        }
    }
    return .{
        .x = p.x,
        .y = p.y,
        .w = @floatFromInt(raylib.getMonitorWidth(index)),
        .h = @floatFromInt(raylib.getMonitorHeight(index)),
    };
}

/// Moves a hidden window to `initial_origin` and waits for the window to
/// receive a ConfigureNotify event from X11. This attempts to discover the
/// monitor the compositor assigns the window to.
pub fn showWindowAndReadNativeGeometry(
    process_init: std.process.Init,
    monitors: []const Rect,
    initial_origin: Vec2,
) ?Vec2 {
    if (builtin.os.tag != .linux) return null;
    if (!raylib.isWindowHidden()) return null;

    const c = &conn.?;
    const window = x11WindowId();

    c.moveWindow(window, @intFromFloat(initial_origin.x), @intFromFloat(initial_origin.y));
    c.selectStructureNotify(window);
    raylib.clearWindowState(.{ .window_hidden = true });

    // submits an empty blank frame to the window so the compositor is forced
    // to assign a position
    raylib.beginDrawing();
    raylib.clearBackground(raylib.Color.blank);
    raylib.endDrawing();
    raylib.swapScreenBuffer();
    raylib.pollInputEvents();

    const timeout_ms: i64 = 1000;
    const start_ms = std.Io.Clock.now(.awake, process_init.io).toMilliseconds();
    var origin: ?Vec2 = null;

    while (true) {
        const now_ms = std.Io.Clock.now(.awake, process_init.io).toMilliseconds();
        const remaining_ms = timeout_ms - (now_ms - start_ms);
        if (remaining_ms <= 0) break;
        if (!c.waitForConfigureNotify(process_init, remaining_ms)) break;

        const pos = c.windowRootPosition(window) orelse break;
        origin = .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };

        // we may have received a stale ConfigureNotify event at this point
        // this means the position may still not reflect the actual monitor
        // if so we continue polling for the correct event
        if (containsPoint(monitors, origin.?)) {
            return origin;
        }
    }

    // we've requested window visibility at this point so we can go ahead and
    // query the window root position directly and return that
    if (c.windowRootPosition(window)) |pos| {
        return .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
    }

    return origin;
}

fn containsPoint(rects: []const Rect, p: Vec2) bool {
    for (rects) |rect| {
        if (rect.contains(p)) return true;
    }
    return false;
}

// raylib getMousePosition() returns cursor relative to the window
// therefore it is impossible to consistently determine mouse position on drag events
// cursor position must then be determined via screen coordinates
pub fn globalMousePosition() Vec2 {
    return switch (builtin.os.tag) {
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
    };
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
