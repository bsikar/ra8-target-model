//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Zig target model for the RA8D2 / RA8P1 / RA8E1 / RA4T1 firmware and
//! host tooling. Publishes board memory maps, SoC memory geometry, bus /
//! security-attribution / PPB bases, derived SYSC register addresses,
//! peripheral counts & MSTP tables, ICU/NVIC IRQ geometry & event numbers, and
//! canonical ELF / linker / RTOS seam symbol names.

pub const board = @import("board.zig");
pub const bus = @import("bus.zig");
pub const device = @import("device.zig");
pub const irq = @import("irq.zig");
pub const periph = @import("periph.zig");
pub const pinmux = @import("pinmux.zig");
pub const seam_symbols = @import("seam_symbols.zig");
pub const sysc = @import("sysc.zig");

fn refAllDeclsRecursive(comptime T: type) void {
    switch (@typeInfo(T)) {
        .@"struct" => |info| {
            inline for (info.decl_names) |name| {
                const val = @field(T, name);
                if (@TypeOf(val) == type) {
                    refAllDeclsRecursive(val);
                } else {
                    _ = &val;
                }
            }
        },
        .@"enum" => |info| {
            inline for (info.decl_names) |name| {
                const val = @field(T, name);
                _ = &val;
            }
        },
        else => {},
    }
}

test {
    @setEvalBranchQuota(200_000);
    refAllDeclsRecursive(board);
    refAllDeclsRecursive(bus);
    refAllDeclsRecursive(device);
    refAllDeclsRecursive(irq);
    refAllDeclsRecursive(periph);
    refAllDeclsRecursive(pinmux);
    refAllDeclsRecursive(seam_symbols);
    refAllDeclsRecursive(sysc);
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
        try std.testing.expectEqual(@as(u32, 0x4000_6000), tm.bus.icu_common_base);
        try std.testing.expectEqual(@as(u32, 0x4000_C000), tm.bus.icu_base);
        try std.testing.expectEqual(tm.bus.icu_base + 0x0300, tm.bus.icu_ielsr0);
        try std.testing.expectEqual(tm.bus.core_scs_ns_base, tm.bus.core_scs_base + tm.bus.scs_ns_alias_offset);
        try std.testing.expectEqual(tm.bus.core_scb_ns_base, tm.bus.core_scb_base + tm.bus.scs_ns_alias_offset);
        try std.testing.expectEqual(@as(u32, 0x1000), tm.bus.scs_window_size);
        try std.testing.expectEqual(@as(u32, 0xE010_0000), tm.bus.vendor_sys_base);
        try std.testing.expectEqual(
            @as(u64, tm.board.address_space_end),
            @as(u64, tm.bus.vendor_sys_base) + tm.bus.vendor_sys_window_size,
        );
        try std.testing.expectEqual(tm.bus.pscu_base + 0x04, tm.bus.pscu_psarb);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x08, tm.bus.pscu_psarc);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x0C, tm.bus.pscu_psard);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x10, tm.bus.pscu_psare);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x30, tm.bus.samon_cms);
        try std.testing.expectEqual(tm.bus.pscu_base + 0x3C, tm.bus.samon_sfs);
        try std.testing.expectEqual(@as(u32, 0x0018_0000), tm.bus.ra4t1.periph_window_size);
        try std.testing.expectEqual(@as(u32, 0x407E_0000), tm.bus.ra4t1.flbiu_base);
        try std.testing.expectEqual(@as(u32, 0x0002_0000), tm.bus.ra4t1.flbiu_window_size);
        try std.testing.expectEqual(tm.bus.ra4t1.pscu_base + 0x14, tm.bus.ra4t1.pscu_mssar);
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

    test "SYSC PRCR, RA8E1, and RA4T1 register offsets distinguish MCU families" {
        const s = tm.sysc;
        // RA8 family: PRCR at 0x3FA (0x4001_E3FA), PRCR_NS at 0x5001_E3FE (+0x3FE).
        try std.testing.expectEqual(@as(u16, 0x3FA), s.offset.prcr);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.prcr);
        try std.testing.expectEqual(@as(u16, 0x3FE), s.prcr_ns_offset);
        try std.testing.expectEqual(@as(u32, 0x5001_E3FE), s.prcr_ns);
        for ([_]tm.device.DeviceId{ .ra8d2, .ra8p1, .ra8e1 }) |id| {
            try std.testing.expectEqual(@as(u16, 0x3FA), s.prcrOffsetFor(id));
            try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.prcrFor(id));
            try std.testing.expectEqual(@as(?u32, 0x5001_E3FE), s.prcrNsFor(id));
        }

        // RA8E1: PLLCCR at 0x028 (distinct from RA8D2/RA8P1 0x0AC) and no VSCR.
        const ra8e1_decls = comptime @typeInfo(s.ra8e1.offset).@"struct".decl_names;
        var seen_e1: [ra8e1_decls.len]u16 = undefined;
        inline for (ra8e1_decls, 0..) |name, i| {
            const off: u16 = @field(s.ra8e1.offset, name);
            const derived: u32 = @field(s.ra8e1, name);
            try std.testing.expect(off < s.forDevice(.ra8e1).window_size);
            try std.testing.expectEqual(s.base + off, derived);
            seen_e1[i] = off;
        }
        for (seen_e1, 0..) |off, i| {
            for (seen_e1[i + 1 ..]) |other| {
                try std.testing.expect(off != other);
            }
        }

        // RA4T1: PRCR at 0x3FE (0x4001_E3FE), PRCRN at 0x3FA (0x4001_E3FA), no NS alias.
        try std.testing.expectEqual(@as(u16, 0x3FE), s.ra4t1.offset.prcr);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FE), s.ra4t1.prcr);
        try std.testing.expectEqual(@as(u16, 0x3FA), s.ra4t1.offset.prcrn);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FA), s.ra4t1.prcrn);
        try std.testing.expectEqual(@as(u16, 0x3FE), s.prcrOffsetFor(.ra4t1));
        try std.testing.expectEqual(@as(u32, 0x4001_E3FE), s.prcrFor(.ra4t1));
        try std.testing.expectEqual(@as(?u32, null), s.prcrNsFor(.ra4t1));

        // Verify every RA4T1 offset is unique, within RA4T1's 0x500 window, and matches derived address.
        const ra4_win = s.forDevice(.ra4t1).window_size;
        try std.testing.expectEqual(@as(u32, 0x500), ra4_win);
        const ra4_decls = comptime @typeInfo(s.ra4t1.offset).@"struct".decl_names;
        var seen: [ra4_decls.len]u16 = undefined;
        inline for (ra4_decls, 0..) |name, i| {
            const off: u16 = @field(s.ra4t1.offset, name);
            const derived: u32 = @field(s.ra4t1, name);
            try std.testing.expect(off < ra4_win);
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
            try std.testing.expect(b.ns_mram.base > b.mram.base + ns_off);
            try std.testing.expect(b.ns_mram.end() <= b.mram.end() + ns_off);
            try std.testing.expect(b.ns_sram.base >= b.sram.base + ns_off);
            try std.testing.expect(b.ns_sram.end() <= @as(u64, tm.device.mem.sram_base) + tm.device.capacity.user_sram_bytes + ns_off);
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
                @as(u64, tm.device.capacity.user_sram_bytes),
                @as(u64, b.sram.size) + b.noinit.size + ns_sram_phys.size,
            );

            const ns_mram_phys = tm.board.Region{
                .base = b.ns_mram.base - ns_bit,
                .size = b.ns_mram.size,
            };
            try std.testing.expect(@as(u64, ns_mram_phys.base) > b.mram.base and ns_mram_phys.end() <= b.mram.end());
            try std.testing.expect(!b.ofs_cfg.overlaps(ns_mram_phys));
            try std.testing.expect(!b.ofs_otp.overlaps(ns_mram_phys));
        }
    }

    test "SoC top-level address map windows are pairwise disjoint across 4 GiB space" {
        const windows = [_]tm.board.Region{
            .{ .base = tm.device.mem.itcm_base, .size = tm.device.capacity.m85_itcm_bytes },
            .{ .base = tm.device.mem.mram_base, .size = tm.device.capacity.mram_bytes },
            .{ .base = tm.device.capacity.extra_mram_base, .size = tm.device.capacity.extra_mram_window_bytes },
            .{ .base = tm.device.mem.dtcm_base, .size = tm.device.capacity.m85_dtcm_bytes },
            .{ .base = tm.device.mem.sram_base, .size = tm.device.capacity.user_sram_bytes },
            .{ .base = tm.bus.periph_base, .size = tm.bus.idau_ns_alias_offset },
            .{ .base = tm.bus.periph_ns_base, .size = tm.bus.idau_ns_alias_offset },
            .{ .base = tm.device.mem.sdram_base, .size = tm.device.capacity.sdram_window_bytes },
            .{ .base = tm.device.mem.ospi_cs0_base, .size = tm.device.capacity.ospi_cs_window_bytes },
            .{ .base = tm.device.mem.ospi_cs1_base, .size = tm.device.capacity.ospi_cs_window_bytes },
            .{ .base = tm.bus.core_ppb_base, .size = tm.bus.ppb_window_size },
            .{ .base = tm.bus.vendor_sys_base, .size = tm.bus.vendor_sys_window_size },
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
        for ([_]u32{ tm.bus.cpscu_base, tm.bus.pscu_base, tm.bus.icu_common_base, tm.bus.icu_base }) |ctrl| {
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
        try d2_map.validateForDevice(.ra8d2);
        try p1_map.validateForDevice(.ra8p1);
        try std.testing.expectEqual(tm.board.ek_ra8d2, d2_map);
        try std.testing.expectEqual(tm.board.ra8p1, p1_map);
        try std.testing.expectEqual(@as(?tm.board.BoardMemmap, null), tm.board.BoardMemmap.fromDeviceId(.ra8e1));
        try std.testing.expectEqual(@as(?tm.board.BoardMemmap, null), tm.board.BoardMemmap.fromDeviceId(.ra4t1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, tm.board.fpb_ra8e1), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8e1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, tm.board.fpb_ra4t1), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra4t1));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, null), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8d2));
        try std.testing.expectEqual(@as(?tm.board.SingleCoreBoardMemmap, null), tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8p1));
        try std.testing.expectError(tm.board.ValidationError.UnsupportedDevice, d2_map.validateForDevice(.ra8e1));
        try std.testing.expectError(tm.board.ValidationError.UnsupportedDevice, d2_map.validateForDevice(.ra4t1));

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

        // 8. InvalidNsMramBacking (extends past mram or consumes Secure reset vectors at mram.base)
        bad = tm.board.ek_ra8d2;
        bad.ns_mram.size = 0x0009_0000;
        try std.testing.expectError(tm.board.ValidationError.InvalidNsMramBacking, bad.validate());
        bad = tm.board.ek_ra8d2;
        bad.ns_mram = .{ .base = 0x1200_0000, .size = 0x0010_0000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidNsMramBacking, bad.validate());

        // 9. InvalidNsSramBacking (overlaps sram/noinit or starts below noinit.end())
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

    test "validate catches bit-28 crossings, allows OSPI CS1 0x9000_0000, and blocks MMIO/PPB/Vendor_SYS overlap" {
        // 1. Region starting with bit 28 = 0 whose r.end() - 1 crosses into bit 28 = 1.
        var bad = tm.board.ek_ra8d2;
        bad.ofs_cfg = .{ .base = 0x0FFF_F000, .size = 0x2000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidSecureAliasBit, bad.validate());

        // 2. Region spanning completely across an IDAU NS band (both base & end-1 have bit 28 = 0).
        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = 0x2F00_0000, .size = 0x1200_0000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidSecureAliasBit, bad.validate());

        // 3. NS alias region crossing out of its IDAU bit-28 band.
        bad = tm.board.ek_ra8d2;
        bad.ns_mram = .{ .base = 0x1FFF_F000, .size = 0x2000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidNsAliasBit, bad.validate());

        // 4. Valid OSPI CS0 (0x8000_0000) and CS1 (0x9000_0000, bit 28 = 1 above 0x6000_0000) MUST pass!
        var with_ospi = tm.board.ek_ra8d2;
        with_ospi.ospi_cs0 = .{ .base = 0x8000_0000, .size = 64 * 1024 * 1024 };
        with_ospi.ospi_cs1 = .{ .base = 0x9000_0000, .size = 64 * 1024 * 1024 };
        try with_ospi.validate();

        // 5. ofs_cfg, ofs_otp, and sdram overlapping R_SYSTEM (0x4001_E000), PPB (0xE000_0000), or Vendor_SYS (0xE010_0000).
        bad = tm.board.ek_ra8d2;
        bad.ofs_cfg = .{ .base = tm.sysc.base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.ofs_otp = .{ .base = tm.sysc.base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = tm.sysc.base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = tm.bus.core_ppb_base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = tm.bus.vendor_sys_base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, bad.validate());

        // 6. ofs_cfg / ofs_otp / sdram / ospi_cs0 / ospi_cs1 outside architectural windows.
        bad = tm.board.ek_ra8d2;
        bad.ofs_cfg = .{ .base = 0x0310_0000, .size = 0x800 };
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.sdram = .{ .base = 0x6800_0000, .size = 0x1000_0000 }; // > 128 MiB SDRAM window
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        bad = tm.board.ek_ra8d2;
        bad.ospi_cs1 = .{ .base = 0x8000_0000, .size = 0x1000 }; // wrong CS window
        try std.testing.expectError(tm.board.ValidationError.ExceedsSiliconCapacity, bad.validate());

        // 7. SingleCoreBoardMemmap catches bit-28 end-crossing, MMIO, and Vendor_SYS overlap too.
        var sc_cross = tm.board.fpb_ra8e1;
        sc_cross.standby_sram = .{ .base = 0x2FFF_F000, .size = 0x2000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidSecureAliasBit, sc_cross.validate());

        var sc_mmio = tm.board.fpb_ra4t1;
        sc_mmio.data_flash = .{ .base = tm.sysc.base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, sc_mmio.validate());

        var sc_vsys = tm.board.fpb_ra4t1;
        sc_vsys.code_flash = .{ .base = tm.bus.vendor_sys_base, .size = 0x1000 };
        try std.testing.expectError(tm.board.ValidationError.OverlapsMmio, sc_vsys.validate());
    }

    test "bus.forDevice and sysc.forDevice model RA8D2, RA8P1, RA8E1, and RA4T1 accurately" {
        // RA4T1 bus: no 0x5000_0000 NS alias, PSCU 0x400E_0000, MSTP 0x4008_4000, unified ICU 0x4000_6000.
        const b4 = tm.bus.forDevice(.ra4t1);
        try std.testing.expectEqual(@as(u32, 0x4000_0000), b4.periph_base);
        try std.testing.expectEqual(@as(?u32, null), b4.periph_ns_base);
        try std.testing.expectEqual(@as(?u32, null), b4.idau_ns_alias_offset);
        try std.testing.expectEqual(@as(?u32, null), b4.cpscu_base);
        try std.testing.expectEqual(@as(?u32, null), b4.mstp_ns_base);
        try std.testing.expectEqual(@as(u32, 0x400E_0000), b4.pscu_base);
        try std.testing.expectEqual(@as(u32, 0x400E_0004), b4.pscu_psarb);
        try std.testing.expectEqual(@as(u32, 0x4008_4000), b4.mstp_base);
        try std.testing.expectEqual(@as(u32, 0x4000_6000), b4.icu_common_base);
        try std.testing.expectEqual(@as(u32, 0x4000_6000), b4.icu_base);
        try std.testing.expectEqual(@as(u32, 0x4000_6300), b4.icu_ielsr0);
        try std.testing.expectEqual(@as(?u32, null), b4.toNonSecurePeriph(0x4001_E000));

        // RA8 bus (RA8D2 / RA8P1 / RA8E1): separate ICU_COMMON (0x4000_6000) and per-CPU ICU (0x4000_C000).
        for ([_]tm.device.DeviceId{ .ra8d2, .ra8p1, .ra8e1 }) |id| {
            const b8 = tm.bus.forDevice(id);
            try std.testing.expectEqual(@as(?u32, 0x5000_0000), b8.periph_ns_base);
            try std.testing.expectEqual(@as(?u32, 0x4000_8000), b8.cpscu_base);
            try std.testing.expectEqual(@as(u32, 0x4020_4000), b8.pscu_base);
            try std.testing.expectEqual(@as(u32, 0x4020_3000), b8.mstp_base);
            try std.testing.expectEqual(@as(?u32, 0x5020_3000), b8.mstp_ns_base);
            try std.testing.expectEqual(@as(u32, 0x4000_6000), b8.icu_common_base);
            try std.testing.expectEqual(@as(u32, 0x4000_C000), b8.icu_base);
            try std.testing.expectEqual(@as(u32, 0x4000_C300), b8.icu_ielsr0);
            try std.testing.expectEqual(@as(?u32, 0x5001_E000), b8.toNonSecurePeriph(0x4001_E000));
            try std.testing.expectEqual(@as(?u32, null), b8.toNonSecurePeriph(0x5001_E000));
        }

        // RA4T1 SYSC: no ns_base, PRCR 0x4001_E3FE, PRCRN 0x4001_E3FA, shifted pllccr/lococr/rstsr0/sosccr.
        const s4 = tm.sysc.forDevice(.ra4t1);
        try std.testing.expectEqual(@as(u32, 0x4001_E000), s4.base);
        try std.testing.expectEqual(@as(?u32, null), s4.ns_base);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FE), s4.prcr);
        try std.testing.expectEqual(@as(?u32, null), s4.prcr_ns);
        try std.testing.expectEqual(@as(?u32, 0x4001_E3FA), s4.prcrn);
        try std.testing.expectEqual(@as(u32, 0x4001_E028), s4.pllccr);
        try std.testing.expectEqual(@as(u32, 0x4001_E410), s4.rstsr0);
        try std.testing.expectEqual(@as(u32, 0x4001_E480), s4.sosccr);
        try std.testing.expectEqual(@as(u32, 0x4001_E490), s4.lococr);
        try std.testing.expectEqual(@as(?u32, null), s4.vscr);

        // RA8E1 SYSC: PLLCCR at 0x4001_E028 (distinct from RA8D2/RA8P1 0x4001_E0AC), no VSCR.
        const se1 = tm.sysc.forDevice(.ra8e1);
        try std.testing.expectEqual(@as(?u32, 0x5001_E000), se1.ns_base);
        try std.testing.expectEqual(@as(u32, 0x4001_E3FA), se1.prcr);
        try std.testing.expectEqual(@as(?u32, 0x5001_E3FE), se1.prcr_ns);
        try std.testing.expectEqual(@as(?u32, null), se1.prcrn);
        try std.testing.expectEqual(@as(u32, 0x4001_E028), se1.pllccr);
        try std.testing.expectEqual(@as(?u32, null), se1.vscr);
        try std.testing.expectEqual(@as(u32, 0x4001_E400), se1.lococr);
        try std.testing.expectEqual(@as(u32, 0x4001_EA40), se1.rstsr0);
        try std.testing.expectEqual(@as(u32, 0x4001_EC00), se1.sosccr);

        // Dual-core RA8D2/RA8P1 SYSC: PLLCCR at 0x4001_E0AC and VSCR at 0x4001_E014.
        for ([_]tm.device.DeviceId{ .ra8d2, .ra8p1 }) |id| {
            const sd = tm.sysc.forDevice(id);
            try std.testing.expectEqual(@as(u32, 0x4001_E0AC), sd.pllccr);
            try std.testing.expectEqual(@as(?u32, 0x4001_E014), sd.vscr);
        }
    }

    test "device clock ceilings and per-MCU SRAM bank layouts match silicon" {
        try std.testing.expectEqual(@as(u32, 1_000_000_000), tm.device.DeviceId.ra8d2.cpu0MaxHz());
        try std.testing.expectEqual(@as(u32, 250_000_000), tm.device.DeviceId.ra8d2.cpu1MaxHz());
        try std.testing.expectEqual(tm.device.clocks.ra8d2, tm.device.DeviceId.ra8d2.clockCeiling());
        try std.testing.expectEqual(@as(u32, 1_000_000_000), tm.device.DeviceId.ra8p1.cpu0MaxHz());
        try std.testing.expectEqual(@as(u32, 250_000_000), tm.device.DeviceId.ra8p1.cpu1MaxHz());
        try std.testing.expectEqual(@as(u32, 360_000_000), tm.device.DeviceId.ra8e1.cpu0MaxHz());
        try std.testing.expectEqual(@as(u32, 0), tm.device.DeviceId.ra8e1.cpu1MaxHz());
        try std.testing.expectEqual(@as(u32, 100_000_000), tm.device.DeviceId.ra4t1.cpu0MaxHz());
        try std.testing.expectEqual(@as(u32, 0), tm.device.DeviceId.ra4t1.cpu1MaxHz());

        // RA8D2: 4-bank 512/512/512/128 KiB == 1664 KiB.
        const d2_banks = tm.device.DeviceId.ra8d2.sramBanks();
        try std.testing.expectEqual(@as(u8, 4), tm.device.DeviceId.ra8d2.sramBankCount());
        try std.testing.expectEqual(@as(u32, 512 * 1024), d2_banks[0].size);
        try std.testing.expectEqual(@as(u32, 512 * 1024), d2_banks[1].size);
        try std.testing.expectEqual(@as(u32, 512 * 1024), d2_banks[2].size);
        try std.testing.expectEqual(@as(u32, 128 * 1024), d2_banks[3].size);
        try std.testing.expectEqual(@as(u64, tm.device.capacity.user_sram_bytes), tm.device.sram_banks.totalBytes(d2_banks));

        // RA8P1: 2-bank 1024/640 KiB == 1664 KiB.
        const p1_banks = tm.device.DeviceId.ra8p1.sramBanks();
        try std.testing.expectEqual(@as(u8, 2), tm.device.DeviceId.ra8p1.sramBankCount());
        try std.testing.expectEqual(@as(u32, 1024 * 1024), p1_banks[0].size);
        try std.testing.expectEqual(@as(u32, 640 * 1024), p1_banks[1].size);
        try std.testing.expectEqual(@as(u64, tm.device.capacity.user_sram_bytes), tm.device.sram_banks.totalBytes(p1_banks));

        // RA8E1: 1-bank 512 KiB; RA4T1: 1-bank 40 KiB.
        try std.testing.expectEqual(@as(u64, 512 * 1024), tm.device.sram_banks.totalBytes(tm.device.DeviceId.ra8e1.sramBanks()));
        try std.testing.expectEqual(@as(u64, 40 * 1024), tm.device.sram_banks.totalBytes(tm.device.DeviceId.ra4t1.sramBanks()));
        try std.testing.expect(tm.device.DeviceId.ra8e1.hasIdauNsAlias());
        try std.testing.expect(!tm.device.DeviceId.ra4t1.hasIdauNsAlias());
    }

    test "dual-core and DAP e-reader board profiles satisfy monotonic IDAU S-below-NS splits" {
        for ([_]tm.board.Profile{ .ek_ra8d2, .ek_ra8d2_dualcore, .ra8p1, .ra8p1_dap_ereader }) |prof| {
            const b = tm.board.BoardMemmap.fromProfile(prof);
            try b.validateForDevice(prof.deviceId());
        }

        // EK-RA8D2 dual-core: monotonic Code MRAM (CPU0 S 512K + CPU1 S 256K < NS 256K) and 4-bank SRAM.
        const dc = tm.board.ek_ra8d2_dualcore;
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0200_0000, .size = 512 * 1024 }, dc.mram);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0208_0000, .size = 256 * 1024 }, dc.cpu1_mram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x120C_0000, .size = 256 * 1024 }, dc.ns_mram);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2218_0000, .size = 64 * 1024 }, dc.shared_ipc_sram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2219_0000, .size = 64 * 1024 }, dc.cpu1_sram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x9000_0000, .size = 64 * 1024 * 1024 }, dc.ospi_cs1.?);
        try std.testing.expectEqual(
            tm.device.capacity.mram_bytes,
            dc.mram.size + dc.cpu1_mram.?.size + dc.ns_mram.size,
        );
        try std.testing.expectEqual(
            tm.device.capacity.user_sram_bytes,
            dc.sram.size + dc.noinit.size + dc.ns_sram.size + dc.shared_ipc_sram.?.size + dc.cpu1_sram.?.size,
        );

        // RA8P1 DAP/e-reader: monotonic Code MRAM + monotonic 2-bank SRAM1 (IPC+CPU1 S below .fwapp NS).
        const er = tm.board.ra8p1_dap_ereader;
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0200_0000, .size = 512 * 1024 }, er.mram);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0208_0000, .size = 64 * 1024 }, er.cpu1_mram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x1209_0000, .size = 448 * 1024 }, er.ns_mram);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2210_0000, .size = 64 * 1024 }, er.shared_ipc_sram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2211_0000, .size = 64 * 1024 }, er.cpu1_sram.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x3212_0000, .size = 512 * 1024 }, er.ns_sram);
        try std.testing.expectEqual(
            tm.device.capacity.mram_bytes,
            er.mram.size + er.cpu1_mram.?.size + er.ns_mram.size,
        );
        try std.testing.expectEqual(
            tm.device.capacity.user_sram_bytes,
            er.sram.size + er.noinit.size + er.shared_ipc_sram.?.size + er.cpu1_sram.?.size + er.ns_sram.size,
        );

        // Mutating NS SRAM or CPU1 MRAM to collide must fail validation.
        var bad = dc;
        bad.ns_sram.size += 0x1000; // spills into shared_ipc_sram
        try std.testing.expectError(tm.board.ValidationError.InvalidNsSramBacking, bad.validate());

        bad = dc;
        bad.ns_mram = .{ .base = 0x1208_0000, .size = 0x0004_0000 }; // collides with cpu1_mram
        try std.testing.expectError(tm.board.ValidationError.InvalidNsMramBacking, bad.validate());
    }

    test "BoardMemmap.validateForDevice rejects Code MRAM S/NS/S sandwich, RA8P1 SRAM1 inversion, and unaligned SRAMSABAR" {
        // 1. Hardware-impossible Code MRAM S/NS/S sandwich (Secure cpu1_mram above ns_mram).
        var sandwich = tm.board.ek_ra8d2_dualcore;
        sandwich.ns_mram = .{ .base = 0x1208_0000, .size = 0x0004_0000 };
        sandwich.cpu1_mram = .{ .base = 0x020C_0000, .size = 0x0004_0000 };
        try std.testing.expectError(tm.board.ValidationError.InvalidNsMramBacking, sandwich.validate());

        // 2. Non-Secure cpu1_mram placed above CMS (bit[28]=1) IS hardware-valid!
        var ns_cpu1 = sandwich;
        ns_cpu1.cpu1_mram = .{ .base = 0x120C_0000, .size = 0x0004_0000 };
        try ns_cpu1.validateForDevice(.ra8d2);

        // 3. Hardware-impossible RA8P1 SRAM1 inversion: ek_ra8d2_dualcore is valid on 4-bank RA8D2
        //    (SRAM2 NS, SRAM3 S) but INVALID on 2-bank RA8P1 (single SRAM1 bank 0x2210_0000..0x221A_0000).
        try tm.board.ek_ra8d2_dualcore.validateForDevice(.ra8d2);
        try std.testing.expectError(
            tm.board.ValidationError.InvalidNsSramBacking,
            tm.board.ek_ra8d2_dualcore.validateForDevice(.ra8p1),
        );

        // 4. Mid-bank SRAMSABAR split not aligned to 8 KiB granularity must fail.
        var bad_sabar = tm.board.ra8p1_dap_ereader;
        bad_sabar.cpu1_sram = .{ .base = 0x2211_0000, .size = 0x0000_1000 };
        bad_sabar.ns_sram = .{ .base = 0x3211_1000, .size = 0x0008_0000 }; // +4 KiB inside SRAM1
        try std.testing.expectError(
            tm.board.ValidationError.InvalidNsSramBacking,
            bad_sabar.validateForDevice(.ra8p1),
        );
    }

    test "periph pins canonical counts, MSTPCRA silicon reset values, sparse SCI channels, and shared MSTPE27" {
        const d2 = tm.periph.forDevice(.ra8d2);
        const p1 = tm.periph.forDevice(.ra8p1);
        const e1 = tm.periph.forDevice(.ra8e1);
        const t1 = tm.periph.forDevice(.ra4t1);

        try std.testing.expectEqual(@as(u8, 2), d2.counts.agt);
        try std.testing.expectEqual(@as(u8, 4), d2.counts.acmphs);
        try std.testing.expectEqual(@as(u8, 1), d2.counts.i3c);
        try std.testing.expectEqual(@as(u8, 0), d2.counts.npu);
        try std.testing.expectEqual(@as(u8, 4), d2.counts.sram_banks);
        try std.testing.expectEqual(@as(u32, 0x4020_3000), d2.mstp_base);
        // RA8D2 MSTPCRA silicon reset: SRAM0..3 (bits 0..3) + DMAC0/1 (bits 22..23) active.
        try std.testing.expectEqual(@as(u32, 0xFF3F_FFF0), d2.mstp_reset_a);
        try std.testing.expectEqual(@as(usize, 4), d2.mstp_sram.len);

        // RA8P1 MSTPCRA silicon reset: 2 SRAM banks (bits 0..1) + DMAC0/1 (bits 22..23) active.
        try std.testing.expectEqual(@as(u8, 2), p1.counts.agt);
        try std.testing.expectEqual(@as(u8, 4), p1.counts.acmphs);
        try std.testing.expectEqual(@as(u8, 1), p1.counts.i3c);
        try std.testing.expectEqual(@as(u8, 1), p1.counts.npu);
        try std.testing.expectEqual(@as(u8, 2), p1.counts.sram_banks);
        try std.testing.expectEqual(@as(u32, 0xFF3F_FFFC), p1.mstp_reset_a);
        try std.testing.expectEqual(@as(usize, 2), p1.mstp_sram.len);
        try std.testing.expectEqual(@as(?u32, 0x4014_0000), tm.periph.ra8p1.npu.instanceBase(0));
        try std.testing.expectEqual(@as(u32, 0x4014_0000), tm.periph.ra8.npu_base);
        try std.testing.expectEqual(@as(u16, 0x0010), tm.periph.ra8p1.mstp_npu.packedId());

        try std.testing.expectEqual(@as(u8, 0), e1.counts.i3c);
        try std.testing.expectEqual(@as(u8, 2), e1.counts.acmphs);
        try std.testing.expectEqual(@as(u32, 0xFFB7_7FFC), e1.mstp_reset_a);
        try std.testing.expectEqual(@as(usize, 1), e1.mstp_sram.len);

        try std.testing.expectEqual(@as(u8, 2), t1.counts.agt);
        try std.testing.expectEqual(@as(u8, 1), t1.counts.i3c);
        try std.testing.expectEqual(@as(u32, 0x4008_4000), t1.mstp_base);
        try std.testing.expectEqual(@as(u32, 0xFFBF_FF7E), t1.mstp_reset_a);
        try std.testing.expectEqual(@as(usize, 1), t1.mstp_sram.len);

        // Sparse SCI channel membership matches silicon and consoleSciEvents().
        try std.testing.expectEqual(@as(u16, 0x03FF), d2.sci_channel_mask);
        try std.testing.expectEqual(@as(u16, 0x021F), e1.sci_channel_mask);
        try std.testing.expectEqual(@as(u16, 0x0201), t1.sci_channel_mask);
        try std.testing.expect(tm.periph.hasSciChannel(.ra8e1, 0));
        try std.testing.expect(tm.periph.hasSciChannel(.ra8e1, 4));
        try std.testing.expect(!tm.periph.hasSciChannel(.ra8e1, 5));
        try std.testing.expect(!tm.periph.hasSciChannel(.ra8e1, 8));
        try std.testing.expect(tm.periph.hasSciChannel(.ra8e1, 9));
        try std.testing.expect(tm.periph.hasSciChannel(.ra4t1, 0));
        try std.testing.expect(!tm.periph.hasSciChannel(.ra4t1, 1));
        try std.testing.expect(tm.periph.hasSciChannel(.ra4t1, 9));
        try std.testing.expect(!tm.periph.hasSciChannel(.ra4t1, 16));

        // Verify exact MSTP packed IDs, mask/regOffset helpers, and shared MSTPE27 flagging.
        try std.testing.expectEqual(@as(?u32, 0x4035_F000), tm.periph.ra8.i3c.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, null), tm.periph.ra8.i3c.instanceBase(1));
        const i3c_bit = tm.periph.ra8.i3c.mstpFor(0).?;
        try std.testing.expectEqual(@as(u16, 0x0104), i3c_bit.packedId());
        try std.testing.expectEqual(@as(u32, 1 << 4), i3c_bit.mask());
        try std.testing.expectEqual(@as(u32, 4), i3c_bit.regOffset());

        try std.testing.expect(tm.periph.ra8.gpt.shared_mstp);
        try std.testing.expect(!tm.periph.ra8.gpt.isSharedMstp(3));
        for (4..10) |ch| {
            try std.testing.expect(tm.periph.ra8.gpt.isSharedMstp(@intCast(ch)));
        }
        try std.testing.expect(!tm.periph.ra8.gpt.isSharedMstp(10));
        try std.testing.expect(!tm.periph.ra8e1.gpt.shared_mstp);
        try std.testing.expect(!tm.periph.ra8e1.gpt.isSharedMstp(4));
        try std.testing.expect(!tm.periph.ra8e1.gpt.isSharedMstp(5));

        try std.testing.expectEqual(@as(?u32, 0x4022_1100), tm.periph.ra8.agt.instanceBase(1));
        try std.testing.expectEqual(@as(?u32, null), tm.periph.ra8.agt.instanceBase(2));
        try std.testing.expectEqual(@as(u16, 0x0305), tm.periph.ra8.agt.mstpFor(0).?.packedId());
        try std.testing.expectEqual(@as(u16, 0x0304), tm.periph.ra8.agt.mstpFor(1).?.packedId());

        try std.testing.expectEqual(@as(?u32, 0x4023_6300), tm.periph.ra8.acmphs.instanceBase(3));
        try std.testing.expectEqual(@as(?u32, null), tm.periph.ra8.acmphs.instanceBase(4));
        try std.testing.expectEqual(@as(u16, 0x031C), tm.periph.ra8.acmphs.mstpFor(0).?.packedId());
        try std.testing.expectEqual(@as(u16, 0x0319), tm.periph.ra8.acmphs.mstpFor(3).?.packedId());

        // SRAM bank count agrees with device.sramBankCount for every MCU.
        for ([_]tm.device.DeviceId{ .ra8d2, .ra8p1, .ra8e1, .ra4t1 }) |id| {
            try std.testing.expectEqual(id.sramBankCount(), tm.periph.countsFor(id).sram_banks);
        }
    }

    test "irq models ICU/NVIC geometry, CPU1 banked ICU, and HUM Table 14.5 event codes across all 4 MCUs" {
        // IELSR bitfield helpers.
        try std.testing.expectEqual(@as(u5, 0), tm.irq.ielsr.iels_shift);
        try std.testing.expectEqual(@as(u32, 0x0001_0000), tm.irq.ielsr.ir_mask);
        try std.testing.expectEqual(@as(u32, 0x0100_0000), tm.irq.ielsr.dtce_mask);

        const irq8 = tm.irq.forDevice(.ra8d2);
        try std.testing.expectEqual(@as(u32, 0x4000_6000), irq8.icu_common_base);
        try std.testing.expectEqual(@as(u32, 0x4000_C000), irq8.icu_base);
        try std.testing.expectEqual(@as(u32, 0x0300), irq8.ielsr_offset);
        try std.testing.expectEqual(@as(u32, 0x4000_C300), irq8.ielsr0_addr);
        try std.testing.expectEqual(@as(?u32, 0x4000_C300), irq8.ielsrAddr(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_C47C), irq8.ielsrAddr(95));
        try std.testing.expectEqual(@as(?u32, null), irq8.ielsrAddr(96));
        try std.testing.expectEqual(@as(?u32, 0x4000_C280), irq8.delsrAddr(0));
        try std.testing.expectEqual(@as(?u32, null), irq8.delsrAddr(8));
        try std.testing.expect(irq8.has_dual_core_icu);
        const cpu1 = irq8.cpu1 orelse return error.TestUnexpectedResult;
        try std.testing.expect(cpu1.banked_at_same_address);
        try std.testing.expectEqual(@as(?u32, 0x4000_C300), cpu1.ielsrAddr(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_C280), cpu1.delsrAddr(0));
        try std.testing.expectEqual(@as(u16, 96), cpu1.nvic_irq_lines);
        try std.testing.expect(irq8.isValidEvent(tm.irq.events.ra8.can0_rxf));
        try std.testing.expect(!irq8.isValidEvent(0));
        try std.testing.expect(!irq8.isValidEvent(0x400));

        // Verify all 9 corrected RA8D2/RA8P1 HUM Table 14.5 event codes + RA8P1-only NPU IRQ.
        const ev8 = tm.irq.events.ra8;
        try std.testing.expectEqual(@as(u16, 0x040), ev8.dmac0_int);
        try std.testing.expectEqual(@as(u16, 0x086), ev8.agt0_int);
        try std.testing.expectEqual(@as(u16, 0x095), ev8.rtc_alarm);
        try std.testing.expectEqual(@as(u16, 0x096), ev8.rtc_periodic);
        try std.testing.expectEqual(@as(u16, 0x2FC), ev8.sci8_rxi);
        try std.testing.expectEqual(@as(u16, 0x2FD), ev8.sci8_txi);
        try std.testing.expectEqual(@as(u16, 0x2FE), ev8.sci8_tei);
        try std.testing.expectEqual(@as(u16, 0x322), ev8.can0_rxf);
        try std.testing.expectEqual(@as(u16, 0x34D), ev8.adc_scan_end);
        try std.testing.expectEqual(@as(u16, 0x067), tm.irq.events.ra8p1.npu_irq);

        // RA8E1: per-CPU ICU at 0x4000_C000, IELSR0 at 0x4000_C300, R_DMA DELSR0 at 0x4000_A880, no CPU1.
        const irqe1 = tm.irq.forDevice(.ra8e1);
        try std.testing.expectEqual(@as(u32, 0x4000_6000), irqe1.icu_common_base);
        try std.testing.expectEqual(@as(u32, 0x4000_C000), irqe1.icu_base);
        try std.testing.expectEqual(@as(?u32, 0x4000_C300), irqe1.ielsrAddr(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_A880), irqe1.delsrAddr(0));
        try std.testing.expectEqual(@as(?tm.irq.CoreIrq, null), irqe1.cpu1);

        const irq4 = tm.irq.forDevice(.ra4t1);
        try std.testing.expectEqual(@as(u32, 0x4000_6000), irq4.icu_base);
        try std.testing.expectEqual(@as(u32, 0x4000_6300), irq4.ielsr0_addr);
        try std.testing.expectEqual(@as(?u32, 0x4000_6300), irq4.ielsrAddr(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_647C), irq4.ielsrAddr(95));
        try std.testing.expectEqual(@as(?u32, null), irq4.ielsrAddr(96));
        try std.testing.expectEqual(@as(?u32, 0x4000_6280), irq4.delsrAddr(0));
        try std.testing.expectEqual(@as(u16, 98), irq4.nvic_irq_lines);
        try std.testing.expect(!irq4.has_dual_core_icu);
        try std.testing.expectEqual(@as(?tm.irq.CoreIrq, null), irq4.cpu1);
        try std.testing.expect(irq4.isValidEvent(tm.irq.events.ra4t1.sci9_txi));
        try std.testing.expect(!irq4.isValidEvent(0x200)); // 9-bit IELS on RA4T1

        const con_d2 = tm.irq.consoleSciEvents(.ra8d2);
        try std.testing.expectEqual(@as(u8, 8), con_d2.channel);
        try std.testing.expectEqual(@as(u16, 0x2FC), con_d2.rxi);
        try std.testing.expectEqual(@as(u16, 0x2FD), con_d2.txi);
        try std.testing.expectEqual(@as(u16, 0x2FE), con_d2.tei);
        const con_e1 = tm.irq.consoleSciEvents(.ra8e1);
        try std.testing.expectEqual(@as(u8, 9), con_e1.channel);
        try std.testing.expectEqual(@as(u16, 0x163), con_e1.rxi);
        const con_t1 = tm.irq.consoleSciEvents(.ra4t1);
        try std.testing.expectEqual(@as(u8, 9), con_t1.channel);
        try std.testing.expectEqual(@as(u16, 0x1B6), con_t1.rxi);
    }

    test "address and size helpers use overflow-safe u64 math near 4 GiB boundary" {
        const high_fam = tm.periph.Family{
            .name = "HIGH",
            .base = 0xFFFF_FF00,
            .stride = 0x100,
            .count = 3,
            .mstp = &.{},
        };
        try std.testing.expectEqual(@as(?u32, 0xFFFF_FF00), high_fam.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, null), high_fam.instanceBase(1));
        try std.testing.expectEqual(@as(?u32, null), high_fam.instanceBase(2));

        var high_irq = tm.irq.forDevice(.ra8d2);
        high_irq.ielsr0_addr = 0xFFFF_FFFC;
        high_irq.delsr0_addr = 0xFFFF_FFFC;
        try std.testing.expectEqual(@as(?u32, 0xFFFF_FFFC), high_irq.ielsrAddr(0));
        try std.testing.expectEqual(@as(?u32, null), high_irq.ielsrAddr(1));
        try std.testing.expectEqual(@as(?u32, 0xFFFF_FFFC), high_irq.delsrAddr(0));
        try std.testing.expectEqual(@as(?u32, null), high_irq.delsrAddr(1));

        var high_cpu1 = high_irq.cpu1.?;
        high_cpu1.ielsr0_addr = 0xFFFF_FFFC;
        high_cpu1.delsr0_addr = 0xFFFF_FFFC;
        try std.testing.expectEqual(@as(?u32, null), high_cpu1.ielsrAddr(1));
        try std.testing.expectEqual(@as(?u32, null), high_cpu1.delsrAddr(1));

        var high_bus = tm.bus.forDevice(.ra8d2);
        high_bus.periph_base = 0xF000_0000;
        high_bus.periph_ns_base = 0xFFFF_FFFF;
        high_bus.idau_ns_alias_offset = 0x2000_0000;
        try std.testing.expectEqual(@as(?u32, null), high_bus.toNonSecurePeriph(0xF000_0000));

        const huge_banks = [_]tm.device.SramBank{
            .{ .offset = 0, .size = 0x8000_0000 },
            .{ .offset = 0x8000_0000, .size = 0x8000_0000 },
        };
        try std.testing.expectEqual(@as(u64, 0x1_0000_0000), tm.device.sram_banks.totalBytes(&huge_banks));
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

        for ([_][]const u8{
            tm.seam_symbols.cpu1_reset_handler,
            tm.seam_symbols.cpu1_mram_start,
            tm.seam_symbols.cpu1_stack_top,
            tm.seam_symbols.sdata,
            tm.seam_symbols.ebss,
            tm.seam_symbols.single_core_estack,
            tm.seam_symbols.single_core_sbss,
            tm.seam_symbols.ipc_mailbox_base,
            tm.seam_symbols.ipc_mailbox_size,
            tm.seam_symbols.cpu1_mod_start,
            tm.seam_symbols.fw_rtos_current_thread,
            tm.seam_symbols.fw_rtos_created_threads,
            tm.seam_symbols.fw_rtos_created_count,
            tm.seam_symbols.fw_mod_loaded_list,
            tm.seam_symbols.fw_mod_memory_fault_info,
        }) |sym| {
            try std.testing.expect(tm.seam_symbols.isCanonical(sym));
        }
    }

    test "seam_symbols exposes native fw_rtos and fw_mod constants alongside migration aliases" {
        try std.testing.expectEqualStrings("g_ra8_ls_cpu1_mod_start", tm.seam_symbols.cpu1_mod_start);
        try std.testing.expectEqualStrings("g_fw_rtos_current_thread", tm.seam_symbols.fw_rtos_current_thread);
        try std.testing.expectEqualStrings("g_fw_rtos_created_threads", tm.seam_symbols.fw_rtos_created_threads);
        try std.testing.expectEqualStrings("g_fw_rtos_created_count", tm.seam_symbols.fw_rtos_created_count);
        try std.testing.expectEqualStrings("g_fw_mod_loaded_list", tm.seam_symbols.fw_mod_loaded_list);
        try std.testing.expectEqualStrings("g_fw_mod_memory_fault_info", tm.seam_symbols.fw_mod_memory_fault_info);

        const native_pairs = [_][2][]const u8{
            .{ tm.seam_symbols.cpu1_mod_start, tm.seam_symbols.cpu1_txm_module_start },
            .{ tm.seam_symbols.fw_rtos_current_thread, tm.seam_symbols.tx_thread_current_ptr },
            .{ tm.seam_symbols.fw_rtos_created_threads, tm.seam_symbols.tx_thread_created_ptr },
            .{ tm.seam_symbols.fw_rtos_created_count, tm.seam_symbols.tx_thread_created_count },
            .{ tm.seam_symbols.fw_mod_loaded_list, tm.seam_symbols.txm_loaded_list_ptr },
            .{ tm.seam_symbols.fw_mod_memory_fault_info, tm.seam_symbols.txm_memory_fault_info },
        };
        for (native_pairs) |pair| {
            try std.testing.expect(!std.mem.eql(u8, pair[0], pair[1]));
            try std.testing.expect(tm.seam_symbols.isValidIdentifier(pair[0]));
            try std.testing.expect(tm.seam_symbols.isCanonical(pair[0]));
            try std.testing.expect(tm.seam_symbols.isValidIdentifier(pair[1]));
            try std.testing.expect(tm.seam_symbols.isCanonical(pair[1]));
        }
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

    test "SingleCoreBoardMemmap pins FPB-RA8E1 and FPB-RA4T1 memory geometry and factory/opt windows" {
        const e1 = tm.board.fpb_ra8e1;
        try e1.validate();
        try e1.validateForDevice(.ra8e1);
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
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0300_80F0, .size = 0xC4 }, e1.factory.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0300_A100, .size = 0x200 }, e1.code_opt.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x2703_0050, .size = 0x828 }, e1.data_opt.?);

        const t1 = tm.board.fpb_ra4t1;
        try t1.validate();
        try t1.validateForDevice(.ra4t1);
        try std.testing.expectEqual(@as(u32, 0x0000_0000), t1.code_flash.base);
        try std.testing.expectEqual(@as(u32, 256 * 1024), t1.code_flash.size);
        try std.testing.expectEqual(@as(u32, 0x0800_0000), t1.data_flash.base);
        try std.testing.expectEqual(@as(u32, 4 * 1024), t1.data_flash.size);
        try std.testing.expectEqual(@as(u32, 0x2000_0000), t1.sram.base);
        try std.testing.expectEqual(@as(u32, 40 * 1024), t1.sram.size);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.itcm);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.dtcm);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.standby_sram);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0100_80F0, .size = 0xC4 }, t1.factory.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0100_A100, .size = 0x200 }, t1.code_opt.?);
        try std.testing.expectEqual(@as(?tm.board.Region, null), t1.data_opt);
    }

    test "SingleCoreBoardMemmap.validate rejects malformed mutations, capacity overruns, and Vendor_SYS" {
        var empty_flash = tm.board.fpb_ra4t1;
        empty_flash.code_flash.size = 0;
        try std.testing.expectError(error.EmptyRegion, empty_flash.validate());

        var overflow = tm.board.fpb_ra4t1;
        overflow.sram = .{ .base = 0xFFFF_FF00, .size = 0x200 };
        try std.testing.expectError(error.AddressSpaceOverflow, overflow.validate());

        var unaligned = tm.board.fpb_ra8e1;
        unaligned.sram.base += 4;
        try std.testing.expectError(error.UnalignedRegion, unaligned.validate());

        var unaligned_factory = tm.board.fpb_ra8e1;
        unaligned_factory.factory = .{ .base = 0x0300_80F2, .size = 0xC4 };
        try std.testing.expectError(error.UnalignedRegion, unaligned_factory.validate());

        var ns_bit = tm.board.fpb_ra8e1;
        ns_bit.sram.base |= tm.bus.idau_ns_alias_offset;
        try std.testing.expectError(error.InvalidSecureAliasBit, ns_bit.validate());

        var overlap = tm.board.fpb_ra8e1;
        overlap.dtcm = .{ .base = overlap.sram.base, .size = 0x1000 };
        try std.testing.expectError(error.OverlappingPhysicalRegions, overlap.validate());

        var opt_overlap = tm.board.fpb_ra4t1;
        opt_overlap.code_opt = .{ .base = opt_overlap.factory.?.base, .size = 0x40 };
        try std.testing.expectError(error.OverlappingPhysicalRegions, opt_overlap.validate());

        // Silicon capacity/window enforcement:
        // RA8E1 has no SRAM0 at 0x2200_0000.
        var e1_sram0 = tm.board.fpb_ra8e1;
        e1_sram0.sram = .{ .base = 0x2200_0000, .size = 0x0001_0000 };
        try std.testing.expectError(error.ExceedsSiliconCapacity, e1_sram0.validate());

        // RA4T1 has only 40 KiB SRAM (not 1 MiB) and no ITCM.
        var t1_big_sram = tm.board.fpb_ra4t1;
        t1_big_sram.sram.size = 1024 * 1024;
        try std.testing.expectError(error.ExceedsSiliconCapacity, t1_big_sram.validate());

        var t1_itcm = tm.board.fpb_ra4t1;
        t1_itcm.itcm = .{ .base = 0x0010_0000, .size = 0x1000 };
        try std.testing.expectError(error.ExceedsSiliconCapacity, t1_itcm.validate());

        // RA4T1 has no RA8 IDAU bit[28] alias: bit[28]=1 triggers ExceedsSiliconCapacity (not InvalidSecureAliasBit).
        var t1_bit28 = tm.board.fpb_ra4t1;
        t1_bit28.sram.base |= tm.bus.idau_ns_alias_offset;
        try std.testing.expectError(error.ExceedsSiliconCapacity, t1_bit28.validate());

        // Dual-core DeviceId rejected by SingleCoreBoardMemmap.validateForDevice.
        try std.testing.expectError(error.UnsupportedDevice, tm.board.fpb_ra8e1.validateForDevice(.ra8d2));
        try std.testing.expectError(error.UnsupportedDevice, tm.board.fpb_ra4t1.validateForDevice(.ra8p1));
    }

    test "periph covers RA8D2/RA8P1/RA8E1/RA4T1 extended families, blocks, and RA4T1 ACMPHS=3" {
        const d2 = tm.periph.forDevice(.ra8d2);
        const p1 = tm.periph.forDevice(.ra8p1);
        const e1 = tm.periph.forDevice(.ra8e1);
        const t1 = tm.periph.forDevice(.ra4t1);

        // RA8D2 / RA8P1 extended blocks & MSTP families
        try std.testing.expectEqual(@as(?u32, 0x4000_A000), tm.periph.ra8.dmac.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_A400), tm.periph.ra8.dmac.instanceBase(1));
        try std.testing.expectEqual(@as(?u32, 0x4000_AC00), tm.periph.ra8.dtc.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, 0x4000_AC80), tm.periph.ra8.dtc.instanceBase(1));
        try std.testing.expectEqual(@as(u32, 0x4000_F000), tm.periph.ra8.cpu_ctrl.base);
        try std.testing.expectEqual(@as(u32, 0x4001_EC40), tm.periph.ra8.bkup.base);
        try std.testing.expectEqual(@as(u32, 0x4002_0000), tm.periph.ra8.ipc.base);
        try std.testing.expectEqual(@as(u32, 0x4012_0000), tm.periph.ra8.mram_cmd.base);
        try std.testing.expectEqual(@as(u32, 0x4013_C000), tm.periph.ra8.mrms.base);
        try std.testing.expectEqual(@as(u32, 0x4013_E000), tm.periph.ra8.maci.base);
        try std.testing.expectEqual(@as(u32, 0x4020_2000), tm.periph.ra8.rtc.base);
        try std.testing.expectEqual(@as(u32, 0x4020_2200), tm.periph.ra8.iwdt.base);
        try std.testing.expectEqual(@as(?u32, 0x4020_2600), tm.periph.ra8.wdt.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, 0x4020_2700), tm.periph.ra8.wdt.instanceBase(1));
        try std.testing.expectEqual(@as(u32, 0x4032_4000), tm.periph.ra8.pdg.base);
        try std.testing.expectEqual(@as(u16, 0x0306), tm.periph.ra8.pdg.mstpFor(0).?.packedId());
        try std.testing.expectEqual(@as(u32, 0x4034_7400), tm.periph.ra8.vin.base);
        try std.testing.expectEqual(@as(u32, 0x403C_8000), tm.periph.ra8.eth.eswm_ctrl.base);
        try std.testing.expectEqual(@as(u32, 0x403C_E000), tm.periph.ra8.eth.gwca0.base);
        try std.testing.expectEqual(@as(?u32, 0x403C_A000), tm.periph.ra8.eth.etha.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, 0x403C_C000), tm.periph.ra8.eth.etha.instanceBase(1));
        try std.testing.expectEqual(@as(u32, 0x403E_0000), tm.periph.ra8.eth.gptp.base);
        try std.testing.expectEqual(@as(u32, 0x4000_3C00), tm.periph.ra8.sdramc.base);
        try std.testing.expectEqual(@as(u32, 0x4000_0000), tm.periph.ra8.rmpu.base);
        try std.testing.expectEqual(@as(u32, 0x4040_0000), tm.periph.ra8.port.base);
        try std.testing.expectEqual(@as(u32, 0x4040_0800), tm.periph.ra8.pfs.base);
        try std.testing.expectEqual(@as(u32, 0x4040_0D00), tm.periph.ra8.pmisc.base);
        try std.testing.expectEqual(@as(u8, 2), d2.counts.dmac);
        try std.testing.expectEqual(@as(u8, 1), p1.counts.npu);

        // RA8E1 extended families & silicon-exact FACI/ETHERC0 bases
        try std.testing.expectEqual(@as(u32, 0x4026_8000), tm.periph.ra8e1.ospi.base);
        try std.testing.expectEqual(@as(u32, 0x4025_0000), tm.periph.ra8e1.usbfs.base);
        try std.testing.expectEqual(@as(u32, 0x4035_4000), tm.periph.ra8e1.etherc0.base);
        try std.testing.expectEqual(@as(u32, 0x4035_4100), tm.periph.ra8e1.etherc0_base);
        try std.testing.expectEqual(@as(u32, 0x4010_0000), tm.periph.ra8e1.faci_cmd.base);
        try std.testing.expectEqual(@as(u32, 0x4011_E000), tm.periph.ra8e1.faci.base);
        try std.testing.expectEqual(@as(u32, 0x4001_C100), tm.periph.ra8e1.fcache.base);
        try std.testing.expectEqual(@as(u32, 0x403B_0000), tm.periph.ra8e1.rsip.base);
        try std.testing.expectEqual(@as(u32, 0x4034_8000), tm.periph.ra8e1.ceu.base);
        try std.testing.expectEqual(@as(u8, 1), e1.counts.eth);
        try std.testing.expectEqual(@as(u8, 1), e1.counts.ospi);

        // RA4T1 complete families including ACMPHS=3, SPI, I3C, CANFD, ADC12, DAC12, TFU, FACI
        try std.testing.expectEqual(@as(u8, 3), t1.counts.acmphs);
        try std.testing.expectEqual(@as(u8, 1), t1.counts.tfu);
        try std.testing.expectEqual(@as(u8, 0), t1.counts.rtc);
        try std.testing.expectEqual(@as(?u32, 0x400F_4000), tm.periph.ra4t1.acmphs.instanceBase(0));
        try std.testing.expectEqual(@as(?u32, 0x400F_4200), tm.periph.ra4t1.acmphs.instanceBase(2));
        try std.testing.expectEqual(@as(?u32, null), tm.periph.ra4t1.acmphs.instanceBase(3));
        try std.testing.expectEqual(@as(u16, 0x031A), tm.periph.ra4t1.acmphs.mstpFor(2).?.packedId());
        try std.testing.expectEqual(@as(u32, 0x4011_A000), tm.periph.ra4t1.spi.base);
        try std.testing.expectEqual(@as(u32, 0x4011_F000), tm.periph.ra4t1.i3c.base);
        try std.testing.expectEqual(@as(u32, 0x400B_0000), tm.periph.ra4t1.canfd.base);
        try std.testing.expectEqual(@as(u32, 0x4017_0000), tm.periph.ra4t1.adc.base);
        try std.testing.expectEqual(@as(u32, 0x4017_1000), tm.periph.ra4t1.dac.base);
        try std.testing.expectEqual(@as(u32, 0x4002_1000), tm.periph.ra4t1.tfu.base);
        try std.testing.expectEqual(@as(u32, 0x4000_5000), tm.periph.ra4t1.dmac.base);
        try std.testing.expectEqual(@as(u32, 0x4000_5400), tm.periph.ra4t1.dtc.base);
        try std.testing.expectEqual(@as(u32, 0x407E_0000), tm.periph.ra4t1.faci_cmd.base);
        try std.testing.expectEqual(@as(u32, 0x407F_E000), tm.periph.ra4t1.faci.base);
    }

    test "irq complete FSP-verified ELC/ICU event tables cover all peripherals across 4 MCUs" {
        const e8 = tm.irq.events.ra8;
        const ee1 = tm.irq.events.ra8e1;
        const e4 = tm.irq.events.ra4t1;

        // RA8D2/RA8P1 comprehensive events
        try std.testing.expectEqual(@as(?u16, 0x001), e8.icuIrq(0));
        try std.testing.expectEqual(@as(?u16, 0x020), e8.icuIrq(31));
        try std.testing.expectEqual(@as(?u16, null), e8.icuIrq(32));
        try std.testing.expectEqual(@as(?u16, 0x047), e8.dmac0Int(7));
        try std.testing.expectEqual(@as(?u16, 0x04F), e8.dmac1Int(7));
        try std.testing.expectEqual(@as(u16, 0x092), e8.iwdt_underflow);
        try std.testing.expectEqual(@as(u16, 0x093), e8.wdt0_underflow);
        try std.testing.expectEqual(@as(u16, 0x094), e8.wdt1_underflow);
        try std.testing.expectEqual(@as(u16, 0x09C), e8.iic0_rxi);
        try std.testing.expectEqual(@as(u16, 0x0AB), e8.sdhimmc0_accs);
        try std.testing.expectEqual(@as(u16, 0x0B3), e8.ssi0_txi);
        try std.testing.expectEqual(@as(u16, 0x0BC), e8.xspi_cmp);
        try std.testing.expectEqual(@as(u16, 0x0CC), e8.elc_software_event_0);
        try std.testing.expectEqual(@as(u16, 0x0D7), e8.poeg0_event);
        try std.testing.expectEqual(@as(u16, 0x181), e8.gpt0_capture_compare_a);
        try std.testing.expectEqual(@as(u16, 0x1FC), e8.gpt13_counter_overflow);
        try std.testing.expectEqual(@as(u16, 0x2A6), e8.ether_gwdi0);
        try std.testing.expectEqual(@as(u16, 0x2C4), e8.sci0_rxi);
        try std.testing.expectEqual(@as(u16, 0x318), e8.spi0_rxi);
        try std.testing.expectEqual(@as(u16, 0x33D), e8.i3c0_rx);
        try std.testing.expectEqual(@as(u16, 0x371), e8.rsip_tadi);
        try std.testing.expectEqual(@as(u16, 0x382), e8.glcdc_line_detect);
        try std.testing.expectEqual(@as(u16, 0x385), e8.drw_int);
        try std.testing.expectEqual(@as(u16, 0x388), e8.mipidsi_seq0);
        try std.testing.expectEqual(@as(u16, 0x38F), e8.mipicsi_rx);
        try std.testing.expectEqual(@as(u16, 0x395), e8.vin_irq);
        try std.testing.expectEqual(@as(u16, 0x397), e8.ceu_ceui);

        // RA8E1 comprehensive events
        try std.testing.expectEqual(@as(?u16, 0x018), ee1.dmacInt(7));
        try std.testing.expectEqual(@as(u16, 0x031), ee1.fcu_frdyi);
        try std.testing.expectEqual(@as(u16, 0x038), ee1.lvd_lvd1);
        try std.testing.expectEqual(@as(u16, 0x052), ee1.iwdt_underflow);
        try std.testing.expectEqual(@as(u16, 0x05A), ee1.usbfs_int);
        try std.testing.expectEqual(@as(u16, 0x120), ee1.edmac0_eint);
        try std.testing.expectEqual(@as(u16, 0x124), ee1.sci0_rxi);
        try std.testing.expectEqual(@as(u16, 0x178), ee1.spi0_rxi);
        try std.testing.expectEqual(@as(u16, 0x183), ee1.xspi_cmp);
        try std.testing.expectEqual(@as(u16, 0x185), ee1.can_rxf);
        try std.testing.expectEqual(@as(u16, 0x1AE), ee1.adc0_scan_end);
        try std.testing.expectEqual(@as(u16, 0x1BC), ee1.rsip_tadi);
        try std.testing.expectEqual(@as(u16, 0x1DA), ee1.ceu_ceui);

        // RA4T1 comprehensive events
        try std.testing.expectEqual(@as(?u16, 0x00F), e4.icuIrq(14));
        try std.testing.expectEqual(@as(?u16, null), e4.icuIrq(15));
        try std.testing.expectEqual(@as(?u16, 0x027), e4.dmacInt(7));
        try std.testing.expectEqual(@as(u16, 0x031), e4.fcu_frdyi);
        try std.testing.expectEqual(@as(u16, 0x052), e4.iwdt_underflow);
        try std.testing.expectEqual(@as(u16, 0x053), e4.wdt_underflow);
        try std.testing.expectEqual(@as(u16, 0x059), e4.can_rxf);
        try std.testing.expectEqual(@as(u16, 0x08E), e4.acmphs0_int);
        try std.testing.expectEqual(@as(u16, 0x090), e4.acmphs2_int);
        try std.testing.expectEqual(@as(u16, 0x0B7), e4.poeg0_event);
        try std.testing.expectEqual(@as(u16, 0x160), e4.adc0_scan_end);
        try std.testing.expectEqual(@as(u16, 0x1C4), e4.spi0_rxi);
        try std.testing.expectEqual(@as(u16, 0x1DB), e4.doc_int);
        try std.testing.expectEqual(@as(u16, 0x1DF), e4.i3c0_rx);
    }

    test "sysc covers PLL2, domain clock dividers, and LPM registers across all 4 MCUs" {
        const s_d2 = tm.sysc.forDevice(.ra8d2);
        const s_p1 = tm.sysc.forDevice(.ra8p1);
        const s_e1 = tm.sysc.forDevice(.ra8e1);
        const s_t1 = tm.sysc.forDevice(.ra4t1);

        try std.testing.expectEqual(@as(?u32, 0x4001_E024), s_d2.sckdivcr2);
        try std.testing.expectEqual(@as(u32, 0x4001_E026), s_d2.sckscr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E04A), s_d2.pll2cr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E0C8), s_d2.pll2ccr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E04E), s_d2.pll2ccr2);
        try std.testing.expectEqual(@as(?u32, 0x4001_E055), s_d2.scickcr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E057), s_d2.spickcr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E05F), s_d2.lcdckcr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E076), s_d2.canfdckcr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E077), s_d2.usb60ckcr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E078), s_d2.i3cckcr);
        try std.testing.expectEqual(@as(u32, 0x4001_E00C), s_d2.sbycr);
        try std.testing.expectEqual(@as(u32, 0x4001_EA00), s_d2.dpsbycr);
        try std.testing.expectEqual(@as(?u32, 0x4001_EA90), s_d2.lpscr);
        // NPU power-domain control is RA8P1-only
        try std.testing.expectEqual(@as(?u32, null), s_d2.pdctrnpu);
        try std.testing.expectEqual(@as(?u32, 0x4001_E114), s_p1.pdctrnpu);

        // RA8E1 has PLL2CCR at 0x048 (distinct from RA8D2 0x0C8)
        try std.testing.expectEqual(@as(?u32, 0x4001_E048), s_e1.pll2ccr);
        try std.testing.expectEqual(@as(?u32, null), s_e1.eswckcr);

        // RA4T1 has shifted DPSBYCR (0x400) and I3CCKCR (0x079), no PLL2
        try std.testing.expectEqual(@as(u32, 0x4001_E400), s_t1.dpsbycr);
        try std.testing.expectEqual(@as(?u32, 0x4001_E079), s_t1.i3cckcr);
        try std.testing.expectEqual(@as(?u32, null), s_t1.pll2cr);
        try std.testing.expectEqual(@as(?u32, null), s_t1.sckdivcr2);
    }

    test "pinmux models PORT/PFS/PMISC geometry, PWPR unlock, PSEL encodings, and 3-step routing" {
        const pm8 = tm.pinmux.forDevice(.ra8d2);
        const pme1 = tm.pinmux.forDevice(.ra8e1);
        const pm4 = tm.pinmux.forDevice(.ra4t1);

        try std.testing.expectEqual(@as(?u32, 0x4040_0000), pm8.portBase(0));
        try std.testing.expectEqual(@as(?u32, 0x4040_01C0), pm8.portBase(14));
        try std.testing.expectEqual(@as(?u32, null), pm8.portBase(15));
        try std.testing.expectEqual(@as(?u32, 0x4040_0800), pm8.pfsAddr(0, 0));
        try std.testing.expectEqual(@as(?u32, 0x4040_0844), pm8.pfsAddr(1, 1));
        try std.testing.expectEqual(@as(u32, 0x4040_0D0C), pm8.pwprAddr());
        try std.testing.expectEqual(@as(u32, 0x4040_0D14), pm8.pwprsAddr());
        try std.testing.expectEqual(@as(?u32, 0x4040_0D30), pm8.pmsarAddr(0));

        // RA8E1 has 10 ports (0..9)
        try std.testing.expect(pme1.hasPort(9));
        try std.testing.expect(!pme1.hasPort(10));

        // RA4T1 has 0x4008_0000 base, sparse ports 0..5 & 8, PWPR +0x003, PWPRS +0x005
        try std.testing.expectEqual(@as(?u32, 0x4008_0000), pm4.portBase(0));
        try std.testing.expectEqual(@as(?u32, null), pm4.portBase(6));
        try std.testing.expectEqual(@as(?u32, null), pm4.portBase(7));
        try std.testing.expectEqual(@as(?u32, 0x4008_0100), pm4.portBase(8));
        try std.testing.expectEqual(@as(?u32, 0x4008_0880), pm4.pfsAddr(2, 0));
        try std.testing.expectEqual(@as(u32, 0x4008_0D03), pm4.pwprAddr());
        try std.testing.expectEqual(@as(u32, 0x4008_0D05), pm4.pwprsAddr());
        try std.testing.expectEqual(@as(?u32, 0x4008_0D10), pm4.pmsarAddr(0));

        // Pin pack/unpack & flat index
        const p501 = tm.pinmux.Pin{ .port = 5, .pin = 1 };
        try std.testing.expectEqual(@as(u16, 0x0501), p501.toRaw());
        try std.testing.expectEqual(@as(?tm.pinmux.Pin, p501), tm.pinmux.Pin.fromRaw(0x0501));
        try std.testing.expectEqual(@as(?tm.pinmux.Pin, null), tm.pinmux.Pin.fromRaw(0x0510));
        try std.testing.expectEqual(@as(u16, 81), p501.flatIndex());

        // Glitch-free 3-step PSEL routing sequence (HUM 20.2.4)
        const steps = tm.pinmux.pfs.routeSteps(tm.pinmux.psel.sci_even, tm.pinmux.Dscr.high_speed_high.bits());
        try std.testing.expectEqual(@as(u32, 0x0000_0800), steps[0]);
        try std.testing.expectEqual(@as(u32, 0x0400_0800), steps[1]);
        try std.testing.expectEqual(@as(u32, 0x0401_0800), steps[2]);
        try std.testing.expectEqual(tm.pinmux.psel.sci_even, tm.pinmux.pfs.decodePsel(steps[2]));
    }

    test "board profiles cover CPU1 CTCM/STCM, RA8D2 non-SDRAM profile, and RA8E1 UIDR/OSPI XIP" {
        // Dual-core profiles carry 64 KiB CPU1 CTCM/STCM
        for ([_]tm.board.Profile{ .ek_ra8d2_dualcore, .ra8d2_dualcore_no_sdram, .ra8p1_dap_ereader }) |prof| {
            const b = tm.board.BoardMemmap.fromProfile(prof);
            try b.validateForDevice(prof.deviceId());
            try std.testing.expectEqual(tm.board.Region{ .base = 0x0000_0000, .size = 64 * 1024 }, b.cpu1_ctcm.?);
            try std.testing.expectEqual(tm.board.Region{ .base = 0x2000_0000, .size = 64 * 1024 }, b.cpu1_stcm.?);
        }

        // Non-SDRAM RA8D2 dual-core profile (for ra8-espresso-controller)
        const no_sdram = tm.board.ra8d2_dualcore_no_sdram;
        try std.testing.expect(!no_sdram.has_sdram);
        try std.testing.expect(no_sdram.sdram.isEmpty());
        try no_sdram.validateForDevice(.ra8d2);

        var bad_no_sdram = no_sdram;
        bad_no_sdram.sdram.size = 0x1000;
        try std.testing.expectError(error.ExceedsSiliconCapacity, bad_no_sdram.validate());

        var bad_ctcm = no_sdram;
        bad_ctcm.cpu1_ctcm = .{ .base = 0x0000_0000, .size = 128 * 1024 }; // > 64 KiB M33 CTCM
        try std.testing.expectError(error.ExceedsSiliconCapacity, bad_ctcm.validate());

        // RA8E1 UIDR + OSPI CS0/CS1 XIP windows
        const e1 = tm.board.fpb_ra8e1;
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0300_8190, .size = 0x10 }, e1.uidr.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x8000_0000, .size = 0x1000_0000 }, e1.ospi_cs0.?);
        try std.testing.expectEqual(tm.board.Region{ .base = 0x9000_0000, .size = 0x1000_0000 }, e1.ospi_cs1.?);

        // RA4T1 UIDR present, OSPI rejected
        const t1 = tm.board.fpb_ra4t1;
        try std.testing.expectEqual(tm.board.Region{ .base = 0x0100_8190, .size = 0x10 }, t1.uidr.?);
        var t1_ospi = t1;
        t1_ospi.ospi_cs0 = .{ .base = 0x8000_0000, .size = 0x1000 };
        try std.testing.expectError(error.ExceedsSiliconCapacity, t1_ospi.validate());
    }
};
