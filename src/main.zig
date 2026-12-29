const std = @import("std");

const funny_bird = @import("funny_bird");
const backend = @import("backend/root.zig");
const graphics = @import("graphics.zig");
const monitor = @import("monitor.zig");
const input_mask = @import("input_mask.zig");
const app = @import("app.zig");
const utils = @import("utils.zig");

const base_w = 96;
const base_h = 96;
const name = "Funny Bird";
const target_fps = 60.0;

pub fn main(init: std.process.Init) !void {
    var window = try backend.Window.init(.{
        .width = base_w,
        .height = base_h,
        .title = name,
        .identifier = name,
        .app_version = "0.0.0",
    });
    defer window.deinit();

    const iniitial_win_size = utils.scaledSize(window.displayScale(), funny_bird.sheet.frame_size);
    _ = window.setSize(iniitial_win_size.w, iniitial_win_size.h);

    var renderer = try backend.Renderer.init(&window);
    defer renderer.deinit();

    const sheet_bytes = @embedFile("assets/spritesheet_house finch.png");
    var image = try backend.decodePng(init.gpa, sheet_bytes);
    defer image.deinit(init.gpa);

    var sheet = try renderer.createTexture(&image);
    defer renderer.destroyTexture(&sheet);

    var mask = try input_mask.SheetMask.init(init.gpa, image, .{
        .frame_w = funny_bird.sheet.frame_size,
        .frame_h = funny_bird.sheet.frame_size,
        .columns = funny_bird.sheet.columns,
        .rows = funny_bird.sheet.rows,
    });
    defer mask.deinit();
    const mask_key: ?u64 = null; // see applyInputMaskOnChange

    const monitors = try monitor.list(init.gpa, &window);
    defer init.gpa.free(monitors);

    const world = funny_bird.bird.World{
        .monitors = monitors,
        .window_w = @floatFromInt(window.width),
        .window_h = @floatFromInt(window.height),
    };

    const ts = std.Io.Clock.now(.awake, init.io);
    const randSeed: u64 = @intCast(std.Io.Timestamp.toMilliseconds(ts));
    const bird = funny_bird.bird.Bird.init(world, monitor.currentIndex(&window, monitors), randSeed);
    window.setPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    const last_time = utils.monotonicSeconds(init);
    const window_rect: graphics.Rectangle = .{
        .x = 0,
        .y = 0,
        .width = @floatFromInt(window.width),
        .height = @floatFromInt(window.height),
    };

    const applied_scale = window.displayScale();
    var ctx = app.App{
        .window = &window,
        .mask = &mask,
        .renderer = &renderer,
        .init = init,
        .last_time = last_time,
        .bird = bird,
        .world = world,
        .sheet = sheet,
        .destination_rect = window_rect,
        .mask_key = mask_key,
        .applied_scale = applied_scale,
        .target_fps = target_fps,
    };

    while (!window.shouldClose()) {
        ctx.tick();
    }
}
