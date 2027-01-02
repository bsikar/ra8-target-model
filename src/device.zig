//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! SoC identity, core clock ceilings, SRAM bank layouts, dual-core RA8 memory
//! window bases, supported allocation floors, and silicon bank capacities.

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

    /// True if this MCU implements the RA8 bit[28] (`+0x1000_0000`) IDAU
    /// Non-Secure alias address space (`RA4T1` uses flat hardware PSCU/IDAU
    /// boundary registers with no `0x5000_0000` peripheral alias).
    pub fn hasIdauNsAlias(self: DeviceId) bool {
        return switch (self) {
            .ra8d2, .ra8p1, .ra8e1 => true,
            .ra4t1 => false,
        };
    }

    /// Datasheet maximum operating frequency (Hz) of CPU0 (primary core).
    pub fn cpu0MaxHz(self: DeviceId) u32 {
        return clocks.forDevice(self).cpu0_max_hz;
    }

    /// Datasheet maximum operating frequency (Hz) of CPU1 (secondary core),
    /// or `0` for single-core MCUs.
    pub fn cpu1MaxHz(self: DeviceId) u32 {
        return clocks.forDevice(self).cpu1_max_hz;
    }

    /// Return the CPU0 / CPU1 clock ceiling pair for this device.
    pub fn clockCeiling(self: DeviceId) ClockCeiling {
        return clocks.forDevice(self);
    }

    /// Return the contiguous physical SRAM bank layout (offsets from the
    /// device's SRAM base) for `SRAMSABARn` / ECC / module-stop bank indexing.
    pub fn sramBanks(self: DeviceId) []const SramBank {
        return sram_banks.forDevice(self);
    }

    /// Return the number of physical user SRAM banks integrated on this MCU.
    pub fn sramBankCount(self: DeviceId) u8 {
        return @intCast(self.sramBanks().len);
    }
};

fn eqlAscii(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |ca, cb| {
        if (ca != cb) return false;
    }
    return true;
}

/// Datasheet maximum core operating frequencies (Hz) for an MCU.
/// `cpu1_max_hz` is `0` on single-core parts.
pub const ClockCeiling = struct {
    cpu0_max_hz: u32,
    cpu1_max_hz: u32,
};

/// Maximum core clock ceilings per supported MCU:
/// - `RA8D2` (`R01DS0493EJ0130` Table 1.14): CPU0 M85 1 GHz, CPU1 M33 250 MHz.
/// - `RA8P1` (`R01DS0439EJ0130` Table 1.15): CPU0 M85 1 GHz, CPU1 M33 250 MHz.
/// - `RA8E1` (`R01UH1129EJ0110` / DS): CPU0 M85 360 MHz, single-core.
/// - `RA4T1` (`R01UH0999EJ0140` / DS): CPU0 M33 100 MHz, single-core.
pub const clocks = struct {
    pub const ra8d2 = ClockCeiling{
        .cpu0_max_hz = 1_000_000_000,
        .cpu1_max_hz = 250_000_000,
    };
    pub const ra8p1 = ClockCeiling{
        .cpu0_max_hz = 1_000_000_000,
        .cpu1_max_hz = 250_000_000,
    };
    pub const ra8e1 = ClockCeiling{
        .cpu0_max_hz = 360_000_000,
        .cpu1_max_hz = 0,
    };
    pub const ra4t1 = ClockCeiling{
        .cpu0_max_hz = 100_000_000,
        .cpu1_max_hz = 0,
    };

    pub fn forDevice(id: DeviceId) ClockCeiling {
        return switch (id) {
            .ra8d2 => ra8d2,
            .ra8p1 => ra8p1,
            .ra8e1 => ra8e1,
            .ra4t1 => ra4t1,
        };
    }
};

/// One physical user SRAM bank expressed as a byte offset from the device's
/// user SRAM base (`0x2200_0000` on RA8D2/RA8P1, `0x2206_0000` on RA8E1,
/// `0x2000_0000` on RA4T1) and byte length.
pub const SramBank = struct {
    offset: u32,
    size: u32,

    /// Exclusive byte offset end of this bank relative to the device SRAM base.
    pub fn end(self: SramBank) u64 {
        return @as(u64, self.offset) + self.size;
    }
};

/// Per-device physical user SRAM bank geometries (`SRAMSABARn` / ECC bank split).
/// Note the architectural divergence between dual-core RA8 parts that share
/// the same 1664 KiB total user SRAM:
/// - `RA8D2`: 4 banks (512 KiB / 512 KiB / 512 KiB / 128 KiB).
/// - `RA8P1`: 2 banks (1024 KiB / 640 KiB).
/// - `RA8E1`: 1 bank (512 KiB at `0x2206_0000`; no SRAM0).
/// - `RA4T1`: 1 bank (40 KiB at `0x2000_0000`).
pub const sram_banks = struct {
    pub const ra8d2 = [_]SramBank{
        .{ .offset = 0x0000_0000, .size = 0x0008_0000 }, // SRAM0: 512 KiB
        .{ .offset = 0x0008_0000, .size = 0x0008_0000 }, // SRAM1: 512 KiB
        .{ .offset = 0x0010_0000, .size = 0x0008_0000 }, // SRAM2: 512 KiB
        .{ .offset = 0x0018_0000, .size = 0x0002_0000 }, // SRAM3: 128 KiB
    };
    pub const ra8p1 = [_]SramBank{
        .{ .offset = 0x0000_0000, .size = 0x0010_0000 }, // SRAM0: 1024 KiB
        .{ .offset = 0x0010_0000, .size = 0x000A_0000 }, // SRAM1: 640 KiB
    };
    pub const ra8e1 = [_]SramBank{
        .{ .offset = 0x0000_0000, .size = 0x0008_0000 }, // SRAM1: 512 KiB (base 0x2206_0000)
    };
    pub const ra4t1 = [_]SramBank{
        .{ .offset = 0x0000_0000, .size = 0x0000_A000 }, // SRAM0: 40 KiB (base 0x2000_0000)
    };

    pub fn forDevice(id: DeviceId) []const SramBank {
        return switch (id) {
            .ra8d2 => &ra8d2,
            .ra8p1 => &ra8p1,
            .ra8e1 => &ra8e1,
            .ra4t1 => &ra4t1,
        };
    }

    /// Total byte capacity summed across `banks`, widened to `u64` to prevent
    /// `u32` overflow on arbitrary inputs.
    pub fn totalBytes(banks: []const SramBank) u64 {
        var total: u64 = 0;
        for (banks) |b| total += b.size;
        return total;
    }
};

/// Dual-core RA8 (`RA8D2` / `RA8P1`) on-chip and external memory window bases
/// and software allocation floors. Single-core `RA8E1` and `RA4T1` geometry
/// lives in `board.fpb_ra8e1` and `board.fpb_ra4t1`.
///
/// Note: `mem.sram_size` is the software linker allocation floor, kept distinct
/// from physical silicon capacity `capacity.user_sram_bytes`. Board validation
/// checks physical SRAM placement against `capacity.user_sram_bytes`.
pub const mem = struct {
    pub const mram_base: u32 = 0x0200_0000;
    pub const itcm_base: u32 = 0x0000_0000;
    pub const dtcm_base: u32 = 0x2000_0000;
    /// CPU1 (Cortex-M33) private Code TCM base (banked per core at 0x0000_0000).
    pub const ctcm_base: u32 = 0x0000_0000;
    /// CPU1 (Cortex-M33) private System TCM base (banked per core at 0x2000_0000).
    pub const stcm_base: u32 = 0x2000_0000;
    pub const sram_base: u32 = 0x2200_0000;
    pub const sdram_base: u32 = 0x6800_0000;
    pub const ospi_cs0_base: u32 = 0x8000_0000;
    pub const ospi_cs1_base: u32 = 0x9000_0000;

    pub const mram_size: u32 = 0x0010_0000;
    pub const sram_size: u32 = 0x001A_0000;
    pub const itcm_size: u32 = 0x0001_0000;
    pub const dtcm_size: u32 = 0x0001_0000;
    pub const ctcm_size: u32 = 0x0001_0000;
    pub const stcm_size: u32 = 0x0001_0000;
};

/// Dual-core RA8 (`RA8D2` / `RA8P1`) silicon capacities (bytes) of each
/// memory, cache, and TCM bank.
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
    pub const sdram_window_bytes: u32 = 0x0800_0000; // 128 MiB external SDRAM CS window
    pub const ospi_cs_window_bytes: u32 = 0x1000_0000; // 256 MiB per OSPI CS window
    pub const extra_mram_base: u32 = 0x02C0_0000;
    pub const extra_mram_window_bytes: u32 = 0x0040_0000; // 0x02C0_0000..0x0300_0000 option/OTP space
};

fn isPow2(val: u32) bool {
    return val != 0 and (val & (val - 1)) == 0;
}

fn verifyContiguousBanks(banks: []const SramBank) void {
    var cursor: u64 = 0;
    for (banks) |b| {
        if (b.size == 0) @compileError("empty SRAM bank");
        if (b.offset != cursor) @compileError("non-contiguous SRAM bank offset");
        cursor = b.end();
    }
}

comptime {
    if (capacity.user_sram_bytes == 0) @compileError("zero user_sram_bytes");
    for ([_]u32{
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
        capacity.sdram_window_bytes,
        capacity.ospi_cs_window_bytes,
    }) |bank| {
        if (!isPow2(bank)) @compileError("non-power-of-two silicon bank capacity");
    }
    if (mem.mram_size == 0 or mem.mram_size > capacity.mram_bytes or
        mem.sram_size == 0 or mem.sram_size > capacity.user_sram_bytes or
        mem.itcm_size == 0 or mem.itcm_size > capacity.m85_itcm_bytes or
        mem.dtcm_size == 0 or mem.dtcm_size > capacity.m85_dtcm_bytes or
        mem.ctcm_size == 0 or mem.ctcm_size > capacity.m33_ctcm_bytes or
        mem.stcm_size == 0 or mem.stcm_size > capacity.m33_stcm_bytes)
    {
        @compileError("allocation floor out of silicon capacity bounds");
    }
    const total_ram: u64 = @as(u64, capacity.user_sram_bytes) +
        capacity.m85_itcm_bytes + capacity.m85_dtcm_bytes +
        capacity.m33_ctcm_bytes + capacity.m33_stcm_bytes;
    if (total_ram != capacity.sram_island_bytes) @compileError("sram_island_bytes mismatch");

    verifyContiguousBanks(&sram_banks.ra8d2);
    verifyContiguousBanks(&sram_banks.ra8p1);
    verifyContiguousBanks(&sram_banks.ra8e1);
    verifyContiguousBanks(&sram_banks.ra4t1);
    if (sram_banks.totalBytes(&sram_banks.ra8d2) != capacity.user_sram_bytes) {
        @compileError("ra8d2 sram_banks sum != user_sram_bytes");
    }
    if (sram_banks.totalBytes(&sram_banks.ra8p1) != capacity.user_sram_bytes) {
        @compileError("ra8p1 sram_banks sum != user_sram_bytes");
    }
}
