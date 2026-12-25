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

    test "Region.contains handles empty regions, exact edges, and 4 GiB boundary without overflow" {
        const empty = tm.board.Region{ .base = 0x2200_0000, .size = 0 };
        try std.testing.expect(!empty.contains(0x2200_0000));
        try std.testing.expect(!empty.contains(0x2200_0001));

        const sram = tm.board.ek_ra8d2.sram;
        try std.testing.expect(!sram.contains(sram.base - 1));
        try std.testing.expect(sram.contains(sram.base));
        try std.testing.expect(sram.contains(sram.base + sram.size - 1));
        try std.testing.expect(!sram.contains(sram.base + sram.size));

        const top = tm.board.Region{ .base = 0xFFFF_FFF0, .size = 0x10 };
        try std.testing.expect(!top.contains(0xFFFF_FFEF));
        try std.testing.expect(top.contains(0xFFFF_FFF0));
        try std.testing.expect(top.contains(std.math.maxInt(u32)));
    }

    test "Region.containsRange rejects empty regions, off-by-one overrun, and u32 wraparound" {
        const empty = tm.board.Region{ .base = 0x2000_0000, .size = 0 };
        try std.testing.expect(!empty.containsRange(0x2000_0000, 0));
        try std.testing.expect(!empty.containsRange(0x2000_0000, 1));

        const r = tm.board.Region{ .base = 0x2200_0000, .size = 0x1000 };
        try std.testing.expect(r.containsRange(0x2200_0000, 0));
        try std.testing.expect(r.containsRange(0x2200_0FFF, 0));
        try std.testing.expect(!r.containsRange(0x2200_1000, 0));
        try std.testing.expect(r.containsRange(0x2200_0000, 0x1000));
        try std.testing.expect(!r.containsRange(0x2200_0000, 0x1001));
        try std.testing.expect(!r.containsRange(0x2200_0001, 0x1000));
        try std.testing.expect(!r.containsRange(0x21FF_FFFF, 2));

        // u32 wraparound probe must never wrap back inside a region.
        try std.testing.expect(!r.containsRange(0x2200_0800, std.math.maxInt(u32)));
        const high = tm.board.Region{ .base = 0xFFFF_FFF0, .size = 0x10 };
        try std.testing.expect(high.containsRange(0xFFFF_FFF0, 0x10));
        try std.testing.expect(!high.containsRange(0xFFFF_FFF0, 0x11));
        try std.testing.expect(!high.containsRange(0xFFFF_FFF8, 0x10));
    }

    test "Region.overlaps is symmetric, excludes adjacent and empty regions, and handles 4 GiB boundary" {
        const a = tm.board.Region{ .base = 0x2200_0000, .size = 0x1000 };
        const adj = tm.board.Region{ .base = 0x2200_1000, .size = 0x1000 };
        const part = tm.board.Region{ .base = 0x2200_0FFF, .size = 0x1000 };
        const empty_in = tm.board.Region{ .base = 0x2200_0500, .size = 0 };

        try std.testing.expect(!a.overlaps(adj));
        try std.testing.expect(!adj.overlaps(a));
        try std.testing.expect(a.overlaps(part));
        try std.testing.expect(part.overlaps(a));
        try std.testing.expect(a.overlaps(a));
        try std.testing.expect(!a.overlaps(empty_in));
        try std.testing.expect(!empty_in.overlaps(a));
        try std.testing.expect(!empty_in.overlaps(empty_in));

        const top = tm.board.Region{ .base = 0xFFFF_FFF0, .size = 0x10 };
        const low = tm.board.Region{ .base = 0x0000_0000, .size = 0x1000 };
        try std.testing.expect(!top.overlaps(low));
        try std.testing.expect(top.overlaps(.{ .base = 0xFFFF_FFFF, .size = 1 }));
    }

    test "TrustZone physical SRAM/MRAM backing partitions and IDAU bit[28] alias invariants hold" {
        const ns_bit = tm.bus.idau_ns_alias_offset;
        inline for (.{ tm.board.ek_ra8d2, tm.board.ra8p1 }) |b| {
            // Secure regions keep IDAU bit[28] clear; Non-Secure aliases set IDAU bit[28].
            const secure_regs = [_]tm.board.Region{
                b.itcm, b.mram, b.ofs_cfg, b.ofs_otp, b.dtcm, b.sram, b.noinit, b.sdram,
            };
            for (secure_regs) |r| {
                try std.testing.expectEqual(@as(u32, 0), r.base & ns_bit);
            }
            try std.testing.expectEqual(ns_bit, b.ns_mram.base & ns_bit);
            try std.testing.expectEqual(ns_bit, b.ns_sram.base & ns_bit);

            // Physical backing of ns_sram is strictly disjoint from sram + noinit and sums to total user SRAM.
            const ns_sram_phys = tm.board.Region{
                .base = b.ns_sram.base - ns_bit,
                .size = b.ns_sram.size,
            };
            try std.testing.expect(!b.sram.overlaps(ns_sram_phys));
            try std.testing.expect(!b.noinit.overlaps(ns_sram_phys));
            try std.testing.expectEqual(b.noinit.end(), @as(u64, ns_sram_phys.base));
            try std.testing.expectEqual(
                @as(u64, tm.device.mem.sram_size),
                @as(u64, b.sram.size) + b.noinit.size + ns_sram_phys.size,
            );

            // Physical backing of ns_mram lies wholly inside mram and stays disjoint from OFS windows.
            const ns_mram_phys = tm.board.Region{
                .base = b.ns_mram.base - ns_bit,
                .size = b.ns_mram.size,
            };
            try std.testing.expect(b.mram.containsRange(ns_mram_phys.base, ns_mram_phys.size));
            try std.testing.expect(!b.ofs_cfg.overlaps(ns_mram_phys));
            try std.testing.expect(!b.ofs_otp.overlaps(ns_mram_phys));
        }
    }

    test "SoC top-level address map windows are pairwise disjoint across 4 GiB space" {
        const windows = [_]tm.board.Region{
            .{ .base = tm.device.mem.itcm_base, .size = tm.device.capacity.m85_itcm_bytes },
            .{ .base = tm.device.mem.mram_base, .size = tm.device.capacity.mram_bytes },
            .{ .base = tm.device.mem.dtcm_base, .size = tm.device.capacity.m85_dtcm_bytes },
            .{ .base = tm.device.mem.sram_base, .size = tm.device.capacity.user_sram_bytes },
            .{ .base = tm.bus.periph_base, .size = tm.bus.idau_ns_alias_offset },
            .{ .base = tm.bus.periph_ns_base, .size = tm.bus.idau_ns_alias_offset },
            .{ .base = tm.device.mem.sdram_base, .size = tm.board.ek_ra8d2.sdram.size },
            .{ .base = tm.device.mem.ospi_cs0_base, .size = 0x1000_0000 },
            .{ .base = tm.device.mem.ospi_cs1_base, .size = 0x1000_0000 },
            .{ .base = tm.bus.core_ppb_base, .size = 0x0010_0000 },
        };
        for (windows, 0..) |w, i| {
            for (windows[i + 1 ..]) |other| {
                try std.testing.expect(!w.overlaps(other));
            }
        }
    }

    test "Armv8-M PPB, SCS, and security controller bases match architectural offsets" {
        const ppb = tm.board.Region{ .base = tm.bus.core_ppb_base, .size = 0x0010_0000 };
        const ppb_addrs = [_]u32{
            tm.bus.core_itm_base,
            tm.bus.core_dwt_base,
            tm.bus.core_fpb_base,
            tm.bus.core_scs_base,
            tm.bus.core_itns_base,
            tm.bus.core_scb_base,
            tm.bus.core_dcb_base,
            tm.bus.core_scs_ns_base,
            tm.bus.core_scb_ns_base,
        };
        for (ppb_addrs) |addr| {
            try std.testing.expect(ppb.contains(addr));
            try std.testing.expectEqual(@as(u32, 0), addr & 0x3);
        }
        try std.testing.expectEqual(tm.bus.core_scs_base + 0x380, tm.bus.core_itns_base);
        try std.testing.expectEqual(tm.bus.core_scs_base + 0xD00, tm.bus.core_scb_base);
        try std.testing.expectEqual(tm.bus.core_scs_base + 0xDF0, tm.bus.core_dcb_base);

        // Security attribution controllers sit in Secure peripheral bus and stay disjoint from SYSC.
        const periph_s = tm.board.Region{ .base = tm.bus.periph_base, .size = tm.bus.idau_ns_alias_offset };
        const sysc_win = tm.board.Region{ .base = tm.sysc.base, .size = 0x1000 };
        for ([_]u32{ tm.bus.cpscu_base, tm.bus.pscu_base }) |ctrl| {
            try std.testing.expect(periph_s.contains(ctrl));
            try std.testing.expectEqual(@as(u32, 0), ctrl & 0xFFF);
            try std.testing.expect(!sysc_win.contains(ctrl));
        }
    }

    test "DeviceId enum decoding rejects unknown IDs and all cache/TCM capacities are powers of two" {
        try std.testing.expectEqual(tm.device.DeviceId.ra8d2, std.enums.fromInt(tm.device.DeviceId, 0x8D2).?);
        try std.testing.expectEqual(tm.device.DeviceId.ra8p1, std.enums.fromInt(tm.device.DeviceId, 0x8F1).?);
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), std.enums.fromInt(tm.device.DeviceId, 0));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), std.enums.fromInt(tm.device.DeviceId, 0xFFFF));

        const cap = tm.device.capacity;
        const pow2_caps = [_]u32{
            cap.mram_bytes,
            cap.m85_itcm_bytes,
            cap.m85_dtcm_bytes,
            cap.m85_icache_bytes,
            cap.m85_dcache_bytes,
            cap.m33_ctcm_bytes,
            cap.m33_stcm_bytes,
            cap.m33_ccache_bytes,
            cap.m33_scache_bytes,
            cap.sram_island_bytes,
        };
        for (pow2_caps) |c| {
            try std.testing.expect(c > 0 and std.math.isPowerOfTwo(c));
        }
    }

    test "comptime reflection verifies every exported SYSC offset and seam symbol is checked and unique" {
        const offset_decls = comptime @typeInfo(tm.sysc.offset).@"struct".decl_names;
        var seen_offsets: [offset_decls.len]u16 = undefined;
        inline for (offset_decls, 0..) |name, i| {
            const off: u16 = @field(tm.sysc.offset, name);
            const derived: u32 = @field(tm.sysc, name);
            try std.testing.expect(off < 0x1000);
            try std.testing.expectEqual(tm.sysc.base + off, derived);
            try std.testing.expect(derived + tm.bus.idau_ns_alias_offset >= tm.bus.periph_ns_base);
            seen_offsets[i] = off;
        }
        for (seen_offsets, 0..) |off, i| {
            for (seen_offsets[i + 1 ..]) |other| {
                try std.testing.expect(off != other);
            }
        }

        const sym_decls = comptime @typeInfo(tm.seam_symbols).@"struct".decl_names;
        var seen_syms: [sym_decls.len][]const u8 = undefined;
        inline for (sym_decls, 0..) |name, i| {
            const sym: []const u8 = @field(tm.seam_symbols, name);
            try std.testing.expect(sym.len > 0);
            try std.testing.expect(std.ascii.isAlphabetic(sym[0]) or sym[0] == '_');
            for (sym) |ch| {
                try std.testing.expect(ch < 0x80);
                try std.testing.expect(std.ascii.isAlphanumeric(ch) or ch == '_');
            }
            seen_syms[i] = sym;
        }
        for (seen_syms, 0..) |sym, i| {
            for (seen_syms[i + 1 ..]) |other| {
                try std.testing.expect(!std.mem.eql(u8, sym, other));
            }
        }
    }
};
