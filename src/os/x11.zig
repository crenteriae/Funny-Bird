pub const MousePosition = struct { x: i32, y: i32 };
pub const XRectangle = extern struct {
    x: c_short,
    y: c_short,
    width: c_ushort,
    height: c_ushort,
};

// https://gitlab.freedesktop.org/xorg/proto/xorgproto/-/blob/cf372ed67f95eefd607c5648cbee8bd3f053246c/include/X11/extensions/shapeconst.h
const ShapeInput = 2;
const ShapeSet = 0;

// https://gitlab.freedesktop.org/xorg/proto/xorgproto/-/blob/cf372ed67f95eefd607c5648cbee8bd3f053246c/include/X11/X.h#L540-543
const Unsorted = 0;

extern fn XOpenDisplay(name: ?[*:0]const u8) ?*anyopaque;
extern fn XCloseDisplay(display: *anyopaque) c_int;
extern fn XDefaultRootWindow(display: *anyopaque) c_ulong;
extern fn XQueryPointer(
    display: *anyopaque,
    w: c_ulong,
    root_return: ?*c_ulong,
    child_return: ?*c_ulong,
    root_x_return: ?*c_int,
    root_y_return: ?*c_int,
    win_x_return: ?*c_int,
    win_y_return: ?*c_int,
    mask_return: ?*c_uint,
) c_int;

extern fn XShapeQueryExtension(display: *anyopaque, event_base: *c_int, error_base: *c_int) c_int;
extern fn XShapeQueryVersion(display: *anyopaque, major: *c_int, minor: *c_int) c_int;
extern fn XFlush(display: *anyopaque) c_int;
extern fn XShapeCombineRectangles(
    display: *anyopaque,
    dest: c_ulong,
    dest_kind: c_int,
    x_off: c_int,
    y_off: c_int,
    rects: [*]const XRectangle,
    n_rects: c_int,
    op: c_int,
    ordering: c_int,
) void;

pub const Connection = struct {
    display: *anyopaque,
    input_shape_supported: bool,

    pub fn init() ?Connection {
        const display = XOpenDisplay(null) orelse return null;
        return .{
            .display = display,
            .input_shape_supported = queryInputShape(display),
        };
    }

    pub fn globalMousePosition(self: *const Connection) MousePosition {
        const root = XDefaultRootWindow(self.display);
        var root_ret: c_ulong = 0;
        var child_ret: c_ulong = 0;
        var root_x: c_int = 0;
        var root_y: c_int = 0;
        var win_x: c_int = 0;
        var win_y: c_int = 0;
        var mask: c_uint = 0;
        _ = XQueryPointer(
            self.display,
            root,
            &root_ret,
            &child_ret,
            &root_x,
            &root_y,
            &win_x,
            &win_y,
            &mask,
        );

        return .{ .x = root_x, .y = root_y };
    }

    pub fn setInputRegion(
        self: *const Connection,
        window: c_ulong,
        rects: []const XRectangle,
    ) error{ShapeUnavailable}!void {
        if (!self.input_shape_supported) return error.ShapeUnavailable;

        XShapeCombineRectangles(
            self.display,
            window,
            ShapeInput,
            0,
            0,
            rects.ptr,
            @intCast(rects.len),
            ShapeSet,
            Unsorted,
        );
        _ = XFlush(self.display);
    }

    pub fn clearInputRegion(self: *const Connection, window: c_ulong, window_w: u32, window_h: u32) void {
        if (!self.input_shape_supported) return;
        const full = [_]XRectangle{.{
            .x = 0,
            .y = 0,
            .width = @intCast(window_w),
            .height = @intCast(window_h),
        }};
        XShapeCombineRectangles(
            self.display,
            window,
            ShapeInput,
            0,
            0,
            &full,
            1,
            ShapeSet,
            Unsorted,
        );
        _ = XFlush(self.display);
    }

    pub fn deinit(self: *Connection) void {
        _ = XCloseDisplay(self.display);
    }
};

fn queryInputShape(display: *anyopaque) bool {
    var event_base: c_int = 0;
    var error_base: c_int = 0;
    if (XShapeQueryExtension(display, &event_base, &error_base) == 0) {
        return false;
    }

    var major: c_int = 0;
    var minor: c_int = 0;
    if (XShapeQueryVersion(display, &major, &minor) == 0) return false;

    // input regions need Shape 1.1.
    return major > 1 or (major == 1 and minor >= 1);
}
