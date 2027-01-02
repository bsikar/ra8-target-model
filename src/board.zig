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
/// Hardware granularity (bytes) of Renesas RA8 `SRAMSABARn` TrustZone IDAU
/// per-bank Secure/Non-Secure boundary registers (8 KiB steps, HUM Table 51.1).
pub const sram_idau_granularity: u32 = 8 * 1024;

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

/// Peripheral MMIO, Armv8-M PPB, and Armv8-M Execute-Never `Vendor_SYS`
/// windows that physical memory regions must never overlap (`0x4000_0000..0x6000_0000`
/// and `0xE000_0000..0xFFFF_FFFF`).
const reserved_mmio_windows = [_]Region{
    .{ .base = bus.periph_base, .size = bus.idau_low_space_limit - bus.periph_base },
    .{ .base = bus.core_ppb_base, .size = bus.ppb_window_size },
    .{ .base = bus.vendor_sys_base, .size = bus.vendor_sys_window_size },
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
/// `R_SYSTEM` at `0x4001_E000`), Armv8-M PPB, or Execute-Never `Vendor_SYS`.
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

/// Schema validation errors returned by `BoardMemmap.validate`,
/// `BoardMemmap.validateForDevice`, `SingleCoreBoardMemmap.validate`, and
/// `SingleCoreBoardMemmap.validateForDevice`.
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
    UnsupportedDevice,
};

/// Named dual-core RA8 board memory profiles.
pub const Profile = enum {
    ek_ra8d2,
    ek_ra8d2_dualcore,
    ra8d2_dualcore_no_sdram,
    ra8p1,
    ra8p1_dap_ereader,

    /// Return the target MCU `DeviceId` corresponding to this profile.
    pub fn deviceId(self: Profile) device.DeviceId {
        return switch (self) {
            .ek_ra8d2, .ek_ra8d2_dualcore, .ra8d2_dualcore_no_sdram => .ra8d2,
            .ra8p1, .ra8p1_dap_ereader => .ra8p1,
        };
    }
};

/// Linker-script memory regions for a dual-core RA8 board.
///
/// The first 10 fields preserve the canonical EK-RA8D2 single-image layout.
/// Optional fields (`cpu1_mram`, `cpu1_sram`, `shared_ipc_sram`, `ospi_cs0`,
/// `ospi_cs1`) model dual-core partitions, shared IPC SRAM, and external Octal
/// SPI flash/RAM windows.
///
/// Code MRAM and per-bank SRAM partitions must obey Renesas TrustZone IDAU
/// monotonic Secure-below-Non-Secure splits (`RA8D2` HUM Table 51.1/51.2):
/// - Code MRAM has a single monotonic split (`PSCU.CMSAMON`): all Secure MRAM
///   regions sit strictly below `ns_mram`, and `ns_mram` may never start at
///   `mram.base` (Secure reset vectors). `cpu1_mram` may be either Secure
///   (bit[28]=0, placed below `ns_mram`) or Non-Secure (bit[28]=1, placed above
///   all Secure MRAM and disjoint from `ns_mram`).
/// - Each physical SRAM bank (`device.sram_banks.forDevice(id)`) has a single
///   monotonic S-below-NS split (`SRAMSABARn` in 8 KiB steps).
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
    /// CPU1 (Cortex-M33) private 64 KiB Code TCM (`0x0000_0000`, banked per core).
    cpu1_ctcm: ?Region = null,
    /// CPU1 (Cortex-M33) private 64 KiB System TCM (`0x2000_0000`, banked per core).
    cpu1_stcm: ?Region = null,
    /// True when external SDRAM is populated (`sdram` must be non-empty).
    /// Set `false` for on-chip-only RA8D2 boards such as `ra8-espresso-controller`.
    has_sdram: bool = true,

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
            .ra8d2_dualcore_no_sdram => ra8d2_dualcore_no_sdram,
            .ra8p1 => ra8p1,
            .ra8p1_dap_ereader => ra8p1_dap_ereader,
        };
    }

    /// Validate structural, alignment, address-space, IDAU bit[28] boundary,
    /// MMIO/PPB/Vendor_SYS non-overlap, pairwise disjointness, silicon capacity,
    /// and monotonic Code MRAM / SRAM IDAU backing invariants.
    ///
    /// Call `validateForDevice(id)` in addition (or instead) to enforce
    /// per-bank `SRAMSABARn` monotonic S-below-NS ordering against the exact
    /// physical SRAM banks of `RA8D2` (4 banks) vs `RA8P1` (2 banks).
    pub fn validate(self: BoardMemmap) ValidationError!void {
        const all_regs = self.allRegions();
        for (all_regs, 0..) |r, idx| {
            const is_sdram = idx == 7;
            if (is_sdram and !self.has_sdram) {
                if (!r.isEmpty()) return error.ExceedsSiliconCapacity;
                continue;
            }
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
        }

        // Validate CPU1-private CTCM/STCM (banked per core at 0x0000_0000 and
        // 0x2000_0000, separate from CPU0's ITCM/DTCM).
        const cap_tcm = device.capacity;
        if (self.cpu1_ctcm) |r| {
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if (regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            if (!withinWindow(r, device.mem.ctcm_base, cap_tcm.m33_ctcm_bytes)) return error.ExceedsSiliconCapacity;
        }
        if (self.cpu1_stcm) |r| {
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if (regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            if (!withinWindow(r, device.mem.stcm_base, cap_tcm.m33_stcm_bytes)) return error.ExceedsSiliconCapacity;
        }

        // `cpu1_mram` may be either Secure (bit[28]=0, below CMS) or Non-Secure
        // (bit[28]=1, above CMS). Track its physical backing separately when NS.
        var cpu1_mram_is_ns = false;
        var cpu1_mram_phys: ?Region = null;
        if (self.cpu1_mram) |c1| {
            if (c1.isEmpty()) return error.EmptyRegion;
            if (!c1.isValid32()) return error.AddressSpaceOverflow;
            if (!c1.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if (regionTouchesIdauNsAlias(c1)) {
                const translated = idauRegionToSecure(c1) orelse return error.InvalidNsAliasBit;
                cpu1_mram_is_ns = true;
                cpu1_mram_phys = translated;
            } else {
                cpu1_mram_phys = c1;
            }
        }

        var phys_buf: [13]Region = undefined;
        var phys_count: usize = 0;
        for (self.physicalRegions()) |r| {
            phys_buf[phys_count] = r;
            phys_count += 1;
        }
        if (self.cpu1_mram) |c1| {
            if (!cpu1_mram_is_ns) {
                phys_buf[phys_count] = c1;
                phys_count += 1;
            }
        }
        const sec_opt = [_]?Region{
            self.cpu1_sram,
            self.shared_ipc_sram,
            self.ospi_cs0,
            self.ospi_cs1,
        };
        for (sec_opt) |maybe_r| {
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

        if (cpu1_mram_phys) |r| {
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

        // Code MRAM monotonic S-below-NS IDAU split (`PSCU.CMSAMON`, HUM Table 51.1/51.2):
        // - `ns_mram` physical backing must sit inside silicon Code MRAM.
        // - `ns_mram` can never start at `self.mram.base` (protects Secure boot
        //   vectors at `0x0200_0000`).
        // - In single-image layouts (`ek_ra8d2`), `self.mram` is the full MRAM
        //   container and `ns_mram_phys` is a strict upper sub-window inside it.
        // - In partitioned dual-core layouts, `self.mram` is strictly Secure
        //   CPU0 MRAM below `ns_mram_phys.base`.
        // - Secure `cpu1_mram` must sit strictly below `ns_mram_phys.base`
        //   (forbidding an S/NS/S sandwich). Non-Secure `cpu1_mram` must sit
        //   above Secure MRAM and remain disjoint from `ns_mram_phys`.
        if (!withinWindow(ns_mram_phys, device.mem.mram_base, cap.mram_bytes) or
            ns_mram_phys.base <= self.mram.base or
            self.ofs_cfg.overlaps(ns_mram_phys) or
            self.ofs_otp.overlaps(ns_mram_phys))
        {
            return error.InvalidNsMramBacking;
        }
        if (self.mram.overlaps(ns_mram_phys)) {
            if (ns_mram_phys.end() > self.mram.end()) return error.InvalidNsMramBacking;
        } else {
            if (self.mram.end() > @as(u64, ns_mram_phys.base)) return error.InvalidNsMramBacking;
        }
        if (cpu1_mram_phys) |c1_phys| {
            if (c1_phys.overlaps(ns_mram_phys)) return error.InvalidNsMramBacking;
            if (!cpu1_mram_is_ns) {
                // Secure CPU1 MRAM must lie strictly below the NS MRAM boundary (CMS).
                if (c1_phys.end() > @as(u64, ns_mram_phys.base)) return error.InvalidNsMramBacking;
            } else {
                // Non-Secure CPU1 MRAM must lie above Secure CPU0 MRAM and not overlap it.
                if (c1_phys.base <= self.mram.base) return error.InvalidNsMramBacking;
                if (!self.mram.overlaps(ns_mram_phys)) {
                    if (self.mram.overlaps(c1_phys) or self.mram.end() > @as(u64, c1_phys.base)) {
                        return error.InvalidNsMramBacking;
                    }
                } else if (c1_phys.end() > self.mram.end()) {
                    return error.InvalidNsMramBacking;
                }
            }
        }

        // Validate NS SRAM physical backing against silicon `user_sram_bytes`.
        // `ns_sram` may start at `noinit.end()` or after lower Secure SRAM
        // partitions (e.g. `shared_ipc_sram` + `cpu1_sram` in `RA8P1` `SRAM1`).
        if (@as(u64, ns_sram_phys.base) < self.noinit.end() or
            !withinWindow(ns_sram_phys, device.mem.sram_base, cap.user_sram_bytes))
        {
            return error.InvalidNsSramBacking;
        }
        for (phys) |r| {
            if (r.overlaps(ns_sram_phys)) return error.InvalidNsSramBacking;
        }

        if (self.has_sdram and !withinWindow(self.sdram, device.mem.sdram_base, cap.sdram_window_bytes)) {
            return error.ExceedsSiliconCapacity;
        }
    }

    /// Validate all `validate()` invariants plus per-bank `SRAMSABARn`
    /// monotonic Secure-below-Non-Secure ordering against `id`'s physical SRAM
    /// banks (`RA8D2`: 4 banks 512/512/512/128 KiB; `RA8P1`: 2 banks 1024/640 KiB).
    ///
    /// Returns `error.UnsupportedDevice` for single-core MCUs (`ra8e1`, `ra4t1`).
    pub fn validateForDevice(self: BoardMemmap, id: device.DeviceId) ValidationError!void {
        switch (id) {
            .ra8d2, .ra8p1 => {},
            .ra8e1, .ra4t1 => return error.UnsupportedDevice,
        }
        try self.validate();

        const ns_sram_phys = idauRegionToSecure(self.ns_sram) orelse return error.InvalidNsAliasBit;
        const sec_sram = [_]?Region{
            self.sram,
            self.noinit,
            self.shared_ipc_sram,
            self.cpu1_sram,
        };

        for (device.sram_banks.forDevice(id)) |bank| {
            const bank_reg = Region{
                .base = device.mem.sram_base + bank.offset,
                .size = bank.size,
            };
            if (!ns_sram_phys.overlaps(bank_reg)) continue;

            const ns_start: u64 = @max(@as(u64, bank_reg.base), @as(u64, ns_sram_phys.base));
            // Mid-bank `SRAMSABARn` splits must sit on 8 KiB IDAU boundaries.
            if (ns_start > bank_reg.base and (ns_start % sram_idau_granularity) != 0) {
                return error.InvalidNsSramBacking;
            }
            // Within any single physical SRAM bank, every Secure SRAM region
            // must sit strictly below the bank's Non-Secure split address.
            for (sec_sram) |maybe_sec| {
                const sec = maybe_sec orelse continue;
                if (!sec.overlaps(bank_reg)) continue;
                const sec_end_in_bank: u64 = @min(sec.end(), bank_reg.end());
                if (sec_end_in_bank > ns_start) {
                    return error.InvalidNsSramBacking;
                }
            }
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
/// `IS25LX512M` 64 MiB Octo-SPI NOR) memory map with monotonic TrustZone IDAU
/// Secure-below-Non-Secure partitions:
/// - Code MRAM (`CMS = 768 KiB`): 512 KiB CPU0 Secure (`0x0200_0000`),
///   256 KiB CPU1 Secure (`0x0208_0000`), 256 KiB Non-Secure (`0x120C_0000`).
/// - 4-bank SRAM (`RA8D2`): `SRAM0..1` CPU0 Secure (`0x2200_0000..0x2210_0000`),
///   `SRAM2` Non-Secure (`0x3210_0000`, 512 KiB), `SRAM3` Secure shared IPC
///   (`0x2218_0000`, 64 KiB) + CPU1 (`0x2219_0000`, 64 KiB).
pub const ek_ra8d2_dualcore = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x0008_0000 }, // 512 KiB CPU0 Secure MRAM
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0x0400_0000 },
    .ns_mram = .{ .base = 0x120C_0000, .size = 0x0004_0000 }, // 256 KiB NS MRAM (above CMS)
    .ns_sram = .{ .base = 0x3210_0000, .size = 0x0008_0000 }, // 512 KiB NS SRAM (SRAM2)
    .cpu1_mram = .{ .base = 0x0208_0000, .size = 0x0004_0000 }, // 256 KiB CPU1 Secure MRAM (below CMS)
    .cpu1_sram = .{ .base = 0x2219_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 SRAM (SRAM3)
    .shared_ipc_sram = .{ .base = 0x2218_0000, .size = 0x0001_0000 }, // 64 KiB shared IPC SRAM (SRAM3)
    .ospi_cs0 = null,
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x0400_0000 }, // 64 MiB Octo-SPI NOR on OM_0_CS1
    .cpu1_ctcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 M33 CTCM
    .cpu1_stcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 M33 STCM
};

/// Dual-core RA8D2 on-chip-only (zero external SDRAM) memory profile suitable
/// for embedded products such as `ra8-espresso-controller`:
/// - Code MRAM (`CMS = 768 KiB`): 512 KiB CPU0 Secure (`0x0200_0000`),
///   256 KiB CPU1 Secure (`0x0208_0000`), 256 KiB Non-Secure (`0x120C_0000`).
/// - 4-bank SRAM (`1664 KiB`): `SRAM0..1` CPU0 Secure + display FB
///   (`0x2200_0000..0x2210_0000`), `SRAM2` Non-Secure (`0x3210_0000`, 512 KiB),
///   `SRAM3` Secure shared IPC (`0x2218_0000`, 64 KiB) + CPU1 (`0x2219_0000`, 64 KiB).
/// - TCM: 64 KiB M85 ITCM/DTCM + 64 KiB M33 CTCM/STCM. Zero external SDRAM.
pub const ra8d2_dualcore_no_sdram = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x0008_0000 },
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0 },
    .ns_mram = .{ .base = 0x120C_0000, .size = 0x0004_0000 },
    .ns_sram = .{ .base = 0x3210_0000, .size = 0x0008_0000 },
    .cpu1_mram = .{ .base = 0x0208_0000, .size = 0x0004_0000 },
    .cpu1_sram = .{ .base = 0x2219_0000, .size = 0x0001_0000 },
    .shared_ipc_sram = .{ .base = 0x2218_0000, .size = 0x0001_0000 },
    .ospi_cs0 = null,
    .ospi_cs1 = null,
    .cpu1_ctcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .cpu1_stcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .has_sdram = false,
};

/// Renesas RA8P1 (R7KA8P1KFLCAC) base target board memory map (shares EK-RA8D2 layout).
pub const ra8p1: BoardMemmap = ek_ra8d2;

/// Renesas RA8P1 DAP & E-Reader product dual-core memory map with hardware-valid
/// 2-bank `RA8P1` TrustZone IDAU monotonic S-below-NS splits:
/// - Code MRAM (`CMS = 576 KiB`): 512 KiB CPU0 Secure (`0x0200_0000`),
///   64 KiB CPU1 Secure audio DSP (`0x0208_0000`), 448 KiB Non-Secure (`0x1209_0000`).
/// - 2-bank SRAM (`RA8P1`): `SRAM0` (1024 KiB) CPU0 Secure (`0x2200_0000..0x2210_0000`);
///   `SRAM1` (640 KiB, `SRAMSABAR1 = 0x12_0000`) 64 KiB Secure shared IPC
///   (`0x2210_0000`) + 64 KiB Secure CPU1 audio (`0x2211_0000`) below 512 KiB
///   Non-Secure `.fwapp` sandbox (`0x3212_0000`).
/// - External: 64 MiB SDRAM (`IS42S16320F-6BLI`), 64 MiB OSPI0 CS1 NOR (`IS25LX512M-JHLE`).
pub const ra8p1_dap_ereader = BoardMemmap{
    .mram = .{ .base = 0x0200_0000, .size = 0x0008_0000 }, // 512 KiB CPU0 Secure MRAM
    .ofs_cfg = .{ .base = 0x02C9_F000, .size = 0x0000_0800 },
    .ofs_otp = .{ .base = 0x02E0_7000, .size = 0x0001_1000 },
    .itcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 },
    .dtcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 },
    .sram = .{ .base = 0x2200_0000, .size = 0x000F_FF00 },
    .noinit = .{ .base = 0x220F_FF00, .size = 0x0000_0100 },
    .sdram = .{ .base = 0x6800_0000, .size = 0x0400_0000 }, // 64 MiB SDRAM
    .ns_mram = .{ .base = 0x1209_0000, .size = 0x0007_0000 }, // 448 KiB NS MRAM (above CMS)
    .ns_sram = .{ .base = 0x3212_0000, .size = 0x0008_0000 }, // 512 KiB .fwapp sandbox SRAM (SRAM1 high)
    .cpu1_mram = .{ .base = 0x0208_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 Secure audio DSP MRAM (below CMS)
    .cpu1_sram = .{ .base = 0x2211_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 Secure audio SRAM (SRAM1 low)
    .shared_ipc_sram = .{ .base = 0x2210_0000, .size = 0x0001_0000 }, // 64 KiB Secure shared IPC mailbox (SRAM1 low)
    .ospi_cs0 = null,
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x0400_0000 }, // 64 MiB IS25LX512M-JHLE on OM_0_CS1
    .cpu1_ctcm = .{ .base = 0x0000_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 M33 CTCM
    .cpu1_stcm = .{ .base = 0x2000_0000, .size = 0x0001_0000 }, // 64 KiB CPU1 M33 STCM
};

const SingleCoreSiliconLimits = struct {
    code_flash: Region,
    data_flash: Region,
    sram: Region,
    itcm: ?Region,
    dtcm: ?Region,
    standby_sram: ?Region,
    factory: Region,
    code_opt: Region,
    data_opt: ?Region,
    ospi_cs0: ?Region,
    ospi_cs1: ?Region,
};

const ra8e1_silicon_limits = SingleCoreSiliconLimits{
    .code_flash = .{ .base = 0x0200_0000, .size = 1024 * 1024 },
    .data_flash = .{ .base = 0x2700_0000, .size = 12 * 1024 },
    .sram = .{ .base = 0x2206_0000, .size = 512 * 1024 }, // SRAM1 only (no SRAM0 at 0x2200_0000)
    .itcm = .{ .base = 0x0000_0000, .size = 16 * 1024 },
    .dtcm = .{ .base = 0x2000_0000, .size = 16 * 1024 },
    .standby_sram = .{ .base = 0x2600_0000, .size = 1024 },
    .factory = .{ .base = 0x0300_8000, .size = 0x1000 },
    .code_opt = .{ .base = 0x0300_A000, .size = 0x1000 },
    .data_opt = .{ .base = 0x2703_0000, .size = 0x1000 },
    .ospi_cs0 = .{ .base = 0x8000_0000, .size = 0x1000_0000 },
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x1000_0000 },
};

const ra4t1_silicon_limits = SingleCoreSiliconLimits{
    .code_flash = .{ .base = 0x0000_0000, .size = 256 * 1024 },
    .data_flash = .{ .base = 0x0800_0000, .size = 4 * 1024 },
    .sram = .{ .base = 0x2000_0000, .size = 40 * 1024 },
    .itcm = null,
    .dtcm = null,
    .standby_sram = null,
    .factory = .{ .base = 0x0100_8000, .size = 0x1000 },
    .code_opt = .{ .base = 0x0100_A000, .size = 0x1000 },
    .data_opt = null,
    .ospi_cs0 = null,
    .ospi_cs1 = null,
};

fn checkOptionalWithin(actual: ?Region, limit: ?Region) ValidationError!void {
    const r = actual orelse return;
    const lim = limit orelse return error.ExceedsSiliconCapacity;
    if (!withinWindow(r, lim.base, lim.size)) return error.ExceedsSiliconCapacity;
}

/// Linker-script and silicon memory regions for a single-core RA board
/// (`fpb_ra8e1`, `fpb_ra4t1`), including fixed hardware factory/option windows.
pub const SingleCoreBoardMemmap = struct {
    /// Target MCU identity when bound to a known silicon profile (`ra8e1` or
    /// `ra4t1`), enabling `validate()` to enforce per-MCU silicon capacities,
    /// windows, and IDAU rules automatically.
    device_id: ?device.DeviceId = null,
    code_flash: Region,
    data_flash: Region,
    sram: Region,
    itcm: ?Region = null,
    dtcm: ?Region = null,
    standby_sram: ?Region = null,
    /// Read-only Factory Flash (`PNR0..3`, `UIDR`, `MCUVER`).
    factory: ?Region = null,
    /// 16-byte Unique ID (`UIDR0..3`) sub-window inside `factory`
    /// (`0x0300_8190` on `RA8E1`; `0x0100_8190` on `RA4T1`).
    uidr: ?Region = null,
    /// Code Flash Option-Setting Memory (`OFS0/1`, `BPS`, `SAS`, etc.).
    code_opt: ?Region = null,
    /// Data Flash Option-Setting Memory (`RA8E1` only; `null` on `RA4T1`).
    data_opt: ?Region = null,
    /// External Octal-SPI CS0 XIP aperture (`0x8000_0000`, `RA8E1` only).
    ospi_cs0: ?Region = null,
    /// External Octal-SPI CS1 XIP aperture (`0x9000_0000`, `RA8E1` only).
    ospi_cs1: ?Region = null,

    /// Return the canonical single-core board memory map for `id`, or `null`
    /// for dual-core MCUs (see `BoardMemmap.fromDeviceId`).
    pub fn fromDeviceId(id: device.DeviceId) ?SingleCoreBoardMemmap {
        return switch (id) {
            .ra8e1 => fpb_ra8e1,
            .ra4t1 => fpb_ra4t1,
            .ra8d2, .ra8p1 => null,
        };
    }

    fn validateCommon(self: SingleCoreBoardMemmap, check_idau_bit28: bool) ValidationError!void {
        const linker_candidates = [8]?Region{
            self.code_flash,
            self.data_flash,
            self.sram,
            self.itcm,
            self.dtcm,
            self.standby_sram,
            self.ospi_cs0,
            self.ospi_cs1,
        };
        const rom_candidates = [3]?Region{
            self.factory,
            self.code_opt,
            self.data_opt,
        };
        var present: [11]Region = undefined;
        var count: usize = 0;

        for (linker_candidates) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_region_alignment)) return error.UnalignedRegion;
            if (check_idau_bit28 and regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            present[count] = r;
            count += 1;
        }
        for (rom_candidates) |maybe_r| {
            const r = maybe_r orelse continue;
            if (r.isEmpty()) return error.EmptyRegion;
            if (!r.isValid32()) return error.AddressSpaceOverflow;
            if (!r.isAligned(min_rom_window_alignment)) return error.UnalignedRegion;
            if (check_idau_bit28 and regionTouchesIdauNsAlias(r)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(r)) return error.OverlapsMmio;
            present[count] = r;
            count += 1;
        }
        if (self.uidr) |u| {
            if (u.isEmpty()) return error.EmptyRegion;
            if (!u.isValid32()) return error.AddressSpaceOverflow;
            if (!u.isAligned(min_rom_window_alignment)) return error.UnalignedRegion;
            if (check_idau_bit28 and regionTouchesIdauNsAlias(u)) return error.InvalidSecureAliasBit;
            if (regionOverlapsMmio(u)) return error.OverlapsMmio;
            if (self.factory) |f| {
                if (!withinWindow(u, f.base, f.size)) return error.ExceedsSiliconCapacity;
            }
        }
        for (0..count) |i| {
            for (i + 1..count) |j| {
                if (present[i].overlaps(present[j])) return error.OverlappingPhysicalRegions;
            }
        }
    }

    /// Validate all declared regions against the exact silicon memory windows,
    /// capacities, MMIO/PPB/Vendor_SYS protections, and IDAU bit[28] rules of
    /// single-core MCU `id` (`ra8e1` or `ra4t1`).
    ///
    /// Returns `error.UnsupportedDevice` for dual-core MCUs (`ra8d2`, `ra8p1`).
    pub fn validateForDevice(self: SingleCoreBoardMemmap, id: device.DeviceId) ValidationError!void {
        const limits = switch (id) {
            .ra8e1 => ra8e1_silicon_limits,
            .ra4t1 => ra4t1_silicon_limits,
            .ra8d2, .ra8p1 => return error.UnsupportedDevice,
        };
        try self.validateCommon(id.hasIdauNsAlias());

        if (!withinWindow(self.code_flash, limits.code_flash.base, limits.code_flash.size) or
            !withinWindow(self.data_flash, limits.data_flash.base, limits.data_flash.size) or
            !withinWindow(self.sram, limits.sram.base, limits.sram.size))
        {
            return error.ExceedsSiliconCapacity;
        }
        try checkOptionalWithin(self.itcm, limits.itcm);
        try checkOptionalWithin(self.dtcm, limits.dtcm);
        try checkOptionalWithin(self.standby_sram, limits.standby_sram);
        try checkOptionalWithin(self.factory, limits.factory);
        try checkOptionalWithin(self.uidr, limits.factory);
        try checkOptionalWithin(self.code_opt, limits.code_opt);
        try checkOptionalWithin(self.data_opt, limits.data_opt);
        try checkOptionalWithin(self.ospi_cs0, limits.ospi_cs0);
        try checkOptionalWithin(self.ospi_cs1, limits.ospi_cs1);
    }

    /// Validate all declared regions. When `device_id` is set (as on canonical
    /// `fpb_ra8e1` and `fpb_ra4t1`), delegates to `validateForDevice(id)`,
    /// enforcing per-MCU Flash/SRAM/TCM/ROM silicon bounds, MMIO/PPB/Vendor_SYS
    /// protection, and device-accurate IDAU bit[28] rules (`hasIdauNsAlias()`).
    /// When `device_id` is `null`, validates structural, alignment, MMIO/PPB/
    /// Vendor_SYS non-overlap, and pairwise disjointness invariants.
    pub fn validate(self: SingleCoreBoardMemmap) ValidationError!void {
        if (self.device_id) |id| {
            return self.validateForDevice(id);
        }
        return self.validateCommon(false);
    }
};

/// Renesas FPB-RA8E1 (`R7FA8E1AFDCFB`, single-core Cortex-M85) memory map
/// (`R01UH1129EJ0110` / `R20UT5474EG0100`). Note: RA8E1 has no SRAM0 at `0x2200_0000`.
pub const fpb_ra8e1 = SingleCoreBoardMemmap{
    .device_id = .ra8e1,
    .code_flash = .{ .base = 0x0200_0000, .size = 1024 * 1024 },
    .data_flash = .{ .base = 0x2700_0000, .size = 12 * 1024 },
    .sram = .{ .base = 0x2206_0000, .size = 512 * 1024 },
    .itcm = .{ .base = 0x0000_0000, .size = 16 * 1024 },
    .dtcm = .{ .base = 0x2000_0000, .size = 16 * 1024 },
    .standby_sram = .{ .base = 0x2600_0000, .size = 1024 },
    .factory = .{ .base = 0x0300_80F0, .size = 0x0000_00C4 },
    .uidr = .{ .base = 0x0300_8190, .size = 0x0000_0010 },
    .code_opt = .{ .base = 0x0300_A100, .size = 0x0000_0200 },
    .data_opt = .{ .base = 0x2703_0050, .size = 0x0000_0828 },
    .ospi_cs0 = .{ .base = 0x8000_0000, .size = 0x1000_0000 },
    .ospi_cs1 = .{ .base = 0x9000_0000, .size = 0x1000_0000 },
};

/// Renesas FPB-RA4T1 (`R7FA4T1BB3CFM`, single-core Cortex-M33) memory map
/// (`R01UH0999EJ0140` / `R20UT5524EG0100`).
pub const fpb_ra4t1 = SingleCoreBoardMemmap{
    .device_id = .ra4t1,
    .code_flash = .{ .base = 0x0000_0000, .size = 256 * 1024 },
    .data_flash = .{ .base = 0x0800_0000, .size = 4 * 1024 },
    .sram = .{ .base = 0x2000_0000, .size = 40 * 1024 },
    .factory = .{ .base = 0x0100_80F0, .size = 0x0000_00C4 },
    .uidr = .{ .base = 0x0100_8190, .size = 0x0000_0010 },
    .code_opt = .{ .base = 0x0100_A100, .size = 0x0000_0200 },
    .data_opt = null,
};

comptime {
    @setEvalBranchQuota(20_000);
    if (ek_ra8d2.validateForDevice(.ra8d2)) |_| {} else |_| @compileError("invalid ek_ra8d2 board memmap");
    if (ek_ra8d2_dualcore.validateForDevice(.ra8d2)) |_| {} else |_| @compileError("invalid ek_ra8d2_dualcore board memmap");
    if (ra8d2_dualcore_no_sdram.validateForDevice(.ra8d2)) |_| {} else |_| @compileError("invalid ra8d2_dualcore_no_sdram board memmap");
    if (ra8p1.validateForDevice(.ra8p1)) |_| {} else |_| @compileError("invalid ra8p1 board memmap");
    if (ra8p1_dap_ereader.validateForDevice(.ra8p1)) |_| {} else |_| @compileError("invalid ra8p1_dap_ereader board memmap");
    if (fpb_ra8e1.validateForDevice(.ra8e1)) |_| {} else |_| @compileError("invalid fpb_ra8e1 board memmap");
    if (fpb_ra4t1.validateForDevice(.ra4t1)) |_| {} else |_| @compileError("invalid fpb_ra4t1 board memmap");
}
