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

    /// True if the half-open interval `[addr, addr + len)` lies wholly within
    /// `[base, end())` without `u32` wraparound. Empty regions contain nothing.
    pub fn containsRange(self: Region, addr: u32, len: u32) bool {
        if (self.size == 0) return false;
        const start: u64 = addr;
        const stop: u64 = start + len;
        if (len == 0) return start >= self.base and start < self.end();
        return start >= self.base and stop <= self.end();
    }

    /// True if non-empty region `other` lies wholly inside non-empty `self`.
    pub fn containsRegion(self: Region, other: Region) bool {
        if (self.size == 0 or other.size == 0) return false;
        return @as(u64, other.base) >= self.base and other.end() <= self.end();
    }

    /// True if two non-empty regions share at least one address. Adjacent
    /// regions (`a.end() == b.base`) and empty regions do not overlap.
    pub fn overlaps(self: Region, other: Region) bool {
        if (self.size == 0 or other.size == 0) return false;
        return @as(u64, self.base) < other.end() and @as(u64, other.base) < self.end();
    }

    /// Return the byte offset `addr - base` if `addr` lies inside `self`, else `null`.
    pub fn offsetOf(self: Region, addr: u32) ?u32 {
        if (!self.contains(addr)) return null;
        return addr - self.base;
    }

    /// Return a checked sub-region `[base + offset, base + offset + len)` within
    /// a valid 32-bit region without `u32` overflow, or `null` if out of bounds.
    pub fn subrange(self: Region, offset: u32, len: u32) ?Region {
        if (!self.isValid32()) return null;
        const rel_end: u64 = @as(u64, offset) + len;
        if (rel_end > self.size) return null;
        const sub_base: u64 = @as(u64, self.base) + offset;
        if (sub_base >= address_space_end) return null;
        return .{ .base = @intCast(sub_base), .size = len };
    }

    /// Return the overlapping intersection of two non-empty regions, or `null`
    /// if they are disjoint, adjacent, or either is empty.
    pub fn intersect(self: Region, other: Region) ?Region {
        if (!self.overlaps(other)) return null;
        const lo: u64 = @max(@as(u64, self.base), @as(u64, other.base));
        const hi: u64 = @min(self.end(), other.end());
        return .{
            .base = @intCast(lo),
            .size = @intCast(hi - lo),
        };
    }
};

/// Schema validation errors returned by `BoardMemmap.validate`.
pub const ValidationError = error{
    EmptyRegion,
    AddressSpaceOverflow,
    UnalignedRegion,
    OverlappingPhysicalRegions,
    InvalidSecureAliasBit,
    InvalidNoinitPlacement,
    InvalidNsAliasBit,
    InvalidNsSramBacking,
    InvalidNsMramBacking,
};

/// Linker-script memory regions for an RA8 board.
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

    /// Validate structural, alignment, address-space, disjointness, and
    /// TrustZone / IDAU alias backing invariants for this board memory map.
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

        const ns_mram_base = bus.idauToSecure(self.ns_mram.base) orelse return error.InvalidNsAliasBit;
        const ns_sram_base = bus.idauToSecure(self.ns_sram.base) orelse return error.InvalidNsAliasBit;

        const ns_mram_phys = Region{ .base = ns_mram_base, .size = self.ns_mram.size };
        if (!self.mram.containsRegion(ns_mram_phys) or
            self.ofs_cfg.overlaps(ns_mram_phys) or
            self.ofs_otp.overlaps(ns_mram_phys))
        {
            return error.InvalidNsMramBacking;
        }

        const ns_sram_phys = Region{ .base = ns_sram_base, .size = self.ns_sram.size };
        if (self.sram.overlaps(ns_sram_phys) or
            self.noinit.overlaps(ns_sram_phys) or
            @as(u64, ns_sram_phys.base) != self.noinit.end())
        {
            return error.InvalidNsSramBacking;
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

/// Renesas RA8P1 (R7KA8P1KFLCAC) target board memory map.
pub const ra8p1 = BoardMemmap{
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
