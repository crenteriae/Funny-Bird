const std = @import("std");

const funny_bird = @import("funny_bird");
const backend = @import("backend/root.zig");
const graphics = @import("graphics.zig");
const monitor = @import("monitor.zig");
const input_mask = @import("input_mask.zig");

const w = 96;
const h = 96;
const name = "Funny Bird";
const target_fps = 60.0;

pub fn main(init: std.process.Init) !void {
    var window = try backend.Window.init(.{
        .width = w,
        .height = h,
        .title = name,
        .identifier = name,
        .app_version = "0.0.0",
    });
    defer window.deinit();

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
    var mask_key: ?u64 = null; // see applyInputMaskOnChange

    const monitors = try monitor.list(init.gpa, &window);
    defer init.gpa.free(monitors);

    const world = funny_bird.bird.World{
        .monitors = monitors,
        .window_w = @as(f32, w),
        .window_h = @as(f32, h),
    };

    const ts = std.Io.Clock.now(.awake, init.io);
    const randSeed: u64 = @intCast(std.Io.Timestamp.toMilliseconds(ts));
    var bird = funny_bird.bird.Bird.init(world, monitor.currentIndex(&window, monitors), randSeed);
    window.setPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    var last_time = monotonicSeconds(init);
    const window_rect: graphics.Rectangle = .{ .x = 0, .y = 0, .width = w, .height = h };

    while (!window.shouldClose()) {
        tick(init, &last_time, &window, &renderer, &bird, world, sheet, window_rect, &mask, &mask_key);
    }
}

fn tick(
    init: std.process.Init,
    last_time: *f64,
    window: *backend.Window,
    renderer: *backend.Renderer,
    bird: *funny_bird.bird.Bird,
    world: funny_bird.bird.World,
    sheet: backend.Texture,
    destination_rect: graphics.Rectangle,
    mask: *const input_mask.SheetMask,
    mask_key: *?u64,
) void {
    const now = monotonicSeconds(init);
    const dt: f32 = @floatCast(now - last_time.*);
    last_time.* = now;

    window.pollEvents();
    if (window.shouldClose()) return;

    const input = buildInput(window, dt);

    bird.update(input, world);
    window.setPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    const fr = funny_bird.sheet.frameRect(bird.anim.currentFrame());
    const flip_x = bird.facing == .right;
    const src: graphics.Rectangle = .{ .x = fr.x, .y = fr.y, .width = fr.w, .height = fr.h };

    applyInputMaskOnChange(init, window, bird.anim.currentFrame(), flip_x, mask, mask_key);

    renderer.clear(graphics.Color.blank);
    renderer.drawSprite(sheet, src, destination_rect, flip_x);
    renderer.endFrame();

    const elapsed = monotonicSeconds(init) - now;
    const target = 1.0 / target_fps;
    if (elapsed < target) {
        const sleep_ns: u64 = @intFromFloat((target - elapsed) * std.time.ns_per_s);
        std.Io.sleep(init.io, .{ .nanoseconds = sleep_ns }, .awake) catch {};
    }
}

fn monotonicSeconds(init: std.process.Init) f64 {
    const ns = std.Io.Clock.now(.awake, init.io).toNanoseconds();
    return @as(f64, @floatFromInt(ns)) / std.time.ns_per_s;
}

fn buildInput(window: *const backend.Window, dt: f32) funny_bird.bird.Input {
    const mouse = window.mouse();
    return .{
        .mouse = .{ .x = mouse.cursor.x, .y = mouse.cursor.y },
        .window_pos = .{ .x = mouse.window_position.x, .y = mouse.window_position.y },
        .mouse_down = mouse.down,
        .mouse_pressed = mouse.pressed,
        .mouse_released = mouse.released,
        .dt = dt,
    };
}

fn applyInputMaskOnChange(
    init: std.process.Init,
    window: *backend.Window,
    anim_frame: u32,
    flip_x: bool,
    mask: *const input_mask.SheetMask,
    last_key: *?u64,
) void {
    // packs both the frame and the bool value into a 64 bit integer
    // i just really didn't want to do another struct
    const key = (@as(u64, anim_frame) << 1) | @intFromBool(flip_x);
    if (last_key.* == key) return;

    var rects: std.ArrayList(input_mask.Rect) = .empty;
    defer rects.deinit(init.gpa);
    mask.appendFrameRects(init.gpa, &rects, anim_frame, flip_x, w, h) catch {
        window.clearInputRegion();
        last_key.* = key;
        return;
    };

    if (rects.items.len == 0) { // fully transparent frame
        window.clearInputRegion();
    } else {
        window.setInputRegion(init.gpa, rects.items);
    }
    last_key.* = key;
}
