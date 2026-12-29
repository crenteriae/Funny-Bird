const std = @import("std");
const img = @import("image.zig");
const sdl_backend = @import("sdl_backend.zig");

pub const Backend = sdl_backend.Backend;
pub const types = @import("types.zig");
pub const graphics = @import("graphics.zig");
pub const Image = img.Image;

pub fn create(
    allocator: std.mem.Allocator,
    process_init: std.process.Init,
    png_bytes: []const u8,
    window_w: u32,
    window_h: u32,
    window_name: [:0]const u8,
    frame_size: u32,
    columns: u32,
    rows: u32,
) !Backend {
    return Backend.init(allocator, process_init, png_bytes, window_w, window_h, window_name, frame_size, columns, rows);
}
