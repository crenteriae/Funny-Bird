const std = @import("std");
const backend = @import("backend/root.zig");
const funny_bird = @import("funny_bird");
const graphics = @import("graphics.zig");

const Rect = funny_bird.bird.Rect;
const Vec2 = funny_bird.bird.Vec2;

pub fn init(
    allocator: std.mem.Allocator,
    window: *backend.Window,
) ![]Rect {
    return try list(allocator, window);
}

pub fn list(alloc: std.mem.Allocator, window: *const backend.Window) ![]Rect {
    const count = window.monitorCount();
    if (count == 0) return error.NoMonitors;
    const rects = try alloc.alloc(Rect, count);
    errdefer alloc.free(rects);
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const bounds = window.monitorBounds(i);
        rects[i] = .{
            .x = bounds.x,
            .y = bounds.y,
            .w = bounds.width,
            .h = bounds.height,
        };
    }
    return rects;
}

pub fn currentIndex(window: *const backend.Window, rects: []const Rect) usize {
    const index = window.currentMonitor();
    return @min(index, rects.len - 1);
}
