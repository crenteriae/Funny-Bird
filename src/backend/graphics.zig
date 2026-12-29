pub const Vec2 = struct {
    x: f32 = 0,
    y: f32 = 0,
};

pub const Vector2 = Vec2;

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

pub const Rectangle = Rect;

pub const InputRect = struct {
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
};

pub const Color = extern struct {
    r: u8,
    g: u8,
    b: u8,
    a: u8,

    pub const white: Color = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
    pub const blank: Color = .{ .r = 0, .g = 0, .b = 0, .a = 0 };
};
