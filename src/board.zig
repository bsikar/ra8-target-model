//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Board physical memory maps for EK-RA8D2, RA8P1, FPB-RA8E1, and FPB-RA4T1.

const bus = @import("bus.zig");
const device = @import("device.zig");

/// Exclusive upper bound of the 32-bit Armv8-M physical address space (`2^32`).
pub const address_space_end: u64 = @as(u64, 1) << 32;
/// Minimum required alignment (bytes) for board linker-script regions.
pub const min_region_alignment: u32 = 256;

/// A physical or aliased memory region declared by a board linker script.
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

fn idauToSecure(addr: u32) ?u32 {
    if (addr >= bus.idau_low_space_limit) return null;
    if ((addr & bus.idau_ns_alias_offset) == 0) return null;
    return addr & ~bus.idau_ns_alias_offset;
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
    InvalidSecureAliasBit,
    InvalidNoinitPlacement,
    ExceedsSiliconCapacity,
    InvalidNsAliasBit,
    InvalidNsSramBacking,
    InvalidNsMramBacking,
};

/// Linker-script memory regions for a dual-core RA8 board.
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

    /// Return the 8 physical (Secure-view) memory regions of this board.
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

    /// Return all 10 declared board regions (8 physical + 2 Non-Secure aliases).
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

    /// Validate structural, alignment, address-space, disjointness, silicon
    /// capacity, and TrustZone / IDAU alias backing invariants.
    pub fn validate(self: BoardMemmap) ValidationError!void {
        const all_regs = self.allRegions();
        for (all_regs) |r| {
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
        }

        const phys = self.physicalRegions();
        for (phys, 0..) |r, i| {
            if ((r.base & bus.idau_ns_alias_offset) != 0) return error.InvalidSecureAliasBit;
            for (phys[i + 1 ..]) |other| {
                if (r.overlaps(other)) return error.OverlappingPhysicalRegions;
            }
        }

        if (@as(u64, self.noinit.base) != self.sram.end()) return error.InvalidNoinitPlacement;

        if (!withinWindow(self.mram, device.mem.mram_base, device.capacity.mram_bytes) or
            !withinWindow(self.itcm, device.mem.itcm_base, device.capacity.m85_itcm_bytes) or
            !withinWindow(self.dtcm, device.mem.dtcm_base, device.capacity.m85_dtcm_bytes) or
            !withinWindow(self.sram, device.mem.sram_base, device.capacity.user_sram_bytes) or
            !withinWindow(self.noinit, device.mem.sram_base, device.capacity.user_sram_bytes))
        {
            return error.ExceedsSiliconCapacity;
        }

        const ns_mram_base = idauToSecure(self.ns_mram.base) orelse return error.InvalidNsAliasBit;
        const ns_sram_base = idauToSecure(self.ns_sram.base) orelse return error.InvalidNsAliasBit;

        const ns_mram_phys = Region{ .base = ns_mram_base, .size = self.ns_mram.size };
        if (!withinWindow(ns_mram_phys, self.mram.base, self.mram.size) or
            self.ofs_cfg.overlaps(ns_mram_phys) or
            self.ofs_otp.overlaps(ns_mram_phys))
        {
            return error.InvalidNsMramBacking;
        }

        const ns_sram_phys = Region{ .base = ns_sram_base, .size = self.ns_sram.size };
        if (@as(u64, ns_sram_phys.base) != self.noinit.end() or
            !withinWindow(ns_sram_phys, device.mem.sram_base, device.mem.sram_size))
        {
            return error.InvalidNsSramBacking;
        }
        for (phys) |r| {
            if (r.overlaps(ns_sram_phys)) return error.InvalidNsSramBacking;
        }
    }
};

/// Renesas EK-RA8D2 v1 evaluation kit memory map.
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

/// Renesas RA8P1 (R7KA8P1KFLCAC) target board memory map (shares EK-RA8D2 layout).
pub const ra8p1: BoardMemmap = ek_ra8d2;

/// Linker-script and silicon memory regions for a single-core RA board
/// (`fpb_ra8e1`, `fpb_ra4t1`).
pub const SingleCoreBoardMemmap = struct {
    code_flash: Region,
    data_flash: Region,
    sram: Region,
    itcm: ?Region = null,
    dtcm: ?Region = null,
    standby_sram: ?Region = null,

    /// Return the canonical single-core board memory map for `id`, or `null`
    /// for dual-core MCUs (see `BoardMemmap.fromDeviceId`).
    pub fn fromDeviceId(id: device.DeviceId) ?SingleCoreBoardMemmap {
        return switch (id) {
            .ra8e1 => fpb_ra8e1,
            .ra4t1 => fpb_ra4t1,
            .ra8d2, .ra8p1 => null,
        };
    }

    /// Validate all declared regions: non-empty, 32-bit in-bounds, aligned to
    /// `min_region_alignment`, Secure-view (`bit[28] == 0`), and pairwise
    /// non-overlapping.
    pub fn validate(self: SingleCoreBoardMemmap) ValidationError!void {
        const candidates = [6]?Region{
            self.code_flash,
            self.data_flash,
            self.sram,
            self.itcm,
            self.dtcm,
            self.standby_sram,
        };
        var present: [6]Region = undefined;
        var count: usize = 0;
        for (candidates) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if ((r.base & bus.idau_ns_alias_offset) != 0) return error.InvalidSecureAliasBit;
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
};

/// Renesas FPB-RA4T1 (`R7FA4T1BB3CFM`, single-core Cortex-M33) memory map
/// (`R01UH0999EJ0140` / `R20UT5524EG0100`).
pub const fpb_ra4t1 = SingleCoreBoardMemmap{
    .code_flash = .{ .base = 0x0000_0000, .size = 256 * 1024 },
    .data_flash = .{ .base = 0x0800_0000, .size = 4 * 1024 },
    .sram = .{ .base = 0x2000_0000, .size = 40 * 1024 },
};

comptime {
    if (ek_ra8d2.validate()) |_| {} else |_| @compileError("invalid ek_ra8d2 board memmap");
    if (ra8p1.validate()) |_| {} else |_| @compileError("invalid ra8p1 board memmap");
    if (fpb_ra8e1.validate()) |_| {} else |_| @compileError("invalid fpb_ra8e1 board memmap");
    if (fpb_ra4t1.validate()) |_| {} else |_| @compileError("invalid fpb_ra4t1 board memmap");
}
