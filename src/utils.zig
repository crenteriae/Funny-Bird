const std = @import("std");

pub fn monotonicSeconds(init: std.process.Init) f64 {
    const ns = std.Io.Clock.now(.awake, init.io).toNanoseconds();
    return @as(f64, @floatFromInt(ns)) / std.time.ns_per_s;
}

pub fn scaledSize(scale: f32, frame_size: u32) struct { w: u32, h: u32 } {
    const fac = @max(1, @as(i32, @round(6.0 * scale)));
    const px: u32 = @intCast(fac * frame_size);
    return .{ .w = px, .h = px };
}
