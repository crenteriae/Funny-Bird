const std = @import("std");

pub const Vec2 = struct { x: f32 = 0, y: f32 = 0 };
pub const Rect = struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,

    pub fn right(self: Rect) f32 {
        return self.x + self.w;
    }

    pub fn bottom(self: Rect) f32 {
        return self.y + self.h;
    }

    pub fn center(self: Rect) Vec2 {
        return .{ .x = self.x + self.w / 2, .y = self.y + self.h / 2 };
    }

    pub fn contains(self: Rect, p: Vec2) bool {
        return p.x >= self.x and p.x < self.right() and
            p.y >= self.y and p.y < self.bottom();
    }
};

pub const State = enum { idle, walking, flying, sitting, sleeping, dragged, falling };
pub const Facing = enum {
    left,
    right,
    pub fn sign(self: Facing) f32 {
        return if (self == .right) 1 else -1;
    }
};

pub const Input = struct {
    mouse: Vec2, // cursor position relative to the native window
    window_pos: Vec2, // current native window origin, which may lag the requested position
    mouse_down: bool,
    mouse_pressed: bool,
    mouse_released: bool,
    dt: f32,
};

pub const World = struct {
    monitors: []const Rect,
    window_w: f32,
    window_h: f32,

    pub fn outerBounds(self: World) Rect {
        std.debug.assert(self.monitors.len > 0);
        var r = self.monitors[0];
        for (self.monitors[1..]) |m| {
            const min_x = @min(r.x, m.x);
            const min_y = @min(r.y, m.y);
            const max_x = @max(r.right(), m.right());
            const max_y = @max(r.bottom(), m.bottom());
            r = .{ .x = min_x, .y = min_y, .w = max_x - min_x, .h = max_y - min_y };
        }
        return r;
    }

    pub fn monitorAt(self: World, pos: Vec2) usize {
        const c = self.windowCenter(pos);
        for (self.monitors, 0..) |m, i| {
            if (m.contains(c)) return i;
        }

        // potentially the window center may not actually be within any monitor's bounds
        // this could be the case for dead zones in multi monitor setups, for instance
        // the code thus will simply assign the closest monitor from the center
        var best: usize = 0;
        var best_d = std.math.floatMax(f32);
        for (self.monitors, 0..) |m, i| {
            const mc = m.center();
            const dx = c.x - mc.x;
            const dy = c.y - mc.y;
            const d = dx * dx + dy * dy;
            if (d < best_d) {
                best_d = d;
                best = i;
            }
        }
        return best;
    }

    pub fn groundFor(self: World, pos: Vec2) f32 {
        return self.monitors[self.monitorAt(pos)].bottom() - self.window_h;
    }

    fn windowCenter(self: World, pos: Vec2) Vec2 {
        return .{ .x = pos.x + self.window_w / 2, .y = pos.y + self.window_h / 2 };
    }
};

pub const Snapshot = struct {
    state: State,
    pos: Vec2,
    vel: Vec2,
    facing: Facing,
    timer: f32,
    drag_offset: Vec2,
    drag_moved: bool,
    anim_finished: bool,
};

pub const Result = struct {
    pos: Vec2,
    vel: Vec2,
    facing: Facing,
    timer: f32,
    drag_moved: bool,
    transition: ?State = null,
};
