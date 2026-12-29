const std = @import("std");
const backend = @import("backend/root.zig");
const graphics = backend.graphics;
const funny_bird = @import("funny_bird");
const utils = @import("utils.zig");

const target_fps = 60.0;

pub const App = struct {
    init: std.process.Init,
    last_time: f64,
    bird: funny_bird.bird.Bird,
    world: funny_bird.bird.World,
    destination_rect: graphics.Rectangle,
    applied_scale: f32,
    backend: *backend.Backend,

    pub fn tick(self: *App) void {
        const init = self.init;
        const now = utils.monotonicSeconds(init);
        const dt: f32 = @floatCast(now - self.last_time);
        self.last_time = now;

        const events = self.backend.poll(dt) catch return;
        if (self.backend.shouldClose()) return;

        if (self.backend.displayScale() != self.applied_scale) {
            const target = utils.scaledSize(self.backend.displayScale(), funny_bird.sheet.frame_size);
            const actual = self.backend.setSize(target.w, target.h);
            self.destination_rect.w = @floatFromInt(actual.w);
            self.destination_rect.h = @floatFromInt(actual.h);
            self.world.window_w = @floatFromInt(actual.w);
            self.world.window_h = @floatFromInt(actual.h);
            self.applied_scale = self.backend.displayScale();
        }

        const input: funny_bird.bird.Input = .{
            .mouse = .{ .x = events.mouse.x, .y = events.mouse.y },
            .window_pos = .{ .x = events.window_pos.x, .y = events.window_pos.y },
            .mouse_down = events.mouse_down,
            .mouse_pressed = events.mouse_pressed,
            .mouse_released = events.mouse_released,
            .dt = events.dt,
        };
        self.bird.update(input, self.world);

        const view: backend.types.View = .{
            .pos = .{ .x = self.bird.pos.x, .y = self.bird.pos.y },
            .frame = self.bird.anim.currentFrame(),
            .flip_x = self.bird.facing == .right,
        };

        self.backend.present(view) catch |err| {
            std.log.warn("present failed: {s}", .{@errorName(err)});
        };

        const elapsed = utils.monotonicSeconds(init) - now;
        const target = 1.0 / target_fps;
        if (elapsed < target) {
            const sleep_ns: u64 = @intFromFloat((target - elapsed) * std.time.ns_per_s);
            std.Io.sleep(init.io, .{ .nanoseconds = sleep_ns }, .awake) catch {};
        }
    }
};
