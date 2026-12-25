//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Pure-Zig target model for the RA8D2 / RA8P1 firmware and host tooling
//! (RA8FW-306). Publishes board memory maps, SoC memory geometry, bus /
//! security-attribution / PPB bases, derived SYSC register addresses, and
//! canonical ELF / linker / RTOS seam symbol names.

pub const board = @import("board.zig");
pub const bus = @import("bus.zig");
pub const device = @import("device.zig");
pub const seam_symbols = @import("seam_symbols.zig");
pub const sysc = @import("sysc.zig");

test {
    _ = unit_tests;
}

const unit_tests = struct {
    const std = @import("std");
    const tm = @import("root.zig");

    test "board memory maps maintain SRAM + NOINIT and device alignment invariants" {
        inline for (.{ tm.board.ek_ra8d2, tm.board.ra8p1 }) |b| {
            try std.testing.expectEqual(@as(u64, b.noinit.base), b.sram.end());
            try std.testing.expectEqual(@as(u32, 0x0010_0000), b.sram.size + b.noinit.size);
            try std.testing.expectEqual(tm.device.mem.mram_base, b.mram.base);
            try std.testing.expectEqual(tm.device.mem.itcm_base, b.itcm.base);
            try std.testing.expectEqual(tm.device.mem.dtcm_base, b.dtcm.base);
            try std.testing.expectEqual(tm.device.mem.sram_base, b.sram.base);
            try std.testing.expectEqual(tm.device.mem.sdram_base, b.sdram.base);
        }
    }

    test "device allocation floors stay within silicon bank capacities" {
        const cap = tm.device.capacity;
        const mem = tm.device.mem;

        try std.testing.expect(mem.mram_size <= cap.mram_bytes);
        try std.testing.expect(mem.sram_size <= cap.user_sram_bytes);
        try std.testing.expect(mem.itcm_size <= cap.m85_itcm_bytes);
        try std.testing.expect(mem.dtcm_size <= cap.m85_dtcm_bytes);

        const total_ram = cap.user_sram_bytes +
            cap.m85_itcm_bytes + cap.m85_dtcm_bytes +
            cap.m33_ctcm_bytes + cap.m33_stcm_bytes;
        try std.testing.expectEqual(cap.sram_island_bytes, total_ram);
    }

    test "bus and PPB aliases satisfy architectural offsets" {
        try std.testing.expectEqual(
            tm.bus.periph_ns_base,
            tm.bus.periph_base + tm.bus.idau_ns_alias_offset,
        );
        try std.testing.expectEqual(tm.bus.core_scs_ns_base, tm.bus.core_scs_base + 0x0002_0000);
        try std.testing.expectEqual(tm.bus.core_scb_ns_base, tm.bus.core_scb_base + 0x0002_0000);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x04, tm.bus.pscu_psarb);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x08, tm.bus.pscu_psarc);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x0C, tm.bus.pscu_psard);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x10, tm.bus.pscu_psare);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x30, tm.bus.samon_cms);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x3C, tm.bus.samon_sfs);
    }

    test "derived SYSC addresses equal base plus register offset" {
        const s = tm.sysc;
        try std.testing.expectEqual(s.base + s.offset.vscr, s.vscr);
        try std.testing.expectEqual(s.base + s.offset.sckdivcr, s.sckdivcr);
        try std.testing.expectEqual(s.base + s.offset.pllcr, s.pllcr);
        try std.testing.expectEqual(s.base + s.offset.oscsf, s.oscsf);
        try std.testing.expectEqual(s.base + s.offset.pllccr2, s.pllccr2);
        try std.testing.expectEqual(s.base + s.offset.scickdivcr, s.scickdivcr);
        try std.testing.expectEqual(s.base + s.offset.octackcr, s.octackcr);
        try std.testing.expectEqual(s.base + s.offset.moscwtcr, s.moscwtcr);
        try std.testing.expectEqual(s.base + s.offset.pllccr, s.pllccr);
        try std.testing.expectEqual(s.base + s.offset.rstsr1, s.rstsr1);
        try std.testing.expectEqual(s.base + s.offset.prcr, s.prcr);
        try std.testing.expectEqual(s.base + s.offset.lococr, s.lococr);
        try std.testing.expectEqual(s.base + s.offset.rstsr0, s.rstsr0);
        try std.testing.expectEqual(s.base + s.offset.syrstmsk0, s.syrstmsk0);
        try std.testing.expectEqual(s.base + s.offset.sosccr, s.sosccr);
    }

    test "seam symbols are non-empty pure ASCII identifiers" {
        const syms = [_][]const u8{
            tm.seam_symbols.reset_handler,
            tm.seam_symbols.stack_top,
            tm.seam_symbols.stack_size,
            tm.seam_symbols.ns_bss_start,
            tm.seam_symbols.ns_bss_end,
            tm.seam_symbols.ns_stack_top,
            tm.seam_symbols.ns_run_start,
            tm.seam_symbols.sgstubs_start,
            tm.seam_symbols.sgstubs_end,
            tm.seam_symbols.dfu_trigger,
            tm.seam_symbols.widget_debug_tree,
            tm.seam_symbols.tx_thread_current_ptr,
            tm.seam_symbols.tx_thread_created_ptr,
            tm.seam_symbols.tx_thread_created_count,
            tm.seam_symbols.txm_loaded_list_ptr,
            tm.seam_symbols.txm_memory_fault_info,
        };
        for (syms) |sym| {
            try std.testing.expect(sym.len > 0);
            for (sym) |ch| {
                try std.testing.expect(ch < 0x80);
                try std.testing.expect(std.ascii.isAlphanumeric(ch) or ch == '_');
            }
        }
    }

    test "Region.end widens to u64 without overflow at 4 GiB boundary" {
        const high = tm.board.Region{ .base = 0xFFFF_FFF0, .size = 0x20 };
        try std.testing.expectEqual(@as(u64, 0x1_0000_0010), high.end());

        const empty = tm.board.Region{ .base = 0x2200_0000, .size = 0 };
        try std.testing.expectEqual(@as(u64, 0x2200_0000), empty.end());

        const max_reg = tm.board.Region{ .base = std.math.maxInt(u32), .size = std.math.maxInt(u32) };
        try std.testing.expectEqual(
            @as(u64, std.math.maxInt(u32)) * 2,
            max_reg.end(),
        );
    }

    test "board physical regions are non-empty, 256B-aligned, pairwise disjoint, and NS aliases map cleanly" {
        inline for (.{ tm.board.ek_ra8d2, tm.board.ra8p1 }) |b| {
            const physical = [_]tm.board.Region{
                b.itcm,
                b.mram,
                b.ofs_cfg,
                b.ofs_otp,
                b.dtcm,
                b.sram,
                b.noinit,
                b.sdram,
            };
            for (physical, 0..) |r, i| {
                try std.testing.expect(r.size > 0);
                try std.testing.expectEqual(@as(u32, 0), r.base & 0xFF);
                try std.testing.expectEqual(@as(u32, 0), r.size & 0xFF);
                for (physical[i + 1 ..]) |other| {
                    const disjoint = (r.end() <= other.base) or (other.end() <= r.base);
                    try std.testing.expect(disjoint);
                }
            }
            // Non-Secure aliases sit at +idau_ns_alias_offset inside the physical banks.
            const ns_off: u64 = tm.bus.idau_ns_alias_offset;
            try std.testing.expect(b.ns_mram.base >= b.mram.base + ns_off);
            try std.testing.expect(b.ns_mram.end() <= b.mram.end() + ns_off);
            try std.testing.expect(b.ns_sram.base >= b.sram.base + ns_off);
            try std.testing.expect(b.ns_sram.end() <= @as(u64, tm.device.mem.sram_base) + tm.device.mem.sram_size + ns_off);
        }
    }

    test "SYSC offsets are pairwise distinct within 4 KiB window and reside in Secure peripheral bus" {
        const s = tm.sysc;
        const offsets = [_]u16{
            s.offset.vscr,
            s.offset.sckdivcr,
            s.offset.pllcr,
            s.offset.oscsf,
            s.offset.pllccr2,
            s.offset.scickdivcr,
            s.offset.octackcr,
            s.offset.moscwtcr,
            s.offset.pllccr,
            s.offset.rstsr1,
            s.offset.prcr,
            s.offset.lococr,
            s.offset.rstsr0,
            s.offset.syrstmsk0,
            s.offset.sosccr,
        };
        for (offsets, 0..) |off, i| {
            try std.testing.expect(off < 0x1000);
            const addr = s.base + off;
            try std.testing.expect(addr >= tm.bus.periph_base and addr < tm.bus.periph_ns_base);
            for (offsets[i + 1 ..]) |other| {
                try std.testing.expect(off != other);
            }
        }
        try std.testing.expect(@backingInt(tm.device.DeviceId.ra8d2) != @backingInt(tm.device.DeviceId.ra8p1));
    }

    test "seam symbols are pairwise distinct valid C/ELF identifiers" {
        const syms = [_][]const u8{
            tm.seam_symbols.reset_handler,
            tm.seam_symbols.stack_top,
            tm.seam_symbols.stack_size,
            tm.seam_symbols.ns_bss_start,
            tm.seam_symbols.ns_bss_end,
            tm.seam_symbols.ns_stack_top,
            tm.seam_symbols.ns_run_start,
            tm.seam_symbols.sgstubs_start,
            tm.seam_symbols.sgstubs_end,
            tm.seam_symbols.dfu_trigger,
            tm.seam_symbols.widget_debug_tree,
            tm.seam_symbols.tx_thread_current_ptr,
            tm.seam_symbols.tx_thread_created_ptr,
            tm.seam_symbols.tx_thread_created_count,
            tm.seam_symbols.txm_loaded_list_ptr,
            tm.seam_symbols.txm_memory_fault_info,
        };
        for (syms, 0..) |sym, i| {
            try std.testing.expect(std.ascii.isAlphabetic(sym[0]) or sym[0] == '_');
            for (syms[i + 1 ..]) |other| {
                try std.testing.expect(!std.mem.eql(u8, sym, other));
            }
        }
    }
};
