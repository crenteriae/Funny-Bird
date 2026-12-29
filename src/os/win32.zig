const builtin = @import("builtin");

pub const HRGN = *anyopaque;

pub const POINT = extern struct {
    x: c_long,
    y: c_long,
};

pub const RECT = extern struct {
    left: c_long,
    top: c_long,
    right: c_long,
    bottom: c_long,
};

pub const MONITORINFO = extern struct {
    cbSize: u32,
    rcMonitor: RECT,
    rcWork: RECT,
    dwFlags: u32,
};

// https://github.com/mingw-w64/mingw-w64/blob/2aeb43e89abc9b92f1b0f19ec388b7bb0a3fa3d9/mingw-w64-headers/include/wingdi.h#L82
pub const RGN_OR: c_int = 2; // combine mode

// https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getwindowlongptrw
pub const GWL_EXSTYLE: c_int = -20;

// https://learn.microsoft.com/en-us/windows/win32/winmsg/extended-window-styles
pub const WS_EX_TOOLWINDOW: isize = 0x00000080;
pub const WS_EX_APPWINDOW: isize = 0x00040000;
// pub const WS_EX_NOACTIVATE: isize = 0x08000000; // prevents focus and thus keyboard events

// https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowpos
pub const SWP_NOMOVE: u32 = 0x0002;
pub const SWP_NOSIZE: u32 = 0x0001;
pub const SWP_NOZORDER: u32 = 0x0004;
pub const SWP_NOACTIVATE: u32 = 0x0010;
pub const SWP_FRAMECHANGED: u32 = 0x0020;

// https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-monitorfrompoint
pub const MONITOR_DEFAULTTONEAREST: u32 = 2;

extern fn GetWindowLongPtrW(hwnd: *anyopaque, nIndex: c_int) isize;
extern fn GetCursorPos(lpPoint: *POINT) c_int;
extern fn ScreenToClient(hWnd: *anyopaque, lpPoint: *POINT) c_int;
extern fn GetWindowRect(hWnd: *anyopaque, lpRect: *RECT) c_int;
extern fn SetWindowLongPtrW(hwnd: *anyopaque, nIndex: c_int, dwNewLong: isize) isize;
extern fn SetWindowPos(
    hwnd: *anyopaque,
    hwndInsertAfter: ?*anyopaque,
    X: c_int,
    Y: c_int,
    cx: c_int,
    cy: c_int,
    uFlags: u32,
) c_int;
extern fn MonitorFromPoint(pt: POINT, dwFlags: u32) ?*anyopaque;
extern fn GetMonitorInfoW(hMonitor: *anyopaque, lpmi: *MONITORINFO) c_int;

// https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-createrectrgn
extern fn CreateRectRgn(
    nLeftRect: c_int,
    nTopRect: c_int,
    nRightRect: c_int,
    nBottomRect: c_int,
) ?HRGN;
// https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-combinergn
extern fn CombineRgn(hrgnDest: HRGN, hrgnSrc1: HRGN, hrgnSrc2: HRGN, fnCombineMode: c_int) c_int;
// https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-deleteobject
extern fn DeleteObject(ho: *anyopaque) c_int;
// https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowrgn
extern fn SetWindowRgn(hWnd: *anyopaque, hRgn: HRGN, bRedraw: c_int) c_int;

// remove from taskbar button list
pub fn hideFromTaskbar(hwnd: *anyopaque) void {
    if (builtin.os.tag != .windows) return;
    const style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    const new = (style | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW;
    _ = SetWindowLongPtrW(hwnd, GWL_EXSTYLE, new);
    _ = SetWindowPos(
        hwnd,
        null,
        0,
        0,
        0,
        0,
        SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED,
    );
}

pub fn workAreaForPoint(x: f32, y: f32) ?RECT {
    if (builtin.os.tag != .windows) return null;
    const pt = POINT{ .x = @intFromFloat(x), .y = @intFromFloat(y) };
    const hm = MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST) orelse return null;
    var mi: MONITORINFO = .{
        .cbSize = @sizeOf(MONITORINFO),
        .rcMonitor = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 },
        .rcWork = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 },
        .dwFlags = 0,
    };
    if (GetMonitorInfoW(hm, &mi) == 0) return null;
    return mi.rcWork;
}

pub fn windowMousePosition(hwnd: *anyopaque) POINT {
    if (builtin.os.tag != .windows) return .{ .x = 0, .y = 0 };
    var p: POINT = .{ .x = 0, .y = 0 };
    _ = GetCursorPos(&p);
    _ = ScreenToClient(hwnd, &p);
    return p;
}

pub fn windowPosition(hwnd: *anyopaque) ?POINT {
    if (builtin.os.tag != .windows) return null;
    var rect: RECT = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
    if (GetWindowRect(hwnd, &rect) == 0) return null;
    return .{ .x = rect.left, .y = rect.top };
}

pub fn setInputRegion(hwnd: *anyopaque, rects: []const RECT) void {
    if (builtin.os.tag != .windows) return;
    const region = CreateRectRgn(0, 0, 0, 0) orelse return;
    for (rects) |r| {
        const rc = CreateRectRgn(
            @intCast(r.left),
            @intCast(r.top),
            @intCast(r.right),
            @intCast(r.bottom),
        ) orelse {
            _ = DeleteObject(region);
            return;
        };
        if (CombineRgn(region, region, rc, RGN_OR) == 0) { // error
            _ = DeleteObject(rc);
            _ = DeleteObject(region);
            return;
        }
        _ = DeleteObject(rc); // source region no longer needed after combine
    }
    // on success Windows takes ownership of the region
    // therefore we need only manually clean it up on failure
    // see https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowrgn#remarks
    if (SetWindowRgn(hwnd, region, 1) == 0) {
        _ = DeleteObject(region);
    }
}

pub fn clearInputRegion(hwnd: *anyopaque, w: u32, h: u32) void {
    if (builtin.os.tag != .windows) return;
    const region = CreateRectRgn(0, 0, @intCast(w), @intCast(h)) orelse return;
    if (SetWindowRgn(hwnd, region, 1) == 0) { // error
        _ = DeleteObject(region);
    }
}
