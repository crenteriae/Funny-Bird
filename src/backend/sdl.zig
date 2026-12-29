const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");
const x11 = @import("../os/x11.zig");
const win32 = @import("../os/win32.zig");
const graphics = @import("../graphics.zig");
const img = @import("image.zig");
const Image = img.Image;

pub const Texture = struct {
    raw: *c.SDL_Texture,
};

pub const Config = struct {
    width: u32,
    height: u32,
    title: [:0]const u8,
    identifier: [:0]const u8,
    app_version: [:0]const u8,
};

pub const MouseState = struct {
    cursor: graphics.Vector2,
    window_position: graphics.Vector2,
    down: bool,
    pressed: bool,
    released: bool,
};

pub const Window = struct {
    const WindowState = struct {
        quit_requested: bool = false,
        mouse_state: u32 = 0,
        prev_mouse_state: u32 = 0,
        last_set_pos: ?struct { x: i32, y: i32 } = null,
    };

    conn: ?x11.Connection = null,
    sdl_window: ?*c.SDL_Window = null,
    width: u32,
    height: u32,
    state: WindowState,
    scale: f32,

    pub fn init(config: Config) !Window {
        c.SDL_SetMainReady();
        if (builtin.os.tag == .linux) {
            _ = c.SDL_SetHint(c.SDL_HINT_VIDEO_DRIVER, "x11");
        }
        _ = c.SDL_SetAppMetadata(config.title, config.app_version, config.identifier);
        if (!c.SDL_Init(c.SDL_INIT_VIDEO)) return error.SDLInitFailed;

        errdefer c.SDL_Quit();

        const f: c.SDL_WindowFlags = c.SDL_WINDOW_TRANSPARENT |
            c.SDL_WINDOW_BORDERLESS |
            c.SDL_WINDOW_ALWAYS_ON_TOP;

        const sdl_window = c.SDL_CreateWindow(
            config.title.ptr,
            @intCast(config.width),
            @intCast(config.height),
            f,
        ) orelse return error.SDLCreateWindowFailed;
        errdefer c.SDL_DestroyWindow(sdl_window);

        var w = Window{
            .sdl_window = sdl_window,
            .width = config.width,
            .height = config.height,
            .scale = 1.0,
            .state = WindowState{},
        };
        w.scale = w.queryScale();
        switch (builtin.os.tag) {
            .windows => {
                if (w.win32WindowHwnd()) |hwnd| {
                    win32.hideFromTaskbar(hwnd);
                }
            },
            .linux => {
                w.conn = x11.Connection.init() orelse return error.X11ConnectionFailed;
            },
            else => @compileError("Only Windows and Linux are supported"),
        }
        return w;
    }

    pub fn deinit(self: *Window) void {
        if (self.sdl_window) |sdl_w| {
            c.SDL_DestroyWindow(sdl_w);
            self.sdl_window = null;
        }
        c.SDL_Quit();
        if (builtin.os.tag == .linux) {
            if (self.conn) |*xConn| xConn.deinit();
            self.conn = null;
        }
    }

    pub fn shouldClose(self: *const Window) bool {
        return self.state.quit_requested;
    }

    pub fn setPosition(self: *Window, x: i32, y: i32) void {
        if (self.state.last_set_pos) |p| {
            if (p.x == x and p.y == y) return;
        }
        if (c.SDL_SetWindowPosition(self.sdl_window, x, y)) {
            self.state.last_set_pos = .{ .x = x, .y = y };
        }
    }

    pub fn position(self: *const Window) graphics.Vector2 {
        return self.nativePosition() orelse self.sdlPosition();
    }

    pub fn displayScale(self: *const Window) f32 {
        return self.scale;
    }

    pub fn pollEvents(self: *Window) void {
        self.state.prev_mouse_state = self.state.mouse_state;

        var event: c.SDL_Event = undefined;
        while (c.SDL_PollEvent(&event)) {
            switch (event.type) {
                c.SDL_EVENT_QUIT, c.SDL_EVENT_WINDOW_CLOSE_REQUESTED => {
                    self.state.quit_requested = true;
                },
                c.SDL_EVENT_KEY_DOWN => {
                    switch (event.key.key) {
                        c.SDLK_ESCAPE => self.state.quit_requested = true,
                        else => {},
                    }
                },
                c.SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED => {
                    self.scale = self.queryScale();
                },
                c.SDL_EVENT_WINDOW_RESIZED => {
                    var w: c_int = 0;
                    var h: c_int = 0;
                    _ = c.SDL_GetWindowSize(self.sdl_window, &w, &h);
                    self.width = @intCast(w);
                    self.height = @intCast(h);
                },
                else => {},
            }
        }

        self.state.mouse_state = c.SDL_GetMouseState(null, null);
    }

    pub fn mouse(self: *const Window) MouseState {
        const cursor = self.cursorPosition();
        const pos = self.position();

        const left_button_mask = c.SDL_BUTTON_LMASK;
        const is_down = (self.state.mouse_state & left_button_mask) != 0;
        const was_down = (self.state.prev_mouse_state & left_button_mask) != 0;

        return .{
            .cursor = cursor,
            .window_position = pos,
            .down = is_down,
            .pressed = is_down and !was_down,
            .released = !is_down and was_down,
        };
    }

    pub fn monitorCount(self: *const Window) usize {
        _ = self;
        var count: i32 = 0;
        const displays = c.SDL_GetDisplays(&count);
        if (displays != null) {
            c.SDL_free(displays);
        }
        return if (count > 0) @as(usize, @intCast(count)) else 0;
    }

    pub fn monitorBounds(self: *const Window, index: usize) graphics.Rectangle {
        _ = self;
        var count: i32 = 0;
        const displays = c.SDL_GetDisplays(&count);
        defer if (displays != null) c.SDL_free(displays);

        if (displays == null or index >= @as(usize, @intCast(count))) {
            return .{ .x = 0, .y = 0, .width = 0, .height = 0 };
        }

        const display_id = displays[index];
        var rect: c.SDL_Rect = undefined;
        _ = c.SDL_GetDisplayBounds(display_id, &rect);

        if (builtin.os.tag == .windows) {
            if (win32.workAreaForPoint(@floatFromInt(rect.x), @floatFromInt(rect.y))) |wa| {
                return .{
                    .x = @floatFromInt(wa.left),
                    .y = @floatFromInt(wa.top),
                    .width = @floatFromInt(wa.right - wa.left),
                    .height = @floatFromInt(wa.bottom - wa.top),
                };
            }
        }

        return .{
            .x = @floatFromInt(rect.x),
            .y = @floatFromInt(rect.y),
            .width = @floatFromInt(rect.w),
            .height = @floatFromInt(rect.h),
        };
    }

    pub fn currentMonitor(self: *const Window) usize {
        const display_id = c.SDL_GetDisplayForWindow(self.sdl_window);
        if (display_id == 0) return 0;

        var count: i32 = 0;
        const displays = c.SDL_GetDisplays(&count);
        defer if (displays != null) c.SDL_free(displays);

        if (displays != null) {
            for (0..@intCast(count)) |i| {
                if (displays[i] == display_id) {
                    return i;
                }
            }
        }
        return 0;
    }

    pub fn setInputRegion(self: *Window, allocator: std.mem.Allocator, rects: []const graphics.InputRect) void {
        if (rects.len == 0) {
            self.clearInputRegion();
            return;
        }

        switch (builtin.os.tag) {
            .linux => {
                const conn = self.conn orelse {
                    self.clearInputRegion();
                    return;
                };
                var xrects: std.ArrayList(x11.XRectangle) = .empty;
                defer xrects.deinit(allocator);
                for (rects) |r| {
                    xrects.append(allocator, .{
                        .x = @intCast(r.left),
                        .y = @intCast(r.top),
                        .width = @intCast(r.right - r.left),
                        .height = @intCast(r.bottom - r.top),
                    }) catch {
                        self.clearInputRegion();
                        return;
                    };
                }
                conn.setInputRegion(self.x11WindowId(), xrects.items) catch {
                    self.clearInputRegion();
                    return;
                };
            },
            .windows => {
                var wrects: std.ArrayList(win32.RECT) = .empty;
                defer wrects.deinit(allocator);
                for (rects) |r| {
                    wrects.append(allocator, .{
                        .left = @intCast(r.left),
                        .top = @intCast(r.top),
                        .right = @intCast(r.right),
                        .bottom = @intCast(r.bottom),
                    }) catch {
                        self.clearInputRegion();
                        return;
                    };
                }

                if (self.win32WindowHwnd()) |hwnd| {
                    win32.setInputRegion(hwnd, wrects.items);
                }
            },
            else => {},
        }
    }

    pub fn clearInputRegion(self: *const Window) void {
        switch (builtin.os.tag) {
            .linux => {
                const conn = self.conn orelse return;
                conn.clearInputRegion(self.x11WindowId(), self.width, self.height);
            },
            .windows => {
                if (self.win32WindowHwnd()) |hwnd| {
                    win32.clearInputRegion(hwnd, self.width, self.height);
                }
            },
            else => {},
        }
    }

    /// Sets size in physical pixels
    pub fn setSize(self: *Window, width: u32, height: u32) struct { w: u32, h: u32 } {
        if (self.width != width or self.height != height) {
            if (c.SDL_SetWindowSize(self.sdl_window, @intCast(width), @intCast(height))) {
                _ = c.SDL_SyncWindow(self.sdl_window);
                var w: c_int = 0;
                var h: c_int = 0;
                _ = c.SDL_GetWindowSize(self.sdl_window, &w, &h);
                self.width = @intCast(w);
                self.height = @intCast(h);
                self.state.last_set_pos = null; // resize can move the window
            }
        }
        return .{ .w = self.width, .h = self.height };
    }

    fn x11WindowId(self: *const Window) c_ulong {
        if (builtin.os.tag != .linux) unreachable;
        const props = c.SDL_GetWindowProperties(self.sdl_window);
        const x11_window = c.SDL_GetNumberProperty(props, c.SDL_PROP_WINDOW_X11_WINDOW_NUMBER, 0);
        return @as(c_ulong, @intCast(x11_window));
    }

    fn win32WindowHwnd(self: *const Window) ?*anyopaque {
        if (builtin.os.tag != .windows) unreachable;
        const props = c.SDL_GetWindowProperties(self.sdl_window);
        return c.SDL_GetPointerProperty(props, c.SDL_PROP_WINDOW_WIN32_HWND_POINTER, null);
    }

    fn sdlPosition(self: *const Window) graphics.Vector2 {
        var x: i32 = 0;
        var y: i32 = 0;
        _ = c.SDL_GetWindowPosition(self.sdl_window, &x, &y);
        return .{ .x = @floatFromInt(x), .y = @floatFromInt(y) };
    }

    // SDL's position cache lages behind the mouse's actual position on XWayland
    fn nativePosition(self: *const Window) ?graphics.Vector2 {
        return switch (builtin.os.tag) {
            .linux => blk: {
                const conn = self.conn orelse break :blk null;
                const pos = conn.windowRootPosition(self.x11WindowId()) orelse break :blk null;
                break :blk .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
            },
            .windows => blk: {
                const hwnd = self.win32WindowHwnd() orelse break :blk null;
                const pos = win32.windowPosition(hwnd) orelse break :blk null;
                break :blk .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
            },
            else => null,
        };
    }

    fn cursorPosition(self: *const Window) graphics.Vector2 {
        switch (builtin.os.tag) {
            .linux => {
                if (self.conn) |conn| {
                    const pos = conn.windowMousePosition(self.x11WindowId());
                    return .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
                }
            },
            .windows => {
                if (self.win32WindowHwnd()) |hwnd| {
                    const pos = win32.windowMousePosition(hwnd);
                    return .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };
                }
            },
            else => {},
        }

        var x: f32 = 0;
        var y: f32 = 0;
        _ = c.SDL_GetMouseState(&x, &y);
        return .{ .x = x, .y = y };
    }

    fn queryScale(self: *const Window) f32 {
        const s = c.SDL_GetWindowDisplayScale(self.sdl_window);
        if (s <= 0.0) return 1.0;
        const d = c.SDL_GetWindowPixelDensity(self.sdl_window);
        if (d <= 0.0) return 1.0;
        return s / d;
    }
};

pub const Renderer = struct {
    sdl_renderer: *c.SDL_Renderer,

    pub fn init(window: *const Window) !Renderer {
        const sdl_renderer = c.SDL_CreateRenderer(
            window.sdl_window,
            null,
        ) orelse return error.SDLCreateRendererFailed;
        _ = c.SDL_SetRenderVSync(sdl_renderer, 0);

        return .{ .sdl_renderer = sdl_renderer };
    }

    pub fn deinit(self: *Renderer) void {
        c.SDL_DestroyRenderer(self.sdl_renderer);
    }

    pub fn createTexture(self: *Renderer, image: *const Image) !Texture {
        if (image.width == 0 or image.height == 0) return error.InvalidImage;
        if (image.pixels.len != @as(usize, image.width) * @as(usize, image.height) * 4) {
            return error.InvalidImage;
        }

        const texture = c.SDL_CreateTexture(
            self.sdl_renderer,
            c.SDL_PIXELFORMAT_RGBA32,
            c.SDL_TEXTUREACCESS_STATIC,
            @intCast(image.width),
            @intCast(image.height),
        ) orelse return error.SDLCreateTextureFailed;

        _ = c.SDL_SetTextureBlendMode(texture, c.SDL_BLENDMODE_BLEND);
        _ = c.SDL_SetTextureScaleMode(texture, c.SDL_SCALEMODE_NEAREST);

        const pitch: c_int = @intCast(image.width * 4);
        if (!c.SDL_UpdateTexture(texture, null, image.pixels.ptr, pitch)) {
            c.SDL_DestroyTexture(texture);
            return error.SDLUpdateTextureFailed;
        }
        return .{ .raw = texture };
    }

    pub fn destroyTexture(self: *Renderer, texture: *Texture) void {
        _ = self;
        _ = c.SDL_DestroyTexture(texture.raw);
        texture.* = undefined;
    }

    pub fn clear(self: *Renderer, color: graphics.Color) void {
        _ = c.SDL_SetRenderDrawColor(self.sdl_renderer, color.r, color.g, color.b, color.a);
        _ = c.SDL_RenderClear(self.sdl_renderer);
    }

    pub fn drawSprite(
        self: *Renderer,
        texture: Texture,
        src: graphics.Rectangle,
        dst: graphics.Rectangle,
        flip_x: bool,
    ) void {
        var source = c.SDL_FRect{
            .x = src.x,
            .y = src.y,
            .w = src.width,
            .h = src.height,
        };
        const dest = c.SDL_FRect{
            .x = dst.x,
            .y = dst.y,
            .w = dst.width,
            .h = dst.height,
        };

        const flip: c.SDL_FlipMode = if (flip_x) c.SDL_FLIP_HORIZONTAL else c.SDL_FLIP_NONE;
        _ = c.SDL_RenderTextureRotated(
            self.sdl_renderer,
            texture.raw,
            &source,
            &dest,
            0.0,
            null,
            @intCast(flip),
        );
    }

    pub fn endFrame(self: *Renderer) void {
        _ = c.SDL_RenderPresent(self.sdl_renderer);
    }
};
