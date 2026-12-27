pub const columns = 4;
pub const rows = 4;
pub const frame_size = 16;

pub const FrameRect = struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,
};

pub fn frameRect(index: u32) FrameRect {
    const col = index % columns;
    const row = index / columns;
    return .{
        .x = @floatFromInt(col * frame_size),
        .y = @floatFromInt(row * frame_size),
        .w = frame_size,
        .h = frame_size,
    };
}
