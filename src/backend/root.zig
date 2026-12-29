const sdl = @import("sdl.zig");
const image = @import("image.zig");

pub const Image = image.Image;
pub const decodePng = image.decodePng;
pub const Renderer = sdl.Renderer;
pub const Texture = sdl.Texture;
pub const Window = sdl.Window;
pub const Config = sdl.Config;
pub const MouseState = sdl.MouseState;
