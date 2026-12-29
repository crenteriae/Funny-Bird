pub const walk_speed: f32 = 60.0; // px/sec
pub const fly_speed: f32 = 90.0;
pub const gravity: f32 = 400.0;
pub const drag_threshold: f32 = 4.0; // px before a press becomes a drag
pub const hover_threshold: f32 = 32.0; // px above the ground before the bird falls
pub const ground_tolerance: f32 = 2.0; // px tolerance for a grounded logical position

pub const idle_min: f32 = 2.0;
pub const idle_max: f32 = 5.0;
pub const walk_min: f32 = 3.0;
pub const walk_max: f32 = 6.0;
pub const fly_min: f32 = 2.0;
pub const fly_max: f32 = 4.0;
pub const sleep_min: f32 = 5.0;
pub const sleep_max: f32 = 10.0;

pub const p_walk: f32 = 0.4;
pub const p_fly: f32 = 0.6;
pub const p_sit: f32 = 0.8;
