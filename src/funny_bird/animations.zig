const animation = @import("animation.zig");

pub const flying_animation = animation.Definition{
    .frames = &.{ 0, 1, 2, 3 },
};

pub const sitting_animation = animation.Definition{
    .frames = &.{ 8, 9, 10, 11 },
    .looping = false,
};

pub const walking_animation = animation.Definition{
    .frames = &.{ 12, 13, 14, 15 },
    .frame_seconds = 0.25,
};

pub const idle_animation = animation.Definition{
    .frames = &.{ 4, 5 },
    .frame_seconds = 0.6,
};

pub const sleeping_animation = animation.Definition{
    .frames = &.{ 9, 10 },
    .frame_seconds = 0.9,
};
