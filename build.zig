const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{
        .default_target = .{ .cpu_model = .baseline },
    });
    const optimize = b.standardOptimizeOption(.{});

    const c = b.addTranslateC(.{
        .root_source_file = b.path("src/backend/c.c"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    if (target.result.os.tag == .windows) c.addIncludePath(b.path("src/vendor/sdl3/include"));
    const mod = b.addModule("funny_bird", .{
        .root_source_file = b.path("src/funny_bird/root.zig"),
        .target = target,
    });

    const exe = b.addExecutable(.{
        .name = "funny_bird",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "funny_bird", .module = mod },
                .{ .name = "c", .module = c.createModule() },
            },
        }),
    });
    exe.root_module.addCSourceFiles(.{
        .files = &.{"src/backend/png_decode.c"},
    });

    const syspng = b.systemIntegrationOption("libpng", .{
        .default = target.result.os.tag == .linux,
    });
    if (syspng) {
        c.linkSystemLibrary("libpng16", .{});
        exe.root_module.linkSystemLibrary("libpng16", .{});
    } else {
        const png = b.dependency("libpng", .{
            .target = target,
            .optimize = optimize,
        });
        const png_artifact = png.artifact("png");
        const png_headers = png_artifact.getEmittedIncludeTree();
        c.addIncludePath(png_headers);
        exe.root_module.addIncludePath(png_headers);
        exe.root_module.linkLibrary(png_artifact);
    }

    if (target.result.os.tag == .windows) {
        exe.subsystem = .windows;
        exe.root_module.linkSystemLibrary("user32", .{});
        exe.root_module.linkSystemLibrary("gdi32", .{});
        exe.root_module.addIncludePath(b.path("src/vendor/sdl3/include"));
        exe.root_module.addLibraryPath(b.path("src/vendor/sdl3/lib/x64"));
        b.installBinFile("src/vendor/sdl3/lib/x64/SDL3.dll", "SDL3.dll");
    }
    if (target.result.os.tag == .linux) {
        exe.root_module.linkSystemLibrary("X11", .{});
        exe.root_module.linkSystemLibrary("Xext", .{});
    }

    exe.root_module.linkSystemLibrary("SDL3", .{});
    b.installArtifact(exe);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());

    run_cmd.addPassthruArgs();

    const mod_tests = b.addTest(.{
        .root_module = mod,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
    test_step.dependOn(&run_exe_tests.step);
}
