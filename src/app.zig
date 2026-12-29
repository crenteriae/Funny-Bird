const std = @import("std");
const backend = @import("backend/root.zig");
const graphics = @import("graphics.zig");
const input_mask = @import("input_mask.zig");
const funny_bird = @import("funny_bird");
const utils = @import("utils.zig");

pub const App = struct {
    window: *backend.Window,
    mask: *input_mask.SheetMask,
    renderer: *backend.Renderer,
    init: std.process.Init,
    last_time: f64,
    bird: funny_bird.bird.Bird,
    world: funny_bird.bird.World,
    sheet: backend.Texture,
    destination_rect: graphics.Rectangle,
    mask_key: ?u64,
    target_fps: f64,
    applied_scale: f32,

    pub fn tick(self: *App) void {
        const init = self.init;
        const renderer = self.renderer;
        const window = self.window;

        const now = utils.monotonicSeconds(init);
        const dt: f32 = @floatCast(now - self.last_time);
        self.last_time = now;

        window.pollEvents();
        if (window.shouldClose()) return;

        if (window.displayScale() != self.applied_scale) {
            const target = utils.scaledSize(window.displayScale(), funny_bird.sheet.frame_size);
            const actual = window.setSize(target.w, target.h);

            self.world.window_w = @floatFromInt(actual.w);
            self.world.window_h = @floatFromInt(actual.h);
            self.destination_rect.width = @floatFromInt(actual.w);
            self.destination_rect.height = @floatFromInt(actual.h);
            self.mask_key = null;
            self.applied_scale = window.displayScale();
        }

        const input = buildInput(window, dt);
        self.bird.update(input, self.world);

        window.setPosition(@intFromFloat(self.bird.pos.x), @intFromFloat(self.bird.pos.y));
        const fr = funny_bird.sheet.frameRect(self.bird.anim.currentFrame());
        const flip_x = self.bird.facing == .right;
        const src: graphics.Rectangle = .{ .x = fr.x, .y = fr.y, .width = fr.w, .height = fr.h };

        applyInputMaskOnChange(self.init, window, self.bird.anim.currentFrame(), flip_x, self.mask, &self.mask_key);

        renderer.clear(graphics.Color.blank);
        renderer.drawSprite(self.sheet, src, self.destination_rect, flip_x);
        renderer.endFrame();

        const elapsed = utils.monotonicSeconds(init) - now;
        const target = 1.0 / self.target_fps;
        if (elapsed < target) {
            const sleep_ns: u64 = @intFromFloat((target - elapsed) * std.time.ns_per_s);
            std.Io.sleep(init.io, .{ .nanoseconds = sleep_ns }, .awake) catch {};
        }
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
        mask.appendFrameRects(init.gpa, &rects, anim_frame, flip_x, window.width, window.height) catch {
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
};
