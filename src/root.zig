//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Pure-Zig target model for the RA8D2 / RA8P1 / RA8E1 / RA4T1 firmware and host tooling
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
        try std.testing.expectEqual(tm.board.ek_ra8d2, tm.board.ra8p1);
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

    test "SYSC PRCR and RA4T1 register offsets distinguish RA8 from RA4T1" {
        const s = tm.sysc;
        // RA8 family: PRCR at 0x3FA (0x4001_E3FA).
        try std.testing.expectEqual(@as(u16, 0x3FA), s.offset.prcr);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.prcr);
        for ([_]tm.device.DeviceId{ .ra8d2, .ra8p1, .ra8e1 }) |id| {
            try std.testing.expectEqual(@as(u16, 0x3FA), s.prcrOffsetFor(id));
            try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.prcrFor(id));
        }

        // RA4T1: PRCR at 0x3FE (0x4001_E3FE), PRCRN at 0x3FA (0x4001_E3FA).
        try std.testing.expectEqual(@as(u16, 0x3FE), s.ra4t1.offset.prcr);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FE), s.ra4t1.prcr);
        try std.testing.expectEqual(@as(u16, 0x3FA), s.ra4t1.offset.prcrn);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.ra4t1.prcrn);
        try std.testing.expectEqual(@as(u16, 0x3FE), s.prcrOffsetFor(.ra4t1));
        try std.testing.expectEqual(@as(u32, 0x4001_E3FE), s.prcrFor(.ra4t1));

        // Verify every RA4T1 offset is unique, within window, and matches derived address.
        const ra4_decls = comptime @typeInfo(s.ra4t1.offset).@"struct".decl_names;
        var seen: [ra4_decls.len]u16 = undefined;
        inline for (ra4_decls, 0..) |name, i| {
            const off: u16 = @field(s.ra4t1.offset, name);
            const derived: u32 = @field(s.ra4t1, name);
            try std.testing.expect(off < s.window_size);
            try std.testing.expectEqual(s.base + off, derived);
            seen[i] = off;
        }
        for (seen, 0..) |off, i| {
            for (seen[i + 1 ..]) |other| {
                try std.testing.expect(off != other);
            }
        }
    }

    test "seam symbols are non-empty pure ASCII identifiers" {
        for (tm.seam_symbols.all) |sym| {
            try std.testing.expect(sym.len > 0);
            try std.testing.expect(tm.seam_symbols.isValidIdentifier(sym));
            try std.testing.expect(tm.seam_symbols.isCanonical(sym));
        }
    }

    test "Region.end widens to u64 without overflow at 4 GiB boundary" {
        const high = tm.board.Region{ .base = 0xFFFF_FFF0, .size = 0x20 };
        try std.testing.expectEqual(@as(u64, 0x1_0000_0010), high.end());
        try std.testing.expect(!high.isValid32());

        const empty = tm.board.Region{ .base = 0x2200_0000, .size = 0 };
        try std.testing.expectEqual(@as(u64, 0x2200_0000), empty.end());
        try std.testing.expect(empty.isEmpty());
        try std.testing.expect(empty.isValid32());

        const max_reg = tm.board.Region{ .base = std.math.maxInt(u32), .size = std.math.maxInt(u32) };
        try std.testing.expectEqual(@as(u64, std.math.maxInt(u32)) * 2, max_reg.end());
        try std.testing.expect(!max_reg.isValid32());
    }

    test "board physical regions are non-empty, 256B-aligned, pairwise disjoint, and NS aliases map cleanly" {
        inline for (.{ tm.board.ek_ra8d2, tm.board.ra8p1 }) |b| {
            try b.validate();
            const physical = b.physicalRegions();
            for (physical, 0..) |r, i| {
                try std.testing.expect(!r.isEmpty());
                try std.testing.expect(r.isValid32());
                try std.testing.expect(r.isAligned(tm.board.min_region_alignment));
                for (physical[i + 1 ..]) |other| {
                    try std.testing.expect(!r.overlaps(other));
                }
            }
            const ns_off: u64 = tm.bus.idau_ns_alias_offset;
            try std.testing.expect(b.ns_mram.base >= b.mram.base + ns_off);
            try std.testing.expect(b.ns_mram.end() <= b.mram.end() + ns_off);
            try std.testing.expect(b.ns_sram.base >= b.sram.base + ns_off);
            try std.testing.expect(b.ns_sram.end() <= @as(u64, tm.device.mem.sram_base) + tm.device.mem.sram_size + ns_off);
        }
    }

    test "SYSC offsets are pairwise distinct within 4 KiB window and reside in Secure peripheral bus" {
        const s = tm.sysc;
        const offset_decls = comptime @typeInfo(s.offset).@"struct".decl_names;
        var seen_offsets: [offset_decls.len]u16 = undefined;
        inline for (offset_decls, 0..) |name, i| {
            const off: u16 = @field(s.offset, name);
            const derived: u32 = @field(s, name);
            try std.testing.expect(off < s.window_size);
            try std.testing.expectEqual(s.base + off, derived);
            try std.testing.expect(derived >= tm.bus.periph_base and derived < tm.bus.periph_ns_base);
            seen_offsets[i] = off;
        }
        for (seen_offsets, 0..) |off, i| {
            for (seen_offsets[i + 1 ..]) |other| {
                try std.testing.expect(off != other);
            }
        }
        try std.testing.expect(tm.device.DeviceId.ra8d2.raw() != tm.device.DeviceId.ra8p1.raw());
    }

    test "seam symbols are pairwise distinct and catalog covers every string decl" {
        for (tm.seam_symbols.all, 0..) |sym, i| {
            try std.testing.expect(tm.seam_symbols.isValidIdentifier(sym));
            for (tm.seam_symbols.all[i + 1 ..]) |other| {
                try std.testing.expect(!std.mem.eql(u8, sym, other));
            }
        }

        const sym_decls = comptime @typeInfo(tm.seam_symbols).@"struct".decl_names;
        comptime var string_decl_count: usize = 0;
        inline for (sym_decls) |name| {
            const val = @field(tm.seam_symbols, name);
            const ti = @typeInfo(@TypeOf(val));
            const is_str_lit = ti == .pointer and ti.pointer.size == .one and
                @typeInfo(ti.pointer.child) == .array and
                @typeInfo(ti.pointer.child).array.child == u8;
            if (is_str_lit) {
                string_decl_count += 1;
                const sym: []const u8 = val;
                try std.testing.expect(tm.seam_symbols.isValidIdentifier(sym));
                try std.testing.expect(tm.seam_symbols.isCanonical(sym));
            }
        }
        try std.testing.expectEqual(string_decl_count, tm.seam_symbols.all.len);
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
        try std.testing.expect(top.isValid32());
        try std.testing.expect(!top.contains(0xFFFF_FFEF));
        try std.testing.expect(top.contains(0xFFFF_FFF0));
        try std.testing.expect(top.contains(std.math.maxInt(u32)));
    }

    test "Region.isAligned checks power-of-two alignments on base and size" {
        const sram = tm.board.ek_ra8d2.sram;
        try std.testing.expect(sram.isAligned(1));
        try std.testing.expect(sram.isAligned(256));
        try std.testing.expect(!sram.isAligned(0));
        try std.testing.expect(!sram.isAligned(3));
        try std.testing.expect(!sram.isAligned(255));
        try std.testing.expect(!sram.isAligned(std.math.maxInt(u32)));
        try std.testing.expect(!sram.isAligned(0x1000)); // size 0x000F_FF00 is not 4 KiB aligned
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
            for (b.physicalRegions()) |r| {
                try std.testing.expectEqual(@as(u32, 0), r.base & ns_bit);
            }
            try std.testing.expectEqual(ns_bit, b.ns_mram.base & ns_bit);
            try std.testing.expectEqual(ns_bit, b.ns_sram.base & ns_bit);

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

            const ns_mram_phys = tm.board.Region{
                .base = b.ns_mram.base - ns_bit,
                .size = b.ns_mram.size,
            };
            try std.testing.expect(@as(u64, ns_mram_phys.base) >= b.mram.base and ns_mram_phys.end() <= b.mram.end());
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
            .{ .base = tm.bus.core_ppb_base, .size = tm.bus.ppb_window_size },
        };
        for (windows, 0..) |w, i| {
            try std.testing.expect(w.isValid32());
            for (windows[i + 1 ..]) |other| {
                try std.testing.expect(!w.overlaps(other));
            }
        }
    }

    test "Armv8-M PPB, SCS, and security controller bases match architectural offsets" {
        const ppb = tm.board.Region{ .base = tm.bus.core_ppb_base, .size = tm.bus.ppb_window_size };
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

        const periph_s = tm.board.Region{ .base = tm.bus.periph_base, .size = tm.bus.idau_ns_alias_offset };
        const sysc_win = tm.board.Region{ .base = tm.sysc.base, .size = tm.sysc.window_size };
        for ([_]u32{ tm.bus.cpscu_base, tm.bus.pscu_base }) |ctrl| {
            try std.testing.expect(periph_s.contains(ctrl));
            try std.testing.expectEqual(@as(u32, 0), ctrl & 0xFFF);
            try std.testing.expect(!sysc_win.contains(ctrl));
        }
    }

    test "DeviceId decoding rejects all unknown u16 values and all cache/TCM capacities are powers of two" {
        try std.testing.expectEqual(@as(?tm.device.DeviceId, .ra8d2), std.enums.fromInt(tm.device.DeviceId, 0x8D2));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, .ra8p1), std.enums.fromInt(tm.device.DeviceId, 0x8F1));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), std.enums.fromInt(tm.device.DeviceId, 0));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), std.enums.fromInt(tm.device.DeviceId, 0xFFFF));

        var valid_count: usize = 0;
        for (0..65536) |raw_val| {
            const raw_u16: u16 = @intCast(raw_val);
            if (tm.device.DeviceId.fromRaw(raw_u16)) |dev_id| {
                try std.testing.expectEqual(raw_u16, dev_id.raw());
                try std.testing.expectEqual(@as(?tm.device.DeviceId, dev_id), tm.device.DeviceId.parseName(dev_id.name()));
                valid_count += 1;
            }
        }
        try std.testing.expectEqual(@as(usize, 4), valid_count);

        const bad_names = [_][]const u8{
            "",
            "RA8D2",
            "Ra8p1",
            "ra8d2 ",
            " ra8d2",
            "ra8d2\x00",
            "ra8d1",
            "ra8m1",
            "ek_ra8d2",
        };
        for (bad_names) |bad| {
            try std.testing.expectEqual(@as(?tm.device.DeviceId, null), tm.device.DeviceId.parseName(bad));
        }

        const cap = tm.device.capacity;
        for ([_]u32{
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
        }) |c| {
            try std.testing.expect(c > 0 and std.math.isPowerOfTwo(c));
        }
    }

    test "BoardMemmap.validate rejects every malformed schema variant and fromDeviceId maps canonically" {
        const d2_map = tm.board.BoardMemmap.fromDeviceId(.ra8d2) orelse return error.TestUnexpectedResult;
        const p1_map = tm.board.BoardMemmap.fromDeviceId(.ra8p1) orelse return error.TestUnexpectedResult;
        try d2_map.validate();
        try p1_map.validate();
        try std.testing.expectEqual(tm.board.ek_ra8d2, d2_map);
        try std.testing.expectEqual(tm.board.ra8p1, p1_map);
        try std.testing.expectEqual(@as(?tm.board.BoardMemmap, null), tm.board.BoardMemmap.fromDeviceId(.ra8e1));
        try std.testing.expectEqual(@as(?tm.board.BoardMemmap, null), tm.board.BoardMemmap.fromDeviceId(.ra4t1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, tm.board.fpb_ra8e1), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8e1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, tm.board.fpb_ra4t1), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra4t1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, null), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8d2));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, null), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8p1));

        // 1. EmptyRegion
        var bad = tm.board.ek_ra8d2;
        bad.noinit.size = 0;
        try std.testing.expectError(tm.board.ValidationError.EmptyRegion, bad.validate());

        // 2. AddressSpaceOverflow
        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = 0xFFFF_FF00, .size = 0x200 };
        try std.testing.expectError(tm.board.ValidationError.AddressSpaceOverflow, bad.validate());

        // 3. UnalignedRegion (base & size)
        bad = tm.board.ek_ra8d2;
        bad.itcm.base = 0x0000_0080;
        try std.testing.expectError(tm.board.ValidationError.UnalignedRegion, bad.validate());
        bad = tm.board.ek_ra8d2;
        bad.itcm.size = 0x0001_0004;
        try std.testing.expectError(tm.board.ValidationError.UnalignedRegion, bad.validate());

        // 4. InvalidSecureAliasBit
        bad = tm.board.ek_ra8d2;
        bad.itcm.base = 0x1000_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidSecureAliasBit, bad.validate());

        // 5. OverlappingPhysicalRegions
        bad = tm.board.ek_ra8d2;
        bad.ofs_cfg = .{ .base = bad.mram.base + 0x1000, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlappingPhysicalRegions, bad.validate());

        // 6. InvalidNoinitPlacement (gap between sram and noinit)
        bad = tm.board.ek_ra8d2;
        bad.sram.size -= 0x100;
        try std.testing.expectError(tm.board.ValidationError.InvalidNoinitPlacement, bad.validate());

        // 7. InvalidNsAliasBit (bit[28] clear or >= 0x6000_0000)
        bad = tm.board.ek_ra8d2;
        bad.ns_mram.base = 0x0208_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsAliasBit, bad.validate());
        bad = tm.board.ek_ra8d2;
        bad.ns_sram.base = 0x7210_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsAliasBit, bad.validate());

        // 8. InvalidNsMramBacking (extends past mram)
        bad = tm.board.ek_ra8d2;
        bad.ns_mram.size = 0x0009_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsMramBacking, bad.validate());

        // 9. InvalidNsSramBacking (gap after noinit or overlaps sram)
        bad = tm.board.ek_ra8d2;
        bad.ns_sram.base += 0x1000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());
        bad = tm.board.ek_ra8d2;
        bad.ns_sram.base = 0x320F_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());
    }

    test "BoardMemmap.validate rejects ns_sram and silicon bank capacity overruns" {
        // ns_sram overrunning silicon SRAM upper bound by 256 B or into peripheral space.
        var bad = tm.board.ek_ra8d2;
        bad.ns_sram.size += tm.board.min_region_alignment;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.ns_sram.size = 0x0020_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());

        // ns_sram physical backing overlapping another physical region.
        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = 0x2214_0000, .size = 0x0001_0000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());

        // MRAM, ITCM, DTCM, and SRAM/NOINIT exceeding silicon windows.
        bad = tm.board.ek_ra8d2;
        bad.mram.size = tm.device.capacity.mram_bytes + 0x1000;
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.itcm.size = tm.device.capacity.m85_itcm_bytes + 0x1000;
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.dtcm.size = tm.device.capacity.m85_dtcm_bytes + 0x1000;
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sram.base = tm.device.mem.sram_base - 0x1000;
        bad.noinit.base = @intCast(bad.sram.end());
        bad.ns_sram.base = @as(u32, @intCast(bad.noinit.end())) + tm.bus.idau_ns_alias_offset;
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sram.size = tm.device.capacity.user_sram_bytes;
        bad.noinit.base = @intCast(bad.sram.end());
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());
    }

    test "seam_symbols validators reject invalid identifiers and non-canonical names" {
        const bad_ids = [_][]const u8{
            "",
            "0_starts_with_digit",
            "has-hyphen",
            "has.dot",
            "has space",
            "nul\x00byte",
            "non_ascii_\x80",
            "non_ascii_\xFF",
            "$dollar",
        };
        for (bad_ids) |bad| {
            try std.testing.expect(!tm.seam_symbols.isValidIdentifier(bad));
            try std.testing.expect(!tm.seam_symbols.isCanonical(bad));
        }
        try std.testing.expect(tm.seam_symbols.isValidIdentifier("valid_C_ident_42"));
        try std.testing.expect(!tm.seam_symbols.isCanonical("valid_C_ident_42"));
        try std.testing.expect(!tm.seam_symbols.isCanonical("reset_handler"));
        try std.testing.expect(!tm.seam_symbols.isCanonical("Reset_Handler_extra"));
    }

    test "PRNG property sweep preserves Region.overlaps symmetry across full u32 space" {
        var prng = std.Random.DefaultPrng.init(0x5241_3854_4D00_0001);
        const rand = prng.random();
        const edges = [_]u32{ 0, 1, 0xFF, 0x100, 0x7FFF_FFFF, 0x8000_0000, 0xFFFF_FF00, 0xFFFF_FFFE, 0xFFFF_FFFF };

        for (0..2000) |iter| {
            const a = tm.board.Region{
                .base = if (iter % 5 == 0) edges[rand.uintLessThan(usize, edges.len)] else rand.int(u32),
                .size = if (iter % 4 == 0) edges[rand.uintLessThan(usize, edges.len)] else rand.int(u32),
            };
            const b = tm.board.Region{
                .base = if (iter % 7 == 0) edges[rand.uintLessThan(usize, edges.len)] else rand.int(u32),
                .size = if (iter % 6 == 0) edges[rand.uintLessThan(usize, edges.len)] else rand.int(u32),
            };
            try std.testing.expectEqual(a.overlaps(b), b.overlaps(a));
            if (a.isEmpty() or b.isEmpty()) {
                try std.testing.expect(!a.overlaps(b));
            }
        }
    }

    test "DeviceId covers all 4 MCUs with architecture helpers and safe decoding" {
        const cases = [_]struct {
            id: tm.device.DeviceId,
            raw: u16,
            name: []const u8,
            cores: u8,
            m85: bool,
            m33: bool,
            npu: bool,
        }{
            .{ .id = .ra8d2, .raw = 0x8D2, .name = "ra8d2", .cores = 2, .m85 = true, .m33 = true, .npu = false },
            .{ .id = .ra8p1, .raw = 0x8F1, .name = "ra8p1", .cores = 2, .m85 = true, .m33 = true, .npu = true },
            .{ .id = .ra8e1, .raw = 0x8E1, .name = "ra8e1", .cores = 1, .m85 = true, .m33 = false, .npu = false },
            .{ .id = .ra4t1, .raw = 0x471, .name = "ra4t1", .cores = 1, .m85 = false, .m33 = true, .npu = false },
        };
        for (cases) |c| {
            try std.testing.expectEqual(c.raw, c.id.raw());
            try std.testing.expectEqual(@as(?tm.device.DeviceId, c.id), tm.device.DeviceId.fromRaw(c.raw));
            try std.testing.expectEqualStrings(c.name, c.id.name());
            try std.testing.expectEqual(@as(?tm.device.DeviceId, c.id), tm.device.DeviceId.parseName(c.name));
            try std.testing.expectEqual(c.cores, c.id.coreCount());
            try std.testing.expectEqual(c.m85, c.id.hasM85());
            try std.testing.expectEqual(c.m33, c.id.hasM33());
            try std.testing.expectEqual(c.npu, c.id.hasNpu());
        }
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), tm.device.DeviceId.fromRaw(0x0000));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), tm.device.DeviceId.fromRaw(0x8E2));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), tm.device.DeviceId.parseName("RA8E1"));
        try std.testing.expectEqual(@as(?tm.device.DeviceId, null), tm.device.DeviceId.parseName("fpb-ra4t1"));
    }

    test "SingleCoreBoardMemmap pins FPB-RA8E1 and FPB-RA4T1 memory geometry" {
        const e1 = tm.board.fpb_ra8e1;
        try e1.validate();
        try std.testing.expectEqual(@as(u32, 0x0200_0000), e1.code_flash.base);
        try std.testing.expectEqual(@as(u32, 1024 * 1024), e1.code_flash.size);
        try std.testing.expectEqual(@as(u32, 0x2206_0000), e1.sram.base);
        try std.testing.expectEqual(@as(u32, 512 * 1024), e1.sram.size);
        try std.testing.expect(!e1.sram.contains(0x2200_0000));
        try std.testing.expectEqual(@as(u32, 0x2700_0000), e1.data_flash.base);
        try std.testing.expectEqual(@as(u32, 12 * 1024), e1.data_flash.size);
        const e1_itcm = e1.itcm orelse return error.TestUnexpectedResult;
        const e1_dtcm = e1.dtcm orelse return error.TestUnexpectedResult;
        const e1_stby = e1.standby_sram orelse return error.TestUnexpectedResult;
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0000_0000, .size = 16 * 1024 }, e1_itcm);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2000_0000, .size = 16 * 1024 }, e1_dtcm);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2600_0000, .size = 1024 }, e1_stby);

        const t1 = tm.board.fpb_ra4t1;
        try t1.validate();
        try std.testing.expectEqual(@as(u32, 0x0000_0000), t1.code_flash.base);
        try std.testing.expectEqual(@as(u32, 256 * 1024), t1.code_flash.size);
        try std.testing.expectEqual(@as(u32, 0x0800_0000), t1.data_flash.base);
        try std.testing.expectEqual(@as(u32, 4 * 1024), t1.data_flash.size);
        try std.testing.expectEqual(@as(u32, 0x2000_0000), t1.sram.base);
        try std.testing.expectEqual(@as(u32, 40 * 1024), t1.sram.size);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.itcm);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.dtcm);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.standby_sram);
    }

    test "SingleCoreBoardMemmap.validate rejects malformed mutations" {
        var empty_flash = tm.board.fpb_ra4t1;
        empty_flash.code_flash.size = 0;
        try std.testing.expectError(error.EmptyRegion, empty_flash.validate());

        var overflow = tm.board.fpb_ra4t1;
        overflow.sram = .{ .base = 0xFFFF_FF00, .size = 0x200 };
        try std.testing.expectError(error.AddressSpaceOverflow, overflow.validate());

        var unaligned = tm.board.fpb_ra8e1;
        unaligned.sram.base += 4;
        try std.testing.expectError(error.UnalignedRegion, unaligned.validate());

        var ns_bit = tm.board.fpb_ra8e1;
        ns_bit.sram.base |= tm.bus.idau_ns_alias_offset;
        try std.testing.expectError(error.InvalidSecureAliasBit, ns_bit.validate());

        var overlap = tm.board.fpb_ra8e1;
        overlap.dtcm = .{ .base = overlap.sram.base, .size = 0x1000 };
        try std.testing.expectError(error.OverlappingPhysicalRegions, overlap.validate());
    }
};
