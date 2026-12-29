const std = @import("std");
const sdl = @import("sdl.zig");
const img = @import("image.zig");
const utils = @import("../utils.zig");
const types = @import("types.zig");
const input_mask = @import("../input_mask.zig");
const graphics = @import("graphics.zig");

const Rect = graphics.Rect;
const Events = types.Events;

pub const Backend = struct {
    allocator: std.mem.Allocator,
    process_init: std.process.Init,
    window: sdl.Window,
    renderer: sdl.Renderer,
    sheet: sdl.Texture,
    monitors: []Rect,
    frame_size: u32,
    columns: u32,
    rows: u32,

    mask: input_mask.SheetMask,
    mask_key: ?u64 = null,
    image: img.Image,

    pub fn init(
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
        const image = try img.decodePng(allocator, png_bytes);
        var w = sdl.Window.init(.{
            .app_version = "0.0.0",
            .width = window_w,
            .height = window_h,
            .identifier = window_name,
            .title = window_name,
        }) catch return error.WindowInitFailed;

        const initial_win_size = utils.scaledSize(w.displayScale(), frame_size);
        _ = w.setSize(initial_win_size.w, initial_win_size.h);

        var renderer = sdl.Renderer.init(&w) catch return error.RendererInitFailed;

        const sheet = try renderer.createTexture(&image);

        const mask = try input_mask.SheetMask.init(allocator, image, .{
            .frame_w = frame_size,
            .frame_h = frame_size,
            .columns = columns,
            .rows = rows,
        });
        const mask_key: ?u64 = null; // see applyInputMaskOnChange
        const monitors = try listMonitors(allocator, &w);

        const b: Backend = .{
            .allocator = allocator,
            .process_init = process_init,
            .window = w,
            .renderer = renderer,
            .sheet = sheet,
            .monitors = monitors,
            .mask = mask,
            .mask_key = mask_key,
            .image = image,
            .frame_size = frame_size,
            .columns = columns,
            .rows = rows,
        };
        return b;
    }

    pub fn deinit(self: *Backend) void {
        self.allocator.free(self.monitors);
        self.mask.deinit();
        self.renderer.destroyTexture(&self.sheet);
        self.image.deinit(self.allocator);
        self.renderer.deinit();
        self.window.deinit();
    }

    pub fn monitorRects(self: *const Backend) []const Rect {
        return self.monitors;
    }

    pub fn frameRect(self: *const Backend, index: u32) graphics.Rectangle {
        const col = index % self.columns;
        const row = index / self.columns;
        return .{
            .x = @floatFromInt(col * self.frame_size),
            .y = @floatFromInt(row * self.frame_size),
            .w = @floatFromInt(self.frame_size),
            .h = @floatFromInt(self.frame_size),
        };
    }

    // just queries wherever SDL decided to place the monitor
    pub fn initialMonitor(self: *const Backend) usize {
        return self.window.currentMonitor();
    }

    pub fn windowWidth(self: *const Backend) u32 {
        return self.window.width;
    }

    pub fn windowHeight(self: *const Backend) u32 {
        return self.window.height;
    }

    pub fn setWindowPosition(self: *Backend, x: i32, y: i32) void {
        self.window.setPosition(x, y);
    }

    pub fn shouldClose(self: *Backend) bool {
        return self.window.shouldClose();
    }

    pub fn displayScale(self: *const Backend) f32 {
        return self.window.displayScale();
    }

    pub fn setSize(self: *Backend, w: u32, h: u32) @TypeOf(self.window.setSize(w, h)) {
        self.mask_key = null;
        return self.window.setSize(w, h);
    }

    pub fn poll(self: *Backend, dt: f32) !Events {
        self.window.pollEvents();
        const mouse = self.window.mouse();
        const pos = self.window.position();

        return .{
            .mouse = .{ .x = pos.x + mouse.cursor.x, .y = pos.y + mouse.cursor.y },
            .window_pos = .{ .x = pos.x, .y = pos.y },
            .mouse_down = mouse.down,
            .mouse_pressed = mouse.pressed,
            .mouse_released = mouse.released,
            .dt = dt,
        };
    }

    pub fn present(self: *Backend, view: types.View) !void {
        const window_w = self.windowWidth();
        const window_h = self.windowHeight();
        self.window.setPosition(@intFromFloat(view.pos.x), @intFromFloat(view.pos.y));
        self.applyInputMaskOnChange(view.frame, view.flip_x, window_w, window_h);

        const fr = self.frameRect(view.frame);
        const src = graphics.Rectangle{
            .x = fr.x,
            .y = fr.y,
            .w = fr.w,
            .h = fr.h,
        };

        self.renderer.clear(graphics.Color.blank);
        self.renderer.drawSprite(self.sheet, src, .{
            .x = 0,
            .y = 0,
            .w = @floatFromInt(window_w),
            .h = @floatFromInt(window_h),
        }, view.flip_x);
        self.renderer.endFrame();
    }

    fn applyInputMaskOnChange(self: *Backend, frame: u32, flip_x: bool, window_w: u32, window_h: u32) void {
        const key = (@as(u64, frame) << 1) | @intFromBool(flip_x);
        if (self.mask_key == key) return;

        var rects: std.ArrayList(input_mask.Rect) = .empty;
        defer rects.deinit(self.allocator);
        self.mask.appendFrameRects(self.allocator, &rects, frame, flip_x, window_w, window_h) catch {
            self.window.clearInputRegion();
            self.mask_key = key;
            return;
        };

        if (rects.items.len == 0) {
            self.window.clearInputRegion();
        } else {
            self.window.setInputRegion(self.allocator, rects.items);
        }
        self.mask_key = key;
    }

    fn listMonitors(alloc: std.mem.Allocator, window: *const sdl.Window) ![]Rect {
        const count = window.monitorCount();
        if (count == 0) return error.NoMonitors;
        const rects = try alloc.alloc(Rect, count);
        errdefer alloc.free(rects);
        var i: usize = 0;
        while (i < count) : (i += 1) {
            const bounds = window.monitorBounds(i);
            rects[i] = .{
                .x = bounds.x,
                .y = bounds.y,
                .w = bounds.w,
                .h = bounds.h,
            };
        }
        return rects;
    }
};
