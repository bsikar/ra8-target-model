//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Build graph for `ra8_target_model`. Pure target-agnostic Zig module with
//! zero dependencies and no C ABI. Consumers import the `ra8_target_model`
//! module with empty dependency arguments (`b.dependency("ra8_target_model", .{})`).

const std = @import("std");

pub fn build(b: *std.Build) void {
    _ = b.addModule("ra8_target_model", .{
        .root_source_file = b.path("src/root.zig"),
    });
    if (b.dep_prefix.len != 0) return;

    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const test_step = b.step("test", "Run Zig ra8_target_model tests");

    const test_module = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{ .root_module = test_module });
    test_step.dependOn(&b.addRunArtifact(tests).step);
}
