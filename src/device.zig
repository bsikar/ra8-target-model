//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! SoC identity, memory window bases, supported allocation sizes, and silicon
//! bank capacities.

/// Stable numeric identity of each supported Renesas RA MCU.
pub const DeviceId = enum(u16) {
    ra8d2 = 0x8D2,
    ra8p1 = 0x8F1,
    ra8e1 = 0x8E1,
    ra4t1 = 0x471,

    /// Decode a raw 16-bit numeric device ID, returning `null` for unknown values.
    pub fn fromRaw(id: u16) ?DeviceId {
        return switch (id) {
            0x8D2 => .ra8d2,
            0x8F1 => .ra8p1,
            0x8E1 => .ra8e1,
            0x471 => .ra4t1,
            else => null,
        };
    }

    /// Return the stable numeric backing value of this device ID.
    pub fn raw(self: DeviceId) u16 {
        return @backingInt(self);
    }

    /// Return the canonical lowercase ASCII identifier for this device.
    pub fn name(self: DeviceId) []const u8 {
        return switch (self) {
            .ra8d2 => "ra8d2",
            .ra8p1 => "ra8p1",
            .ra8e1 => "ra8e1",
            .ra4t1 => "ra4t1",
        };
    }

    /// Parse an exact lowercase ASCII device name, returning `null` on mismatch.
    pub fn parseName(text: []const u8) ?DeviceId {
        if (eqlAscii(text, "ra8d2")) return .ra8d2;
        if (eqlAscii(text, "ra8p1")) return .ra8p1;
        if (eqlAscii(text, "ra8e1")) return .ra8e1;
        if (eqlAscii(text, "ra4t1")) return .ra4t1;
        return null;
    }

    /// Number of Arm Cortex-M CPU cores integrated in this MCU.
    pub fn coreCount(self: DeviceId) u8 {
        return switch (self) {
            .ra8d2, .ra8p1 => 2,
            .ra8e1, .ra4t1 => 1,
        };
    }

    /// True if this MCU includes a Cortex-M85 core.
    pub fn hasM85(self: DeviceId) bool {
        return switch (self) {
            .ra8d2, .ra8p1, .ra8e1 => true,
            .ra4t1 => false,
        };
    }

    /// True if this MCU includes a Cortex-M33 core.
    pub fn hasM33(self: DeviceId) bool {
        return switch (self) {
            .ra8d2, .ra8p1, .ra4t1 => true,
            .ra8e1 => false,
        };
    }

    /// True if this MCU includes an integrated Ethos-U55 NPU.
    pub fn hasNpu(self: DeviceId) bool {
        return switch (self) {
            .ra8p1 => true,
            .ra8d2, .ra8e1, .ra4t1 => false,
        };
    }
};

fn eqlAscii(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |ca, cb| {
        if (ca != cb) return false;
    }
    return true;
}

/// On-chip and external memory window bases and software allocation floors.
pub const mem = struct {
    pub const mram_base: u32 = 0x0200_0000;
    pub const itcm_base: u32 = 0x0000_0000;
    pub const dtcm_base: u32 = 0x2000_0000;
    pub const sram_base: u32 = 0x2200_0000;
    pub const sdram_base: u32 = 0x6800_0000;
    pub const ospi_cs0_base: u32 = 0x8000_0000;
    pub const ospi_cs1_base: u32 = 0x9000_0000;

    pub const mram_size: u32 = 0x0010_0000;
    pub const sram_size: u32 = 0x001A_0000;
    pub const itcm_size: u32 = 0x0001_0000;
    pub const dtcm_size: u32 = 0x0001_0000;
};

/// Silicon capacities (bytes) of each memory / cache / TCM bank.
pub const capacity = struct {
    pub const mram_bytes: u32 = 0x0010_0000;
    pub const user_sram_bytes: u32 = 0x001A_0000;
    pub const m85_itcm_bytes: u32 = 0x0002_0000;
    pub const m85_dtcm_bytes: u32 = 0x0002_0000;
    pub const m85_icache_bytes: u32 = 0x0000_4000;
    pub const m85_dcache_bytes: u32 = 0x0000_4000;
    pub const m33_ctcm_bytes: u32 = 0x0001_0000;
    pub const m33_stcm_bytes: u32 = 0x0001_0000;
    pub const m33_ccache_bytes: u32 = 0x0000_4000;
    pub const m33_scache_bytes: u32 = 0x0000_4000;
    pub const sram_island_bytes: u32 = 0x0020_0000;
};

/// Errors detected by `validateGeometry`.
pub const GeometryError = error{
    ZeroCapacity,
    NonPowerOfTwoCapacity,
    FloorExceedsCapacity,
    SramIslandMismatch,
};

fn isPow2(val: u32) bool {
    return val != 0 and (val & (val - 1)) == 0;
}

/// Validate SoC allocation floors and silicon bank capacity invariants.
pub fn validateGeometry() GeometryError!void {
    if (capacity.user_sram_bytes == 0) return error.ZeroCapacity;
    const pow2_banks = [_]u32{
        capacity.mram_bytes,
        capacity.m85_itcm_bytes,
        capacity.m85_dtcm_bytes,
        capacity.m85_icache_bytes,
        capacity.m85_dcache_bytes,
        capacity.m33_ctcm_bytes,
        capacity.m33_stcm_bytes,
        capacity.m33_ccache_bytes,
        capacity.m33_scache_bytes,
        capacity.sram_island_bytes,
    };
    for (pow2_banks) |bank| {
        if (bank == 0) return error.ZeroCapacity;
        if (!isPow2(bank)) return error.NonPowerOfTwoCapacity;
    }

    if (mem.mram_size == 0 or mem.sram_size == 0 or mem.itcm_size == 0 or mem.dtcm_size == 0) {
        return error.ZeroCapacity;
    }
    if (mem.mram_size > capacity.mram_bytes) return error.FloorExceedsCapacity;
    if (mem.sram_size > capacity.user_sram_bytes) return error.FloorExceedsCapacity;
    if (mem.itcm_size > capacity.m85_itcm_bytes) return error.FloorExceedsCapacity;
    if (mem.dtcm_size > capacity.m85_dtcm_bytes) return error.FloorExceedsCapacity;

    const total_ram: u64 = @as(u64, capacity.user_sram_bytes) +
        @as(u64, capacity.m85_itcm_bytes) +
        @as(u64, capacity.m85_dtcm_bytes) +
        @as(u64, capacity.m33_ctcm_bytes) +
        @as(u64, capacity.m33_stcm_bytes);
    if (total_ram != capacity.sram_island_bytes) return error.SramIslandMismatch;
}

comptime {
    if (validateGeometry()) |_| {} else |_| @compileError("invalid ra8_target_model device geometry");
}
