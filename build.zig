//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Build graph for `ra8_target_model`. Pure target-agnostic Zig module with
//! zero dependencies and no C ABI. Consumers import the `ra8_target_model`
//! module with empty dependency arguments (`b.dependency("ra8_target_model", .{})`).

const std = @import("std");

const freestanding_check_source =
    \\//! Non-lazy freestanding ARMv8-M (`thumb-freestanding-eabihf`) semantic
    \\//! analysis and codegen verification harness for `ra8_target_model`.
    \\
    \\const tm = @import("ra8_target_model");
    \\
    \\fn refAllDecls(comptime T: type) void {
    \\    switch (@typeInfo(T)) {
    \\        .@"struct" => |info| {
    \\            inline for (info.decl_names) |name| {
    \\                const val = @field(T, name);
    \\                if (@TypeOf(val) == type) {
    \\                    refAllDecls(val);
    \\                } else {
    \\                    _ = &val;
    \\                }
    \\            }
    \\        },
    \\        .@"enum" => |info| {
    \\            inline for (info.decl_names) |name| {
    \\                const val = @field(T, name);
    \\                _ = &val;
    \\            }
    \\        },
    \\        else => {},
    \\    }
    \\}
    \\
    \\comptime {
    \\    @setEvalBranchQuota(200_000);
    \\    refAllDecls(tm);
    \\}
    \\
    \\export fn _ra8_target_model_freestanding_check(raw_id: u16, slot: u16, ch: u8) u32 {
    \\    const id = tm.device.DeviceId.fromRaw(raw_id) orelse .ra8d2;
    \\    const dev_bus = tm.bus.forDevice(id);
    \\    const dev_sysc = tm.sysc.forDevice(id);
    \\    const dev_irq = tm.irq.forDevice(id);
    \\    const dev_periph = tm.periph.forDevice(id);
    \\    const dev_pinmux = tm.pinmux.forDevice(id);
    \\    const con = tm.irq.consoleSciEvents(id);
    \\
    \\    var acc: u32 = id.cpu0MaxHz() ^ id.cpu1MaxHz();
    \\    acc ^= @truncate(tm.device.sram_banks.totalBytes(id.sramBanks()));
    \\    acc ^= dev_bus.toNonSecurePeriph(dev_sysc.base) orelse dev_sysc.prcr;
    \\    acc ^= dev_irq.ielsrAddr(slot) orelse dev_irq.delsr0_addr;
    \\    acc ^= dev_irq.delsrAddr(ch) orelse dev_irq.icu_base;
    \\    acc ^= dev_periph.mstp_reset_a ^ con.rxi;
    \\    acc ^= dev_pinmux.pfsAddr(0, ch & 0xF) orelse dev_pinmux.pwprAddr();
    \\    acc ^= tm.pinmux.pfs.encodePsel(tm.pinmux.psel.sci_even);
    \\    acc ^= if (tm.periph.hasSciChannel(id, ch)) @as(u32, 1) else 0;
    \\    acc ^= tm.periph.ra8.gpt.instanceBase(ch) orelse 0;
    \\    acc ^= if (tm.periph.ra8.gpt.isSharedMstp(ch)) @as(u32, 2) else 0;
    \\    acc ^= if (tm.seam_symbols.isCanonical(tm.seam_symbols.reset_handler)) @as(u32, 4) else 0;
    \\
    \\    if (tm.board.BoardMemmap.fromDeviceId(id)) |b| {
    \\        b.validateForDevice(id) catch return 0;
    \\        acc ^= b.ns_mram.base ^ b.ns_sram.base;
    \\    }
    \\    if (tm.board.SingleCoreBoardMemmap.fromDeviceId(id)) |sc| {
    \\        sc.validateForDevice(id) catch return 0;
    \\        acc ^= sc.code_flash.base ^ sc.sram.base;
    \\    }
    \\    return acc;
    \\}
;

pub fn build(b: *std.Build) void {
    const mod = b.addModule("ra8_target_model", .{
        .root_source_file = b.path("src/root.zig"),
    });
    if (b.dep_prefix.len != 0) return;

    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const lib_module = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const lib = b.addLibrary(.{
        .name = "ra8_target_model",
        .linkage = .static,
        .root_module = lib_module,
    });
    lib.link_function_sections = true;
    lib.link_data_sections = true;
    lib.bundle_compiler_rt = lib.root_module.resolved_target.?.result.os.tag != .freestanding;
    b.installArtifact(lib);

    const test_step = b.step("test", "Run Zig ra8_target_model tests");

    const test_module = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{ .root_module = test_module });
    test_step.dependOn(&b.addRunArtifact(tests).step);

    const freestanding_step = b.step(
        "check-freestanding",
        "Verify non-lazy freestanding thumb-freestanding-eabihf compilation",
    );
    const freestanding_target = b.resolveTargetQuery(.{
        .cpu_arch = .thumb,
        .os_tag = .freestanding,
        .abi = .eabihf,
        .cpu_model = .{ .explicit = &std.Target.arm.cpu.cortex_m85 },
    });
    const wf = b.addWriteFiles();
    const check_src = wf.add("freestanding_check.zig", freestanding_check_source);
    const freestanding_mod = b.createModule(.{
        .root_source_file = check_src,
        .target = freestanding_target,
        .optimize = .ReleaseSmall,
        .imports = &.{
            .{ .name = "ra8_target_model", .module = mod },
        },
    });
    const freestanding_obj = b.addObject(.{
        .name = "ra8_target_model_freestanding_check",
        .root_module = freestanding_mod,
    });
    freestanding_step.dependOn(&freestanding_obj.step);
}
