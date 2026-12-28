const animation = @import("animation.zig");
const std = @import("std");
const t = @import("types.zig");
const states = @import("states.zig");
const animations = @import("animations.zig");
const cfg = @import("config.zig");

pub const Vec2 = t.Vec2;
pub const Rect = t.Rect;
pub const Facing = t.Facing;
pub const Input = t.Input;
pub const World = t.World;
pub const State = t.State;

pub const Bird = struct {
    state: State = .idle,
    pos: Vec2,
    vel: Vec2 = .{},
    facing: Facing = .right,
    anim: animation.Animation,

    timer: f32 = 0,

    drag_offset: Vec2 = .{},
    drag_moved: bool = false,

    rng: std.Random.DefaultPrng,

    pub fn init(world: World, monitor_index: usize, seed: u64) Bird {
        const mon = world.monitors[monitor_index];
        var b = Bird{
            .pos = .{
                .x = mon.x + (mon.w - world.window_w) / 2.0,
                .y = mon.bottom() - world.window_h,
            },
            .anim = undefined,
            .rng = std.Random.DefaultPrng.init(seed),
        };
        b.enter(.idle);
        return b;
    }

    pub fn update(self: *Bird, input: Input, world: World) void {
        if (input.mouse_pressed and self.state != .dragged) self.beginDrag(input.mouse);

        const snapshot = t.Snapshot{
            .state = self.state,
            .pos = self.pos,
            .vel = self.vel,
            .facing = self.facing,
            .timer = self.timer,
            .drag_offset = self.drag_offset,
            .drag_moved = self.drag_moved,
            .anim_finished = self.anim.finished,
        };

        const res = states.run(snapshot, input, world, self.rng.random());

        self.pos = res.pos;
        self.vel = res.vel;
        self.facing = res.facing;
        self.timer = res.timer;
        self.drag_moved = res.drag_moved;

        if (res.transition) |next| self.enter(next);

        self.clampToWorld(world);
        self.anim.update(input.dt);
    }

    fn enter(self: *Bird, s: State) void {
        self.state = s;
        self.timer = 0;
        self.vel = .{};

        switch (s) {
            .idle => {
                self.play(&animations.idle_animation);
                self.timer = self.rand(cfg.idle_min, cfg.idle_max);
            },
            .walking => {
                self.play(&animations.walking_animation);
                self.vel.x = self.facing.sign() * cfg.walk_speed;
                self.timer = self.rand(cfg.walk_min, cfg.walk_max);
            },
            .flying => {
                self.play(&animations.flying_animation);
                self.vel.x = self.facing.sign() * cfg.fly_speed;
                self.timer = self.rand(cfg.fly_min, cfg.fly_max);
            },
            .sitting => self.play(&animations.sitting_animation),
            .sleeping => {
                self.play(&animations.sleeping_animation);
                self.timer = self.rand(cfg.sleep_min, cfg.sleep_max);
            },
            .dragged => {
                self.play(&animations.flying_animation);
            },
            .falling => {},
        }
    }

    fn beginDrag(self: *Bird, mouse: Vec2) void {
        self.drag_offset = .{ .x = mouse.x - self.pos.x, .y = mouse.y - self.pos.y };
        self.drag_moved = false;
        self.enter(.dragged);
    }

    fn play(self: *Bird, def: *const animation.Definition) void {
        self.anim = animation.Animation.init(def);
    }

    fn rand(self: *Bird, lo: f32, hi: f32) f32 {
        return lo + (hi - lo) * self.rng.random().float(f32);
    }

    fn clampToWorld(self: *Bird, world: World) void {
        const outer = world.outerBounds();
        const right = outer.right() - world.window_w;
        self.pos.x = std.math.clamp(self.pos.x, outer.x, right);

        const mon = world.monitors[world.monitorAt(self.pos)];
        self.pos.y = std.math.clamp(self.pos.y, mon.y, mon.bottom() - world.window_h);
    }
};
