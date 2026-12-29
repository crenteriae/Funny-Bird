const std = @import("std");

const funny_bird = @import("funny_bird");
const backend = @import("backend/root.zig");
const app = @import("app.zig");
const utils = @import("utils.zig");

const base_w = 96;
const base_h = 96;
const name = "Funny Bird";

pub fn main(init: std.process.Init) !void {
    const sheet_bytes = @embedFile("assets/spritesheet_house finch.png");
    var b = try backend.create(
        init.gpa,
        init,
        sheet_bytes,
        base_w,
        base_h,
        name,
        funny_bird.sheet.frame_size,
        funny_bird.sheet.columns,
        funny_bird.sheet.rows,
    );
    defer b.deinit();

    const backend_monitors = b.monitorRects();
    const monitors = try init.gpa.alloc(funny_bird.bird.Rect, backend_monitors.len);
    defer init.gpa.free(monitors);
    for (backend_monitors, 0..) |m, i| {
        monitors[i] = .{ .x = m.x, .y = m.y, .w = m.w, .h = m.h };
    }
    const world = funny_bird.bird.World{
        .monitors = monitors,
        .window_w = @floatFromInt(b.windowWidth()),
        .window_h = @floatFromInt(b.windowHeight()),
    };

    const ts = std.Io.Clock.now(.awake, init.io);
    const randSeed: u64 = @intCast(std.Io.Timestamp.toMilliseconds(ts));
    const bird = funny_bird.bird.Bird.init(world, b.initialMonitor(), randSeed);
    b.setWindowPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    const last_time = utils.monotonicSeconds(init);
    const window_rect: backend.graphics.Rectangle = .{
        .x = 0,
        .y = 0,
        .w = @floatFromInt(b.windowWidth()),
        .h = @floatFromInt(b.windowHeight()),
    };

    var ctx = app.App{
        .backend = &b,
        .init = init,
        .last_time = last_time,
        .bird = bird,
        .world = world,
        .destination_rect = window_rect,
        .applied_scale = b.displayScale(),
    };

    while (!b.shouldClose()) {
        ctx.tick();
    }
}
