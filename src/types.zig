pub const Vec2 = struct { x: f32 = 0, y: f32 = 0 };
pub const Rect = struct { x: f32, y: f32, w: f32, h: f32 };

pub const State = enum { idle, walking, flying, sitting, sleeping, dragged, falling };
pub const Facing = enum {
    left,
    right,
    pub fn sign(self: Facing) f32 {
        return if (self == .right) 1 else -1;
    }
};

pub const Input = struct {
    mouse: Vec2,
    mouse_down: bool,
    mouse_pressed: bool,
    mouse_released: bool,
    dt: f32,
};

pub const World = struct {
    bounds: Rect,
    ground_y: f32,
    window_w: f32,
    window_h: f32,

    pub fn rightEdge(self: World) f32 {
        return self.bounds.x + self.bounds.w;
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
