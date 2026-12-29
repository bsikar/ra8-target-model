//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical peripheral instance counts, register-window geometry, and
//! module-stop (MSTP) register/bit encodings across `RA8D2`, `RA8P1`, `RA8E1`,
//! and `RA4T1`.
//!
//! Key silicon counts pinned against Renesas Hardware User's Manuals (and
//! guarded against drift across firmware/emulator):
//! - `AGT`: 2 channels (`AGT0..1`, `MSTPD5..4` on RA8; `MSTPD3..2` on RA4T1).
//! - `ACMPHS`: 4 channels on RA8D2/RA8P1 (`ACMPHS0..3`, `MSTPD28..25`), 2 on RA8E1, 0 on RA4T1.
//! - `I3C`: 1 controller (`I3C0` at `0x4035_F000`, `MSTPB4`) on RA8D2/RA8P1/RA4T1, 0 on RA8E1.

const bus = @import("bus.zig");
const device = @import("device.zig");

/// Module-Stop Control Register selector (`MSTPCRA`..`MSTPCRE`).
pub const MstpReg = enum(u8) {
    a = 0,
    b = 1,
    c = 2,
    d = 3,
    e = 4,
};

/// Canonical module-stop bit locator `(register, bit)`.
pub const MstpBit = struct {
    reg: MstpReg,
    bit: u5,

    /// Pack into the canonical RA8 HAL 16-bit encoding `(reg << 8) | bit`.
    pub fn packedId(self: MstpBit) u16 {
        return (@as(u16, @backingInt(self.reg)) << 8) | @as(u16, self.bit);
    }

    /// Single-bit register mask (`1 << bit`).
    pub fn mask(self: MstpBit) u32 {
        return @as(u32, 1) << self.bit;
    }

    /// Byte offset of the `MSTPCRx` register relative to the device MSTP base.
    pub fn regOffset(self: MstpBit) u32 {
        return @as(u32, @backingInt(self.reg)) * 4;
    }
};

fn bit(reg: MstpReg, b: u5) MstpBit {
    return .{ .reg = reg, .bit = b };
}

/// One strided peripheral family: instance `i` sits at `base + i * stride`
/// and is clock-gated by `mstp[i]`.
pub const Family = struct {
    name: []const u8,
    base: u32,
    stride: u32,
    count: u8,
    mstp: []const MstpBit,

    /// Base address of instance `index`, or `null` if out of range.
    pub fn instanceBase(self: Family, index: u8) ?u32 {
        if (index >= self.count) return null;
        return self.base + @as(u32, index) * self.stride;
    }

    /// Total byte span occupied by all `count` instances (`count * stride`).
    pub fn span(self: Family) u64 {
        return @as(u64, self.count) * self.stride;
    }

    /// Exclusive end address of the family register window.
    pub fn end(self: Family) u64 {
        return @as(u64, self.base) + self.span();
    }

    /// Return the MSTP control bit governing `index`, or `null` if out of range.
    pub fn mstpFor(self: Family, index: u8) ?MstpBit {
        if (index >= self.mstp.len) return null;
        return self.mstp[index];
    }
};

/// Canonical per-device integrated peripheral instance counts.
pub const Counts = struct {
    agt: u8,
    acmphs: u8,
    i3c: u8,
    sci: u8,
    spi: u8,
    riic: u8,
    gpt: u8,
    ulpt: u8,
    poeg: u8,
    dac: u8,
    adc: u8,
    tsn: u8,
    ssie: u8,
    sdhi: u8,
    canfd: u8,
    ospi: u8,
    usbfs: u8,
    usbhs: u8,
    npu: u8,
    sram_banks: u8,
};

/// Canonical dual-core RA8 (`RA8D2` / `RA8P1`) peripheral families and MSTP
/// bit assignments (RA8D2 HUM `R01UH1065EJ0130` Ch. 4 & Ch. 11.2.6..11.2.10).
pub const ra8 = struct {
    pub const mstp_reset_a: u32 = 0xFFFF_FFF0; // SRAM0..3 active out of reset
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    pub const mstp_sram = [_]MstpBit{
        bit(.a, 0), bit(.a, 1), bit(.a, 2), bit(.a, 3),
    };
    pub const mstp_dmac0_dtc0 = bit(.a, 22);
    pub const mstp_dmac1_dtc1 = bit(.a, 23);

    pub const sci = Family{
        .name = "SCI",
        .base = 0x4035_8000,
        .stride = 0x100,
        .count = 10,
        .mstp = &.{
            bit(.b, 31), bit(.b, 30), bit(.b, 29), bit(.b, 28), bit(.b, 27),
            bit(.b, 26), bit(.b, 25), bit(.b, 24), bit(.b, 23), bit(.b, 22),
        },
    };
    pub const spi = Family{
        .name = "SPI_B",
        .base = 0x4035_C000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.b, 19), bit(.b, 18) },
    };
    pub const riic = Family{
        .name = "RIIC",
        .base = 0x4025_E000,
        .stride = 0x100,
        .count = 3,
        .mstp = &.{ bit(.b, 9), bit(.b, 8), bit(.b, 7) },
    };
    pub const i3c = Family{
        .name = "I3C",
        .base = 0x4035_F000,
        .stride = 0x214,
        .count = 1,
        .mstp = &.{bit(.b, 4)},
    };
    pub const ospi = Family{
        .name = "OSPI",
        .base = 0x4026_8000,
        .stride = 0x400,
        .count = 2,
        .mstp = &.{ bit(.b, 16), bit(.b, 17) },
    };
    pub const usbfs = Family{
        .name = "USBFS",
        .base = 0x4025_0000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.b, 11)},
    };
    pub const usbhs = Family{
        .name = "USBHS",
        .base = 0x4035_1000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.b, 12)},
    };
    pub const agt = Family{
        .name = "AGT",
        .base = 0x4022_1000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.d, 5), bit(.d, 4) },
    };
    pub const ulpt = Family{
        .name = "ULPT",
        .base = 0x4022_0000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.e, 9), bit(.e, 8) },
    };
    pub const gpt = Family{
        .name = "GPT",
        .base = 0x4032_2000,
        .stride = 0x100,
        .count = 14,
        .mstp = &.{
            bit(.e, 31), bit(.e, 30), bit(.e, 29), bit(.e, 28), bit(.e, 27),
            bit(.e, 27), bit(.e, 27), bit(.e, 27), bit(.e, 27), bit(.e, 27),
            bit(.e, 21), bit(.e, 20), bit(.e, 19), bit(.e, 18),
        },
    };
    pub const poeg = Family{
        .name = "POEG",
        .base = 0x4021_2000,
        .stride = 0x100,
        .count = 4,
        .mstp = &.{ bit(.d, 14), bit(.d, 13), bit(.d, 12), bit(.d, 11) },
    };
    pub const dac = Family{
        .name = "DAC_B",
        .base = 0x4023_3000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.d, 20), bit(.d, 19) },
    };
    pub const adc = Family{
        .name = "ADC_B",
        .base = 0x4033_8000,
        .stride = 0x2224,
        .count = 1,
        .mstp = &.{bit(.d, 21)},
    };
    pub const tsn = Family{
        .name = "TSN",
        .base = 0x4023_5000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 22)},
    };
    pub const acmphs = Family{
        .name = "ACMPHS",
        .base = 0x4023_6000,
        .stride = 0x100,
        .count = 4,
        .mstp = &.{ bit(.d, 28), bit(.d, 27), bit(.d, 26), bit(.d, 25) },
    };
    pub const ssie = Family{
        .name = "SSIE",
        .base = 0x4025_D000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.c, 8), bit(.c, 7) },
    };
    pub const sdhi = Family{
        .name = "SDHI",
        .base = 0x4025_2000,
        .stride = 0x400,
        .count = 2,
        .mstp = &.{ bit(.c, 12), bit(.c, 11) },
    };
    pub const canfd = Family{
        .name = "CANFD",
        .base = 0x4038_0000,
        .stride = 0x2000,
        .count = 2,
        .mstp = &.{ bit(.c, 27), bit(.c, 26) },
    };
    pub const cac = Family{
        .name = "CAC",
        .base = 0x4020_2400,
        .stride = 0x10,
        .count = 1,
        .mstp = &.{bit(.c, 0)},
    };
    pub const crc = Family{
        .name = "CRC",
        .base = 0x4031_0000,
        .stride = 0x20,
        .count = 1,
        .mstp = &.{bit(.c, 1)},
    };
    pub const doc = Family{
        .name = "DOC",
        .base = 0x4031_1000,
        .stride = 0x20,
        .count = 1,
        .mstp = &.{bit(.c, 13)},
    };
    pub const elc = Family{
        .name = "ELC",
        .base = 0x4020_1000,
        .stride = 0x400,
        .count = 1,
        .mstp = &.{bit(.c, 14)},
    };
    pub const ceu = Family{
        .name = "CEU",
        .base = 0x4034_8000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.c, 16)},
    };
    pub const pdm = Family{
        .name = "PDM",
        .base = 0x4025_6000,
        .stride = 0x400,
        .count = 1,
        .mstp = &.{bit(.c, 24)},
    };
    pub const glcdc = Family{
        .name = "GLCDC",
        .base = 0x4034_2000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.c, 4)},
    };
    pub const drw = Family{
        .name = "DRW",
        .base = 0x4044_4000,
        .stride = 0x104,
        .count = 1,
        .mstp = &.{bit(.c, 6)},
    };
    pub const mipi_dsi = Family{
        .name = "MIPI_DSI",
        .base = 0x4034_6000,
        .stride = 0xC00,
        .count = 1,
        .mstp = &.{bit(.c, 10)},
    };
    pub const mipi_csi = Family{
        .name = "MIPI_CSI",
        .base = 0x4034_7000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.c, 17)},
    };
    pub const rsip = Family{
        .name = "RSIP",
        .base = 0x403B_0000,
        .stride = 0x2000,
        .count = 1,
        .mstp = &.{bit(.c, 31)},
    };

    /// Ethos-U55 NPU MMIO base (present on `RA8P1` only; absent on `RA8D2`).
    pub const npu_base: u32 = 0x4014_0000;

    /// Complete non-overlapping catalog of MSTP-gated RA8D2/RA8P1 peripheral families.
    pub const families = [_]Family{
        sci,
        spi,
        riic,
        i3c,
        ospi,
        usbfs,
        usbhs,
        agt,
        ulpt,
        gpt,
        poeg,
        dac,
        adc,
        tsn,
        acmphs,
        ssie,
        sdhi,
        canfd,
        cac,
        crc,
        doc,
        elc,
        ceu,
        pdm,
        glcdc,
        drw,
        mipi_dsi,
        mipi_csi,
        rsip,
    };
};

/// RA8E1 (`R01UH1129EJ0110`) MSTP reset defaults and GPT MSTP divergence
/// (GPT5 maps to `MSTPE26` independently of GPT4 on RA8E1).
pub const ra8e1 = struct {
    pub const mstp_reset_a: u32 = 0xFFB7_7FFC;
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;
    pub const gpt = Family{
        .name = "GPT",
        .base = 0x4032_2000,
        .stride = 0x100,
        .count = 6,
        .mstp = &.{
            bit(.e, 31), bit(.e, 30), bit(.e, 29), bit(.e, 28), bit(.e, 27), bit(.e, 26),
        },
    };
};

/// RA4T1 (`R01UH0999EJ0140` Ch. 10) peripheral bases and MSTP bit assignments.
/// Note: RA4T1 MSTP sits at `0x4008_4000` and `AGT0/1` sit on `MSTPD3/D2`
/// (distinct from RA8 `MSTPD5/D4`).
pub const ra4t1 = struct {
    pub const mstp_reset_a: u32 = 0xFFBF_FF7E; // SRAM0 + DMAC/DTC active
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    pub const sci0 = Family{
        .name = "SCI0",
        .base = 0x4011_8000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.b, 31)},
    };
    pub const sci9 = Family{
        .name = "SCI9",
        .base = 0x4011_8900,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.b, 22)},
    };
    pub const agt = Family{
        .name = "AGT",
        .base = 0x400E_8000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.d, 3), bit(.d, 2) },
    };
    pub const gpt = Family{
        .name = "GPT16E",
        .base = 0x4016_9000,
        .stride = 0x100,
        .count = 6,
        .mstp = &.{
            bit(.e, 31), bit(.e, 30), bit(.e, 29), bit(.e, 28), bit(.e, 27), bit(.e, 26),
        },
    };
    pub const mstp_i3c0 = bit(.b, 4);
    pub const mstp_spi0 = bit(.b, 19);
    pub const mstp_spi1 = bit(.b, 18);

    pub const families = [_]Family{ sci0, sci9, agt, gpt };
};

/// Device-parameterized peripheral inventory and MSTP defaults.
pub const DevicePeriph = struct {
    counts: Counts,
    mstp_base: u32,
    mstp_reset_a: u32,
    mstp_reset_rest: u32,
};

const ra8d2_counts = Counts{
    .agt = 2,
    .acmphs = 4,
    .i3c = 1,
    .sci = 10,
    .spi = 2,
    .riic = 3,
    .gpt = 14,
    .ulpt = 2,
    .poeg = 4,
    .dac = 2,
    .adc = 1,
    .tsn = 1,
    .ssie = 2,
    .sdhi = 2,
    .canfd = 2,
    .ospi = 2,
    .usbfs = 1,
    .usbhs = 1,
    .npu = 0,
    .sram_banks = 4,
};

const ra8p1_counts = Counts{
    .agt = 2,
    .acmphs = 4,
    .i3c = 1,
    .sci = 10,
    .spi = 2,
    .riic = 3,
    .gpt = 14,
    .ulpt = 2,
    .poeg = 4,
    .dac = 2,
    .adc = 1,
    .tsn = 1,
    .ssie = 2,
    .sdhi = 2,
    .canfd = 2,
    .ospi = 2,
    .usbfs = 1,
    .usbhs = 1,
    .npu = 1,
    .sram_banks = 2,
};

const ra8e1_counts = Counts{
    .agt = 2,
    .acmphs = 2,
    .i3c = 0,
    .sci = 6,
    .spi = 2,
    .riic = 2,
    .gpt = 6,
    .ulpt = 2,
    .poeg = 4,
    .dac = 1,
    .adc = 2,
    .tsn = 1,
    .ssie = 2,
    .sdhi = 0,
    .canfd = 2,
    .ospi = 1,
    .usbfs = 1,
    .usbhs = 0,
    .npu = 0,
    .sram_banks = 1,
};

const ra4t1_counts = Counts{
    .agt = 2,
    .acmphs = 0,
    .i3c = 1,
    .sci = 2,
    .spi = 2,
    .riic = 0,
    .gpt = 6,
    .ulpt = 0,
    .poeg = 4,
    .dac = 1,
    .adc = 1,
    .tsn = 1,
    .ssie = 0,
    .sdhi = 0,
    .canfd = 1,
    .ospi = 0,
    .usbfs = 0,
    .usbhs = 0,
    .npu = 0,
    .sram_banks = 1,
};

/// Return canonical integrated peripheral instance counts for `id`.
pub fn countsFor(id: device.DeviceId) Counts {
    return switch (id) {
        .ra8d2 => ra8d2_counts,
        .ra8p1 => ra8p1_counts,
        .ra8e1 => ra8e1_counts,
        .ra4t1 => ra4t1_counts,
    };
}

/// Return device-accurate peripheral inventory and MSTP controller defaults.
pub fn forDevice(id: device.DeviceId) DevicePeriph {
    const dev_bus = bus.forDevice(id);
    return switch (id) {
        .ra8d2, .ra8p1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra8.mstp_reset_a,
            .mstp_reset_rest = ra8.mstp_reset_rest,
        },
        .ra8e1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra8e1.mstp_reset_a,
            .mstp_reset_rest = ra8e1.mstp_reset_rest,
        },
        .ra4t1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra4t1.mstp_reset_a,
            .mstp_reset_rest = ra4t1.mstp_reset_rest,
        },
    };
}

fn verifyFamilies(families: []const Family) void {
    for (families, 0..) |fam, i| {
        if (fam.count == 0 or fam.stride == 0) @compileError("empty peripheral family");
        if (fam.mstp.len != fam.count) @compileError("peripheral count != mstp bit table length");
        if (fam.base < bus.periph_base or fam.end() > bus.periph_ns_base) {
            @compileError("peripheral family outside Secure peripheral bus window");
        }
        for (families[i + 1 ..]) |other| {
            const overlaps = @as(u64, fam.base) < other.end() and @as(u64, other.base) < fam.end();
            if (overlaps) @compileError("overlapping peripheral family register windows");
        }
    }
}

comptime {
    @setEvalBranchQuota(10_000);
    verifyFamilies(&ra8.families);
    verifyFamilies(&ra4t1.families);
    if (ra8.agt.count != 2) @compileError("RA8 AGT count must be 2");
    if (ra8.acmphs.count != 4) @compileError("RA8 ACMPHS count must be 4");
    if (ra8.i3c.count != 1) @compileError("RA8 I3C count must be 1");
}
