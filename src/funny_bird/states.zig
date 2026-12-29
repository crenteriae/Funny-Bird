const std = @import("std");
const cfg = @import("config.zig");
const t = @import("types.zig");

const Snapshot = t.Snapshot;
const Result = t.Result;
const Input = t.Input;
const World = t.World;
const Vec2 = t.Vec2;
const State = t.State;

pub fn run(s: Snapshot, input: Input, world: World, rng: std.Random) Result {
    if (isHovering(s, input, world)) {
        var r = passthrough(s);
        r.pos.y = input.window_pos.y;
        r.transition = .falling;
        return r;
    }
    return switch (s.state) {
        .idle => idle(s, input, rng),
        .walking => walking(s, input, world),
        .flying => flying(s, input, world),
        .sitting => sitting(s),
        .sleeping => sleeping(s, input),
        .dragged => dragged(s, input, world),
        .falling => falling(s, input, world),
    };
}

fn passthrough(s: Snapshot) Result {
    return .{
        .pos = s.pos,
        .vel = s.vel,
        .facing = s.facing,
        .timer = s.timer,
        .drag_moved = s.drag_moved,
        .transition = null,
    };
}

fn idle(s: Snapshot, input: Input, rng: std.Random) Result {
    var r = passthrough(s);
    r.timer -= input.dt;
    if (r.timer <= 0) {
        const roll = rng.float(f32);
        r.transition = if (roll < cfg.p_walk)
            .walking
        else if (roll < cfg.p_fly)
            .flying
        else if (roll < cfg.p_sit)
            .sitting
        else
            .sleeping;
    }
    return r;
}

fn walking(s: Snapshot, input: Input, world: World) Result {
    return moveAndBounce(s, input, world, cfg.walk_speed, .idle);
}

fn flying(s: Snapshot, input: Input, world: World) Result {
    return moveAndBounce(s, input, world, cfg.fly_speed, .falling);
}

fn sitting(s: Snapshot) Result {
    var r = passthrough(s);
    if (s.anim_finished) r.transition = .idle;
    return r;
}

fn sleeping(s: Snapshot, input: Input) Result {
    var r = passthrough(s);
    r.timer -= input.dt;
    if (r.timer <= 0) r.transition = .idle;
    return r;
}

fn dragged(s: Snapshot, input: Input, world: World) Result {
    var r = passthrough(s);
    if (input.mouse_down) {
        const next = Vec2{
            .x = input.window_pos.x + input.mouse.x - s.drag_offset.x,
            .y = input.window_pos.y + input.mouse.y - s.drag_offset.y,
        };
        if (!r.drag_moved) {
            const dx = next.x - s.pos.x;
            const dy = next.y - s.pos.y;
            r.drag_moved = (dx * dx + dy * dy) > cfg.drag_threshold * cfg.drag_threshold;
        }
        r.pos = next;
    } else if (input.mouse_released) {
        if (s.pos.y < world.groundFor(s.pos)) {
            r.transition = .falling;
        } else if (!r.drag_moved) {
            r.transition = .sitting;
        } else {
            r.transition = .idle;
        }
    }
    return r;
}

fn falling(s: Snapshot, input: Input, world: World) Result {
    var r = passthrough(s);
    r.vel.y += cfg.gravity * input.dt;
    r.pos.y += r.vel.y * input.dt;

    const ground = world.groundFor(r.pos);
    if (r.pos.y >= ground) {
        r.pos.y = ground;
        r.vel.y = 0;
        r.transition = .idle;
    }
    return r;
}

fn moveAndBounce(s: Snapshot, input: Input, world: World, bounce_speed: f32, next_state: State) Result {
    var r = passthrough(s);

    r.pos.x += s.vel.x * input.dt;
    r.timer -= input.dt;

    const outer = world.outerBounds();
    // bounce from wall
    if (r.pos.x <= outer.x) {
        r.facing = .right;
        r.vel.x = bounce_speed;
    } else if (r.pos.x + world.window_w >= outer.right()) {
        r.facing = .left;
        r.vel.x = -bounce_speed;
    }

    if (r.pos.y < world.groundFor(r.pos) and next_state != .falling) { // we've walked off a ledge
        r.transition = .falling;
    } else if (r.timer <= 0) r.transition = next_state;
    return r;
}

fn isHovering(s: Snapshot, input: Input, world: World) bool {
    return switch (s.state) {
        .idle, .walking, .flying, .sitting, .sleeping => {
            const ground = world.groundFor(s.pos);
            return s.pos.y >= ground - cfg.ground_tolerance and
                input.window_pos.y < ground - cfg.hover_threshold;
        },
        .dragged, .falling => false,
    };
}
