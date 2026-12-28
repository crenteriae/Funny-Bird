const std = @import("std");
const raylib = @import("raylib");

const assert = std.debug.assert;

pub const Rect = struct {
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
};

pub const Layout = struct {
    frame_w: u32,
    frame_h: u32,
    columns: u32,
    rows: u32,
};

// for every pixel we only care for is it visible (alpha > 0) or not. therefore we
// just need to store a simple bit flagging each pixel's visibility
pub const SheetMask = struct {
    allocator: std.mem.Allocator,
    width: usize,
    height: usize,
    alpha: std.bit_set.Dynamic,
    layout: Layout,

    pub fn init(
        allocator: std.mem.Allocator,
        image: raylib.Image,
        layout: Layout,
    ) !SheetMask {
        assert(layout.frame_w > 0 and layout.frame_h > 0);
        assert(layout.columns > 0 and layout.rows > 0);

        if (image.width < layout.columns * layout.frame_w or
            image.height < layout.rows * layout.frame_h)
        {
            return error.InvalidSheetDimensions;
        }
        // pixel data retrieval not supported for compressed image formats
        // https://github.com/raysan5/raylib/blob/1c13640a68b27d78cf215235d8da779eea9d6715/src/rtextures.c#L3073
        if (@backingInt(image.format) >= @backingInt(raylib.PixelFormat.compressed_dxt1_rgb)) {
            return error.UnsupportedImageFormat;
        }

        const pixels = try raylib.loadImageColors(image);
        defer raylib.unloadImageColors(pixels);

        const w: usize = @intCast(image.width);
        const h: usize = @intCast(image.height);
        const pixel_count = w * h;

        var alpha = try std.bit_set.Dynamic.initEmpty(allocator, pixel_count);
        for (pixels, 0..) |pixel, index| {
            if (pixel.a != 0) alpha.set(index);
        }

        return .{
            .allocator = allocator,
            .width = w,
            .height = h,
            .alpha = alpha,
            .layout = layout,
        };
    }

    pub fn deinit(self: *SheetMask) void {
        self.alpha.deinit(self.allocator);
    }

    // x and y are relative to the frame top left corner
    pub fn isFramePixelVisible(self: *const SheetMask, frame: u32, x: usize, y: usize, flip_x: bool) bool {
        const layout = self.layout;
        assert(frame < layout.columns * layout.rows);
        assert(x < layout.frame_w);
        assert(y < layout.frame_h);

        const frame_x: usize = (frame % layout.columns) * layout.frame_w;
        const frame_y: usize = (frame / layout.columns) * layout.frame_h;
        const source_x = if (flip_x) layout.frame_w - 1 - x else x;

        return self.isVisible(frame_x + source_x, frame_y + y);
    }

    pub fn isVisible(self: *const SheetMask, x: usize, y: usize) bool {
        assert(x < self.width and y < self.height);
        return self.alpha.isSet(y * self.width + x);
    }

    pub fn appendFrameRects(
        self: *const SheetMask,
        allocator: std.mem.Allocator,
        output: *std.ArrayList(Rect),
        frame: u32,
        flip_x: bool,
        window_w: u32,
        window_h: u32,
    ) !void {
        const frame_w = self.layout.frame_w;
        const frame_h = self.layout.frame_h;
        assert(window_w > 0);
        assert(window_h > 0);

        var y: u32 = 0;
        while (y < frame_h) : (y += 1) {
            var x: u32 = 0;
            while (x < frame_w) {
                if (!self.isFramePixelVisible(frame, x, y, flip_x)) {
                    x += 1;
                    continue;
                }

                const run_start = x;
                while (x < frame_w and
                    self.isFramePixelVisible(frame, x, y, flip_x)) : (x += 1)
                {}

                try output.append(allocator, .{
                    .left = scaleFloor(run_start, window_w, frame_w),
                    .top = scaleFloor(y, window_h, frame_h),
                    .right = scaleCeil(x, window_w, frame_w),
                    .bottom = scaleCeil(y + 1, window_h, frame_h),
                });
            }
        }
    }
};

fn scaleFloor(coordinate: u32, window_extent: u32, frame_extent: u32) i32 {
    return @intCast(@divFloor(coordinate * window_extent, frame_extent));
}

fn scaleCeil(coordinate: u32, window_extent: u32, frame_extent: u32) i32 {
    return @intCast(@divFloor(
        coordinate * window_extent + frame_extent - 1,
        frame_extent,
    ));
}
