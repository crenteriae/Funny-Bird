const std = @import("std");

const funny_bird = @import("funny_bird");
const raylib = @import("raylib");
const monitor = @import("monitor.zig");
const platform = @import("platform.zig");
const input_mask = @import("input_mask.zig");

const w = 96;
const h = 96;
const name = "Funny Bird";
const target_fps = 60.0;

pub fn main(init: std.process.Init) !void {
    try platform.init(init, w, h, name);
    defer platform.deinit();

    const sheet_bytes = @embedFile("assets/spritesheet_house finch.png");
    const image = try raylib.loadImageFromMemory(".png", sheet_bytes);
    defer raylib.unloadImage(image);

    const sheet = try raylib.loadTextureFromImage(image);
    defer raylib.unloadTexture(sheet);
    raylib.setTextureFilter(sheet, .point);

    var mask = try input_mask.SheetMask.init(init.gpa, image, .{
        .frame_w = funny_bird.sheet.frame_size,
        .frame_h = funny_bird.sheet.frame_size,
        .columns = funny_bird.sheet.columns,
        .rows = funny_bird.sheet.rows,
    });
    defer mask.deinit();
    var mask_key: ?u64 = null; // see applyInputMaskOnChange

    const monitors = try monitor.init(init.gpa, init);
    defer init.gpa.free(monitors);

    const world = funny_bird.bird.World{
        .monitors = monitors,
        .window_w = @as(f32, w),
        .window_h = @as(f32, h),
    };

    const ts = std.Io.Clock.now(.awake, init.io);
    const randSeed: u64 = @intCast(std.Io.Timestamp.toMilliseconds(ts));
    var bird = funny_bird.bird.Bird.init(world, monitor.currentIndex(monitors), randSeed);
    raylib.setWindowPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    var last_time = raylib.getTime();
    const window_rect = raylib.Rectangle.init(0, 0, w, h);

    while (!raylib.windowShouldClose()) {
        tick(init, &last_time, &bird, world, sheet, window_rect, &mask, &mask_key);
    }
}

fn tick(
    init: std.process.Init,
    last_time: *f64,
    bird: *funny_bird.bird.Bird,
    world: funny_bird.bird.World,
    sheet: raylib.Texture,
    destination_rect: raylib.Rectangle,
    mask: *const input_mask.SheetMask,
    mask_key: *?u64,
) void {
    const now = raylib.getTime();
    const dt: f32 = @floatCast(now - last_time.*);
    last_time.* = now;

    const input = buildInput(dt);

    bird.update(input, world);
    raylib.setWindowPosition(@intFromFloat(bird.pos.x), @intFromFloat(bird.pos.y));
    const fr = funny_bird.sheet.frameRect(bird.anim.currentFrame());
    const flip_x = bird.facing == .right;
    var src = raylib.Rectangle.init(fr.x, fr.y, fr.w, fr.h);
    if (flip_x) src.width = -src.width;

    applyInputMaskOnChange(init, bird.anim.currentFrame(), flip_x, mask, mask_key);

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

fn buildInput(dt: f32) funny_bird.bird.Input {
    return .{
        .mouse = platform.globalMousePosition(),
        .mouse_down = raylib.isMouseButtonDown(.left),
        .mouse_pressed = raylib.isMouseButtonPressed(.left),
        .mouse_released = raylib.isMouseButtonReleased(.left),
        .dt = dt,
    };
}

fn applyInputMaskOnChange(
    init: std.process.Init,
    anim_frame: u32,
    flip_x: bool,
    mask: *const input_mask.SheetMask,
    last_key: *?u64,
) void {
    // packs both the frame and the bool value into a 64 bit integer
    // i just really didn't want to do another struct
    const key = (@as(u64, anim_frame) << 1) | @intFromBool(flip_x);
    if (last_key.* == key) return;

    platform.applyInputMask(
        init.gpa,
        mask,
        anim_frame,
        flip_x,
        w,
        h,
    );
    last_key.* = key;
}
