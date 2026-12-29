const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("badge", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const recipe = b.dependency("cva", .{ .target = target, .optimize = optimize });
    const status = b.dependency("smthrs_ui_status", .{ .target = target, .optimize = optimize });
    lib.addImport("recipe", recipe.module("cva"));
    lib.addImport("status", status.module("status"));

    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Run badge tests").dependOn(&b.addRunArtifact(tests).step);

    const exe = b.addExecutable(.{
        .name = "ui-badge",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "badge", .module = lib }},
        }),
    });
    b.installArtifact(exe);
}
