const graphics = @import("graphics.zig");

const Vec2 = graphics.Vec2;

pub const Events = struct {
    mouse: Vec2 = .{},
    window_pos: Vec2 = .{},
    mouse_down: bool = false,
    mouse_pressed: bool = false,
    mouse_released: bool = false,
    dt: f32,
};

pub const View = struct {
    pos: Vec2,
    frame: u32,
    flip_x: bool,
};
