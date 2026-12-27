const std = @import("std");
const Io = std.Io;

const funny_bird = @import("funny_bird");
const raylib = @import("raylib");
const monitor = @import("monitor.zig");
const cursor = @import("cursor.zig");

const w = 96;
const h = 96;
const name = "Funny Bird";
const target_fps = 60.0;

pub fn main(init: std.process.Init) !void {
    raylibInit();
    defer raylib.closeWindow();
    defer cursor.deinit();

    const sheet_bytes = @embedFile("assets/spritesheet_house finch.png");
    const image = try raylib.loadImageFromMemory(".png", sheet_bytes);
    defer raylib.unloadImage(image);

    const sheet = try raylib.loadTextureFromImage(image);
    defer raylib.unloadTexture(sheet);
    raylib.setTextureFilter(sheet, .point);

    const ts = std.Io.Clock.now(.awake, init.io);
    const seed: u64 = @intCast(std.Io.Timestamp.toMilliseconds(ts));

    const mon = monitor.Monitor.hyprlandFocused(init) orelse monitor.Monitor.current();
    var bird = funny_bird.bird.Bird.init(mon.bottomCenter(@as(f32, w), @as(f32, h)), seed);
    const world = mon.world(@as(f32, w), @as(f32, h));
    var last_time = raylib.getTime();
    const window_rect = raylib.Rectangle.init(0, 0, w, h);

    while (!raylib.windowShouldClose()) {
        tick(init, &last_time, &bird, world, sheet, window_rect);
    }
}

fn tick(
    init: std.process.Init,
    last_time: *f64,
    bird: *funny_bird.bird.Bird,
    world: funny_bird.bird.World,
    sheet: raylib.Texture,
    destination_rect: raylib.Rectangle,
) void {
    const now = raylib.getTime();
    const dt: f32 = @floatCast(now - last_time.*);
    last_time.* = now;

    const input = buildInput(dt);

    bird.update(input, world);
    raylib.setWindowPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    const fr = funny_bird.sheet.frameRect(bird.anim.currentFrame());
    var src = raylib.Rectangle.init(fr.x, fr.y, fr.w, fr.h);
    if (bird.facing == .right) src.width = -src.width;

    raylib.beginDrawing();
    raylib.clearBackground(raylib.Color.blank);
    raylib.drawTexturePro(
        sheet,
        src,
        destination_rect,
        raylib.Vector2.zero(),
        0,
        raylib.Color.white,
    );
    raylib.endDrawing();

    // custom frame control
    raylib.swapScreenBuffer();
    raylib.pollInputEvents();

    const elapsed = raylib.getTime() - now;
    const target = 1.0 / target_fps;
    if (elapsed < target) {
        const sleep_ns: u64 = @intFromFloat((target - elapsed) * std.time.ns_per_s);
        std.Io.sleep(init.io, .{ .nanoseconds = sleep_ns }, .awake) catch {};
    }
}

fn raylibInit() void {
    raylib.setConfigFlags(.{
        .window_transparent = true,
        .window_undecorated = true,
        .window_topmost = true,
    });
    raylib.initWindow(w, h, name);
}

fn buildInput(dt: f32) funny_bird.bird.Input {
    return .{
        .mouse = cursor.globalMousePosition(),
        .mouse_down = raylib.isMouseButtonDown(.left),
        .mouse_pressed = raylib.isMouseButtonPressed(.left),
        .mouse_released = raylib.isMouseButtonReleased(.left),
        .dt = dt,
    };
}
