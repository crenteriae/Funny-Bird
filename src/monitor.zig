const std = @import("std");
const builtin = @import("builtin");
const raylib = @import("raylib");
const funny_bird = @import("funny_bird");
const win32 = @import("os/win32.zig");

const Rect = funny_bird.bird.Rect;
const Vec2 = funny_bird.bird.Vec2;
const World = funny_bird.bird.World;

pub const Monitor = struct {
    index: i32,
    bounds: Rect,

    pub fn current() Monitor {
        const index = raylib.getCurrentMonitor();
        return .{ .index = index, .bounds = boundsOf(index) };
    }

    pub fn boundsOf(index: i32) Rect {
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

    pub fn world(self: Monitor, window_w: f32, window_h: f32) World {
        return .{
            .bounds = self.bounds,
            .ground_y = self.bottom() - window_h,
            .window_w = window_w,
            .window_h = window_h,
        };
    }

    pub fn bottomCenter(self: Monitor, window_w: f32, window_h: f32) Vec2 {
        return .{
            .x = self.bounds.x + (self.bounds.w - window_w) / 2.0,
            .y = self.bottom() - window_h,
        };
    }

    fn bottom(self: Monitor) f32 {
        return self.bounds.y + self.bounds.h;
    }

    // xwayland environments have no way to reliably determine what monitor their window is on
    // as application requests to the X server may later be relocated by the compositor
    // and the compositor offers no way for the client to query its final state
    //
    // as such, here's a crappy workaround for hyprland via socket discovery
    // so I personally don't have to worry about it
    pub fn hyprlandFocused(init: std.process.Init) ?Monitor {
        if (builtin.os.tag != .linux) return null;
        const is_xwayland = init.environ_map.get("WAYLAND_DISPLAY") != null and init.environ_map.get("DISPLAY") != null;
        if (!is_xwayland) return null;

        var arena = std.heap.ArenaAllocator.init(init.gpa);
        defer arena.deinit();
        const alloc = arena.allocator();

        const monitors = hyprJson(init, alloc, "j/monitors") orelse return null;
        if (monitors != .array) return null;

        for (monitors.array.items) |mon| {
            if (mon != .object) continue;
            const focused = mon.object.get("focused") orelse continue;
            const name = mon.object.get("name") orelse continue;
            if (focused != .bool or name != .string or !focused.bool) continue;

            var idx: i32 = 0;
            const count = raylib.getMonitorCount();
            while (idx < count) : (idx += 1) {
                if (std.mem.eql(u8, name.string, raylib.getMonitorName(idx))) {
                    return .{ .index = idx, .bounds = boundsOf(idx) };
                }
            }
            return null;
        }
        return null;
    }

    fn hyprJson(init: std.process.Init, alloc: std.mem.Allocator, request: []const u8) ?std.json.Value {
        const runtime = init.environ_map.get("XDG_RUNTIME_DIR") orelse return null;
        const sig = init.environ_map.get("HYPRLAND_INSTANCE_SIGNATURE") orelse return null;
        const path = std.fmt.allocPrint(alloc, "{s}/hypr/{s}/.socket.sock", .{ runtime, sig }) catch return null;

        const address = std.Io.net.UnixAddress.init(path) catch return null;
        var stream = address.connect(init.io) catch return null;
        defer stream.close(init.io);

        var wbuf: [1024]u8 = undefined;
        var writer = stream.writer(init.io, &wbuf);
        writer.interface.writeAll(request) catch return null;
        writer.interface.flush() catch return null;

        var rbuf: [4096]u8 = undefined;
        var reader = stream.reader(init.io, &rbuf);
        const raw = reader.interface.allocRemaining(alloc, .unlimited) catch return null;
        return std.json.parseFromSliceLeaky(std.json.Value, alloc, raw, .{}) catch null;
    }
};
