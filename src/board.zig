//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Board physical memory maps for EK-RA8D2 (single-image & dual-core),
//! RA8P1 (base & DAP/e-reader), FPB-RA8E1, and FPB-RA4T1.

const bus = @import("bus.zig");
const device = @import("device.zig");

/// Exclusive upper bound of the 32-bit Armv8-M physical address space (`2^32`).
pub const address_space_end: u64 = @as(u64, 1) << 32;
/// Minimum required alignment (bytes) for board linker-script regions.
pub const min_region_alignment: u32 = 256;
/// Minimum required alignment (bytes) for fixed hardware ROM / OTP windows
/// (`factory`, `code_opt`, `data_opt`), which sit on 4-byte word boundaries
/// rather than 256-byte linker section boundaries.
pub const min_rom_window_alignment: u32 = 4;

/// A physical or aliased memory region declared by a board linker script or
/// fixed hardware ROM/OTP window.
pub const Region = struct {
    base: u32,
    size: u32,

    /// True if the region has zero length.
    pub fn isEmpty(self: Region) bool {
        return self.size == 0;
    }

    /// Exclusive end address of the region.
    pub fn end(self: Region) u64 {
        return @as(u64, self.base) + self.size;
    }

    /// True if `[base, end())` fits within the 32-bit address space `[0, 2^32]`.
    pub fn isValid32(self: Region) bool {
        return self.end() <= address_space_end;
    }

    /// True if `alignment` is a non-zero power of two and both `base` and `size`
    /// are multiples of `alignment`.
    pub fn isAligned(self: Region, alignment: u32) bool {
        if (alignment == 0 or (alignment & (alignment - 1)) != 0) return false;
        const mask = alignment - 1;
        return (self.base & mask) == 0 and (self.size & mask) == 0;
    }

    /// True if `addr` falls within the half-open interval `[base, end())`.
    pub fn contains(self: Region, addr: u32) bool {
        if (self.size == 0) return false;
        const a: u64 = addr;
        return a >= self.base and a < self.end();
    }

    /// True if two non-empty regions share at least one address. Adjacent
    /// regions (`a.end() == b.base`) and empty regions do not overlap.
    pub fn overlaps(self: Region, other: Region) bool {
        if (self.size == 0 or other.size == 0) return false;
        return @as(u64, self.base) < other.end() and @as(u64, other.base) < self.end();
    }
};

/// The three bit[28]=1 IDAU Non-Secure alias bands below `idau_low_space_limit`
/// (`0x6000_0000`). External bus regions >= `0x6000_0000` (such as OSPI CS1 at
/// `0x9000_0000`) are NOT IDAU bit[28] aliases.
const idau_ns_bands = [_]Region{
    .{ .base = 0x1000_0000, .size = bus.idau_ns_alias_offset }, // NS Code
    .{ .base = 0x3000_0000, .size = bus.idau_ns_alias_offset }, // NS SRAM
    .{ .base = 0x5000_0000, .size = bus.idau_ns_alias_offset }, // NS Peripherals
};

/// Peripheral MMIO and Armv8-M PPB windows that physical memory regions must
/// never overlap (covers `R_SYSTEM` at `0x4001_E000`, all Secure/NS MMIO
/// `0x4000_0000..0x6000_0000`, and Cortex-M PPB `0xE000_0000..0xE010_0000`).
const reserved_mmio_windows = [_]Region{
    .{ .base = bus.periph_base, .size = bus.idau_low_space_limit - bus.periph_base },
    .{ .base = bus.core_ppb_base, .size = bus.ppb_window_size },
};

/// True if any byte in `[r.base, r.end())` falls inside an IDAU bit[28]=1
/// Non-Secure alias band below `bus.idau_low_space_limit`. Checks the entire
/// span (`r.base`, `r.end() - 1`, and interior crossings) while allowing valid
/// external memory >= `0x6000_0000` such as OSPI CS1 (`0x9000_0000`).
fn regionTouchesIdauNsAlias(r: Region) bool {
    if (r.isEmpty()) return false;
    for (idau_ns_bands) |band| {
        if (r.overlaps(band)) return true;
    }
    return false;
}

/// True if any byte in `[r.base, r.end())` overlaps peripheral MMIO (including
/// `R_SYSTEM` at `0x4001_E000`) or Armv8-M PPB space.
fn regionOverlapsMmio(r: Region) bool {
    if (r.isEmpty()) return false;
    for (reserved_mmio_windows) |win| {
        if (r.overlaps(win)) return true;
    }
    return false;
}

fn idauToSecure(addr: u32) ?u32 {
    if (addr >= bus.idau_low_space_limit) return null;
    if ((addr & bus.idau_ns_alias_offset) == 0) return null;
    return addr & ~bus.idau_ns_alias_offset;
}

/// Translate an entire Non-Secure IDAU alias region `[r.base, r.end())` to its
/// Secure backing region, ensuring BOTH `r.base` and `r.end() - 1` lie inside
/// the same IDAU NS alias band (preventing cross-band overflows).
fn idauRegionToSecure(r: Region) ?Region {
    if (r.isEmpty() or !r.isValid32()) return null;
    const last: u32 = @intCast(r.end() - 1);
    const sec_base = idauToSecure(r.base) orelse return null;
    const sec_last = idauToSecure(last) orelse return null;
    if ((r.base >> 28) != (last >> 28)) return null;
    if ((sec_base >> 28) != (sec_last >> 28)) return null;
    return .{ .base = sec_base, .size = r.size };
}

fn withinWindow(r: Region, win_base: u32, win_size: u32) bool {
    if (r.size == 0 or win_size == 0) return false;
    return @as(u64, r.base) >= win_base and r.end() <= @as(u64, win_base) + win_size;
}

/// Schema validation errors returned by `BoardMemmap.validate` and `SingleCoreBoardMemmap.validate`.
pub const ValidationError = error{
    EmptyRegion,
    AddressSpaceOverflow,
    UnalignedRegion,
    OverlappingPhysicalRegions,
    OverlapsMmio,
    InvalidSecureAliasBit,
    InvalidNoinitPlacement,
    ExceedsSiliconCapacity,
    InvalidNsAliasBit,
    InvalidNsSramBacking,
    InvalidNsMramBacking,
};

/// Named dual-core RA8 board memory profiles.
pub const Profile = enum {
    ek_ra8d2,
    ek_ra8d2_dualcore,
    ra8p1,
    ra8p1_dap_ereader,
};

/// Linker-script memory regions for a dual-core RA8 board.
///
/// The first 10 fields preserve the canonical EK-RA8D2 single-image layout.
/// Optional fields (`cpu1_mram`, `cpu1_sram`, `shared_ipc_sram`, `ospi_cs0`,
/// `ospi_cs1`) model dual-core partitions, shared IPC SRAM, and external Octal
/// SPI flash/RAM windows.
pub const BoardMemmap = struct {
    mram: Region,
    ofs_cfg: Region,
    ofs_otp: Region,
    itcm: Region,
    dtcm: Region,
    sram: Region,
    noinit: Region,
    sdram: Region,
    ns_mram: Region,
    ns_sram: Region,
    cpu1_mram: ?Region = null,
    cpu1_sram: ?Region = null,
    shared_ipc_sram: ?Region = null,
    ospi_cs0: ?Region = null,
    ospi_cs1: ?Region = null,

    /// Return the 8 core physical (Secure-view) memory regions of this board.
    pub fn physicalRegions(self: BoardMemmap) [8]Region {
        return .{
            self.itcm,
            self.mram,
            self.ofs_cfg,
            self.ofs_otp,
            self.dtcm,
            self.sram,
            self.noinit,
            self.sdram,
        };
    }

    /// Return the 5 optional physical regions (`cpu1_mram`, `cpu1_sram`,
    /// `shared_ipc_sram`, `ospi_cs0`, `ospi_cs1`).
    pub fn optionalPhysicalRegions(self: BoardMemmap) [5]?Region {
        return .{
            self.cpu1_mram,
            self.cpu1_sram,
            self.shared_ipc_sram,
            self.ospi_cs0,
            self.ospi_cs1,
        };
    }

    /// Return all 10 required board regions (8 core physical + 2 Non-Secure aliases).
    pub fn allRegions(self: BoardMemmap) [10]Region {
        return .{
            self.itcm,
            self.mram,
            self.ofs_cfg,
            self.ofs_otp,
            self.dtcm,
            self.sram,
            self.noinit,
            self.sdram,
            self.ns_mram,
            self.ns_sram,
        };
    }

    /// Return the canonical dual-core board memory map for `id`, or `null`
    /// for single-core MCUs (see `SingleCoreBoardMemmap.fromDeviceId`).
    pub fn fromDeviceId(id: device.DeviceId) ?BoardMemmap {
        return switch (id) {
            .ra8d2 => ek_ra8d2,
            .ra8p1 => ra8p1,
            .ra8e1, .ra4t1 => null,
        };
    }

    /// Return the board memory map for a named dual-core `Profile`.
    pub fn fromProfile(profile: Profile) BoardMemmap {
        return switch (profile) {
            .ek_ra8d2 => ek_ra8d2,
            .ek_ra8d2_dualcore => ek_ra8d2_dualcore,
            .ra8p1 => ra8p1,
            .ra8p1_dap_ereader => ra8p1_dap_ereader,
        };
    }

    /// Validate structural, alignment, address-space, IDAU bit[28] boundary,
    /// MMIO non-overlap, pairwise disjointness, silicon capacity, and
    /// TrustZone / IDAU alias backing invariants.
    pub fn validate(self: BoardMemmap) ValidationError!void {
        const all_regs = self.allRegions();
        for (all_regs) |r| {
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
        }

        const opt_phys = self.optionalPhysicalRegions();
        var phys_buf: [13]Region = undefined;
        var phys_count: usize = 0;
        for (self.physicalRegions()) |r| {
            phys_buf[phys_count] = r;
            phys_count += 1;
        }
        for (opt_phys) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            phys_buf[phys_count] = r;
            phys_count += 1;
        }
        const phys = phys_buf[0..phys_count];

        for (phys, 0..) |r, i| {
            if (regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            for (phys[i + 1 ..]) |other| {
                if (r.overlaps(other)) return error.OverlappingPhysicalRegions;
            }
        }

        for (phys) |r| {
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
        }

        if (@as(u64, self.noinit.base) != self.sram.end()) return error.InvalidNoinitPlacement;

        const cap = device.capacity;
        if (!withinWindow(self.mram, device.mem.mram_base, cap.mram_bytes) or
            !withinWindow(self.itcm, device.mem.itcm_base, cap.m85_itcm_bytes) or
            !withinWindow(self.dtcm, device.mem.dtcm_base, cap.m85_dtcm_bytes) or
            !withinWindow(self.sram, device.mem.sram_base, cap.user_sram_bytes) or
            !withinWindow(self.noinit, device.mem.sram_base, cap.user_sram_bytes) or
            !withinWindow(self.ofs_cfg, cap.extra_mram_base, cap.extra_mram_window_bytes) or
            !withinWindow(self.ofs_otp, cap.extra_mram_base, cap.extra_mram_window_bytes))
        {
            return error.ExceedsSiliconCapacity;
        }

        if (self.cpu1_mram) |r| {
            if (!withinWindow(r, device.mem.mram_base, cap.mram_bytes)) return error.ExceedsSiliconCapacity;
        }
        if (self.cpu1_sram) |r| {
            if (!withinWindow(r, device.mem.sram_base, cap.user_sram_bytes)) return error.ExceedsSiliconCapacity;
        }
        if (self.shared_ipc_sram) |r| {
            if (!withinWindow(r, device.mem.sram_base, cap.user_sram_bytes)) return error.ExceedsSiliconCapacity;
        }
        if (self.ospi_cs0) |r| {
            if (!withinWindow(r, device.mem.ospi_cs0_base, cap.ospi_cs_window_bytes)) return error.ExceedsSiliconCapacity;
        }
        if (self.ospi_cs1) |r| {
            if (!withinWindow(r, device.mem.ospi_cs1_base, cap.ospi_cs_window_bytes)) return error.ExceedsSiliconCapacity;
        }

        const ns_mram_phys = idauRegionToSecure(self.ns_mram) orelse return error.InvalidNsAliasBit;
        const ns_sram_phys = idauRegionToSecure(self.ns_sram) orelse return error.InvalidNsAliasBit;

        if (!withinWindow(ns_mram_phys, self.mram.base, self.mram.size) or
            self.ofs_cfg.overlaps(ns_mram_phys) or
            self.ofs_otp.overlaps(ns_mram_phys))
        {
            return error.InvalidNsMramBacking;
        }
        if (self.cpu1_mram) |c1_mram| {
            if (c1_mram.overlaps(ns_mram_phys)) return error.InvalidNsMramBacking;
        }

        // Validate NS SRAM physical backing against silicon `user_sram_bytes`
        // (distinct from the software allocation floor `device.mem.sram_size`).
        if (@as(u64, ns_sram_phys.base) != self.noinit.end() or
            !withinWindow(ns_sram_phys, device.mem.sram_base, cap.user_sram_bytes))
        {
            return error.InvalidNsSramBacking;
        }
        for (phys) |r| {
            if (r.overlaps(ns_sram_phys)) return error.InvalidNsSramBacking;
        }

        if (!withinWindow(self.sdram, device.mem.sdram_base, cap.sdram_window_bytes)) {
            return error.ExceedsSiliconCapacity;
        }
    }
};

/// Renesas EK-RA8D2 v1 evaluation kit single-image memory map.
pub const ek_ra8d2 = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x0010_0000 },
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0x0400_0000 },
    .ns_mram = .{ .base = 0x1208_0000, .size = 0x0008_0000 },
    .ns_sram = .{ .base = 0x3210_0000, .size = 0x000A_0000 },
};

/// Renesas EK-RA8D2 v1 dual-core (CPU0 M85 + CPU1 M33 + shared IPC + OSPI CS1
/// `IS25LX512M` 64 MiB Octo-SPI NOR) memory map. Matches `cpu1_memory_map.zon`
/// (`CPU1_MRAM` 256 KiB @ `0x020C_0000`, `CPU1_SRAM` 64 KiB @ `0x2219_0000`)
/// and `ns_memory_map.zon` (`NS_MRAM` 256 KiB, `NS_SRAM` 512 KiB) with zero
/// overlap between CPU0, NS, shared IPC, and CPU1 partitions.
pub const ek_ra8d2_dualcore = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x000C_0000 }, // 768 KiB CPU0 MRAM
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0x0400_0000 },
    .ns_mram = .{ .base = 0x1208_0000, .size = 0x0004_0000 }, // 256 KiB NS MRAM inside CPU0 window
    .ns_sram = .{ .base = 0x3210_0000, .size = 0x0008_0000 }, // 512 KiB NS SRAM
    .cpu1_mram = .{ .base = 0x020C_0000, .size = 0x0004_0000 }, // 256 KiB CPU1 MRAM
    .cpu1_sram = .{ .base = 0x2219_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 SRAM
    .shared_ipc_sram = .{ .base = 0x2218_0000, .size = 0x0001_0000 }, // 64 KiB shared IPC SRAM
    .ospi_cs0 = null,
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x0400_0000 }, // 64 MiB Octo-SPI NOR on OM_0_CS1
};

/// Renesas RA8P1 (R7KA8P1KFLCAC) base target board memory map (shares EK-RA8D2 layout).
pub const ra8p1: BoardMemmap = ek_ra8d2;

/// Renesas RA8P1 DAP & E-Reader product dual-core memory map
/// (`bsikar/ra8-dap-ereader`: 960 KiB CPU0 MRAM + 64 KiB CPU1 audio DSP MRAM,
/// 512 KiB `.fwapp` sandbox NS SRAM + 64 KiB shared IPC + 64 KiB CPU1 audio
/// SRAM, 64 MiB SDRAM `IS42S16320F-6BLI`, 64 MiB OSPI0 CS1 NOR `IS25LX512M-JHLE`).
pub const ra8p1_dap_ereader = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x000F_0000 }, // 960 KiB CPU0 MRAM (64K boot + 896K slot A)
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0x0400_0000 }, // 64 MiB SDRAM
    .ns_mram = .{ .base = 0x1208_0000, .size = 0x0007_0000 }, // 448 KiB NS MRAM inside CPU0 window
    .ns_sram = .{ .base = 0x3210_0000, .size = 0x0008_0000 }, // 512 KiB .fwapp sandbox SRAM
    .cpu1_mram = .{ .base = 0x020F_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 audio DSP MRAM
    .cpu1_sram = .{ .base = 0x2219_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 audio SRAM
    .shared_ipc_sram = .{ .base = 0x2218_0000, .size = 0x0001_0000 }, // 64 KiB shared IPC mailbox
    .ospi_cs0 = null,
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x0400_0000 }, // 64 MiB IS25LX512M-JHLE on OM_0_CS1
};

/// Linker-script and silicon memory regions for a single-core RA board
/// (`fpb_ra8e1`, `fpb_ra4t1`), including fixed hardware factory/option windows.
pub const SingleCoreBoardMemmap = struct {
    code_flash: Region,
    data_flash: Region,
    sram: Region,
    itcm: ?Region = null,
    dtcm: ?Region = null,
    standby_sram: ?Region = null,
    /// Read-only Factory Flash (`PNR0..3`, `UIDR`, `MCUVER`).
    factory: ?Region = null,
    /// Code Flash Option-Setting Memory (`OFS0/1`, `BPS`, `SAS`, etc.).
    code_opt: ?Region = null,
    /// Data Flash Option-Setting Memory (`RA8E1` only; `null` on `RA4T1`).
    data_opt: ?Region = null,

    /// Return the canonical single-core board memory map for `id`, or `null`
    /// for dual-core MCUs (see `BoardMemmap.fromDeviceId`).
    pub fn fromDeviceId(id: device.DeviceId) ?SingleCoreBoardMemmap {
        return switch (id) {
            .ra8e1 => fpb_ra8e1,
            .ra4t1 => fpb_ra4t1,
            .ra8d2, .ra8p1 => null,
        };
    }

    /// Validate all declared regions: non-empty, 32-bit in-bounds, properly
    /// aligned (256 B for programmable regions, 4 B for fixed factory/option
    /// ROM windows), Secure-view (never entering an IDAU bit[28]=1 NS band),
    /// disjoint from peripheral MMIO/PPB, and pairwise non-overlapping.
    pub fn validate(self: SingleCoreBoardMemmap) ValidationError!void {
        const linker_candidates = [6]?Region{
            self.code_flash,
            self.data_flash,
            self.sram,
            self.itcm,
            self.dtcm,
            self.standby_sram,
        };
        const rom_candidates = [3]?Region{
            self.factory,
            self.code_opt,
            self.data_opt,
        };
        var present: [9]Region = undefined;
        var count: usize = 0;

        for (linker_candidates) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if (regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            present[count] = r;
            count += 1;
        }
        for (rom_candidates) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_rom_window_alignment)) return error.UnalignedRegion;
            if (regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            present[count] = r;
            count += 1;
        }
        for (0..count) |i| {
            for (i + 1..count) |j| {
                if (present[i].overlaps(present[j])) return error.OverlappingPhysicalRegions;
            }
        }
    }
};

/// Renesas FPB-RA8E1 (`R7FA8E1AFDCFB`, single-core Cortex-M85) memory map
/// (`R01UH1129EJ0110` / `R20UT5474EG0100`). Note: RA8E1 has no SRAM0 at `0x2200_0000`.
pub const fpb_ra8e1 = SingleCoreBoardMemmap{
    .code_flash = .{ .base = 0x0200_0000, .size = 1024 * 1024 },
    .data_flash = .{ .base = 0x2700_0000, .size = 12 * 1024 },
    .sram = .{ .base = 0x2206_0000, .size = 512 * 1024 },
    .itcm = .{ .base = 0x0000_0000, .size = 16 * 1024 },
    .dtcm = .{ .base = 0x2000_0000, .size = 16 * 1024 },
    .standby_sram = .{ .base = 0x2600_0000, .size = 1024 },
    .factory = .{ .base = 0x0300_80F0, .size = 0x0000_00C4 },
    .code_opt = .{ .base = 0x0300_A100, .size = 0x0000_0200 },
    .data_opt = .{ .base = 0x2703_0050, .size = 0x0000_0828 },
};

/// Renesas FPB-RA4T1 (`R7FA4T1BB3CFM`, single-core Cortex-M33) memory map
/// (`R01UH0999EJ0140` / `R20UT5524EG0100`).
pub const fpb_ra4t1 = SingleCoreBoardMemmap{
    .code_flash = .{ .base = 0x0000_0000, .size = 256 * 1024 },
    .data_flash = .{ .base = 0x0800_0000, .size = 4 * 1024 },
    .sram = .{ .base = 0x2000_0000, .size = 40 * 1024 },
    .factory = .{ .base = 0x0100_80F0, .size = 0x0000_00C4 },
    .code_opt = .{ .base = 0x0100_A100, .size = 0x0000_0200 },
    .data_opt = null,
};

comptime {
    @setEvalBranchQuota(10_000);
    if (ek_ra8d2.validate()) |_| {} else |_| @compileError("invalid ek_ra8d2 board memmap");
    if (ek_ra8d2_dualcore.validate()) |_| {} else |_| @compileError("invalid ek_ra8d2_dualcore board memmap");
    if (ra8p1.validate()) |_| {} else |_| @compileError("invalid ra8p1 board memmap");
    if (ra8p1_dap_ereader.validate()) |_| {} else |_| @compileError("invalid ra8p1_dap_ereader board memmap");
    if (fpb_ra8e1.validate()) |_| {} else |_| @compileError("invalid fpb_ra8e1 board memmap");
    if (fpb_ra4t1.validate()) |_| {} else |_| @compileError("invalid fpb_ra4t1 board memmap");
}
