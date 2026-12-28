const std = @import("std");
const raylib = @import("raylib");
const funny_bird = @import("funny_bird");
const platform = @import("platform.zig");

const Rect = funny_bird.bird.Rect;
const Vec2 = funny_bird.bird.Vec2;

pub fn init(
    allocator: std.mem.Allocator,
    process_init: std.process.Init,
) ![]Rect {
    var monitors = try list(allocator);
    errdefer allocator.free(monitors);

    // we restrict XWayland to a single monitor
    // it is impossible to do multi-monitor setups in pure XWayland
    // this limitation may be removed later on by adding full pure Wayland support
    if (platform.isXWayland()) {
        var home = currentIndex(monitors);
        const initial_origin = monitors[home].center();
        if (platform.showWindowAndReadNativeGeometry(process_init, monitors, initial_origin)) |native_origin| {
            home = indexAt(monitors, native_origin) orelse nearestIndex(monitors, native_origin);
        }
        monitors[0] = monitors[home];
        monitors = try allocator.realloc(monitors, 1);
    }

    return monitors;
}

/// Returns global (virtual desktop) coordinates of every monitor.
fn list(alloc: std.mem.Allocator) ![]Rect {
    const count = raylib.getMonitorCount();
    if (count <= 0) return error.NoMonitors;
    const rects = try alloc.alloc(Rect, @intCast(count));
    errdefer alloc.free(rects);
    var i: i32 = 0;
    while (i < count) : (i += 1) rects[@intCast(i)] = platform.monitorBounds(i);
    return rects;
}

fn indexAt(rects: []const Rect, p: Vec2) ?usize {
    for (rects, 0..) |rect, index| {
        if (rect.contains(p)) return index;
    }
    return null;
}

fn nearestIndex(rects: []const Rect, p: Vec2) usize {
    var best: usize = 0;
    var best_d: f32 = std.math.floatMax(f32);

    for (rects, 0..) |rect, index| {
        const dx = @max(@max(rect.x - p.x, 0.0), p.x - rect.right());
        const dy = @max(@max(rect.y - p.y, 0.0), p.y - rect.bottom());
        const d = dx * dx + dy * dy;
        if (d < best_d) {
            best_d = d;
            best = index;
        }
    }

    return best;
}

pub fn currentIndex(rects: []const Rect) usize {
    const index: usize = @intCast(raylib.getCurrentMonitor());
    return @min(index, rects.len - 1);
}
