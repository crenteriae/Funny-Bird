const std = @import("std");
const c = @import("c");

pub const Image = struct {
    width: u32,
    height: u32,
    pixels: []u8,

    pub fn deinit(self: *Image, allocator: std.mem.Allocator) void {
        allocator.free(self.pixels);
        self.* = undefined;
    }
};

pub fn decodePng(allocator: std.mem.Allocator, bytes: []const u8) error{ DecodeFailed, OutOfMemory }!Image {
    var width: u32 = 0;
    var height: u32 = 0;
    var raw: ?[*]u8 = null;
    if (c.fb_decode_png(bytes.ptr, bytes.len, &width, &height, &raw) != 0) {
        return error.DecodeFailed;
    }
    const src = raw orelse return error.DecodeFailed;
    defer c.fb_free_png_pixels(src);

    const pixel_count = @as(usize, width) * @as(usize, height);
    const pixels = try allocator.alloc(u8, pixel_count * 4);
    errdefer allocator.free(pixels);
    @memcpy(pixels, src[0 .. pixel_count * 4]);

    return .{
        .width = width,
        .height = height,
        .pixels = pixels,
    };
}
