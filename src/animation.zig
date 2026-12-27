pub const Definition = struct {
    frames: []const u32,
    frame_seconds: f32 = 0.15,
    looping: bool = true,
};

pub const Animation = struct {
    def: *const Definition,
    elapsed: f32 = 0,
    index: u32 = 0,
    finished: bool = false,

    pub fn init(def: *const Definition) Animation {
        return .{ .def = def };
    }

    pub fn update(self: *Animation, dt: f32) void {
        if (self.finished) return;

        self.elapsed += dt;
        while (self.elapsed >= self.def.frame_seconds) {
            self.elapsed -= self.def.frame_seconds;
            if (self.index + 1 < self.def.frames.len) {
                self.index += 1;
            } else if (self.def.looping) {
                self.index = 0;
            } else {
                self.finished = true;
                self.elapsed = 0;
                break;
            }
        }
    }

    pub fn currentFrame(self: *const Animation) u32 {
        return self.def.frames[self.index];
    }
};
