pub const Rectangle = extern struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
};

pub const InputRect = struct {
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
};

pub const Vector2 = extern struct {
    x: f32,
    y: f32,

    pub const zero: Vector2 = .{ .x = 0, .y = 0 };
};

pub const Color = extern struct {
    r: u8,
    g: u8,
    b: u8,
    a: u8,

    pub const white: Color = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
    pub const blank: Color = .{ .r = 0, .g = 0, .b = 0, .a = 0 };
};
