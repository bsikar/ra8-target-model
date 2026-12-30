//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical peripheral instance counts, sparse SCI channel inventories,
//! register-window geometry, and module-stop (MSTP) register/bit encodings
//! across `RA8D2`, `RA8P1`, `RA8E1`, and `RA4T1`.
//!
//! Key silicon counts pinned against Renesas Hardware User's Manuals:
//! - `AGT`: 2 channels (`AGT0..1`, `MSTPD5..4` on RA8; `MSTPD3..2` on RA4T1).
//! - `ACMPHS`: 4 channels on RA8D2/RA8P1 (`ACMPHS0..3`, `MSTPD28..25`), 2 on RA8E1, 0 on RA4T1.
//! - `I3C`: 1 controller (`I3C0` at `0x4035_F000`, `MSTPB4`) on RA8D2/RA8P1/RA4T1, 0 on RA8E1.
//! - `SCI`: 10 dense channels (`0..9`) on RA8D2/RA8P1, 6 sparse channels
//!   (`0..4, 9`) on RA8E1, and 2 sparse channels (`0, 9`) on RA4T1.

const bus = @import("bus.zig");
const device = @import("device.zig");
const sysc = @import("sysc.zig");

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
    /// True when multiple instances in this family share a single hardware MSTP
    /// clock-gate bit (e.g. `MSTPE27` gates `GPT4..9` together on `RA8D2`/`RA8P1`).
    /// Drivers must reference-count shared gates before re-setting the stop bit.
    shared_mstp: bool = false,

    /// Base address of instance `index`, or `null` if out of range or on `u32`
    /// overflow.
    pub fn instanceBase(self: Family, index: u8) ?u32 {
        if (index >= self.count) return null;
        const addr: u64 = @as(u64, self.base) + @as(u64, index) * @as(u64, self.stride);
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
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

    /// True if `index` shares its hardware MSTP bit with at least one other
    /// instance in this family (e.g. `GPT4..9` on `RA8D2`/`RA8P1` share
    /// `MSTPE27`, so stopping one channel halts the entire group).
    pub fn isSharedMstp(self: Family, index: u8) bool {
        if (index >= self.mstp.len) return false;
        const target = self.mstp[index];
        for (self.mstp, 0..) |entry, i| {
            if (i != index and entry.reg == target.reg and entry.bit == target.bit) {
                return true;
            }
        }
        return false;
    }
};

/// Canonical per-device integrated peripheral instance counts.
///
/// Note: for sparse-channel peripherals such as `SCI` on `RA8E1` (6 channels:
/// `0..4, 9`) and `RA4T1` (2 channels: `0, 9`), `Counts.sci` reports the total
/// implemented channel count, NOT a dense `0..count-1` upper bound. Use
/// `sciChannelsFor(id)` / `sciChannelMaskFor(id)` / `hasSciChannel(id, ch)` to
/// validate channel numbers.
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

/// Canonical `RA8D2` (4-bank SRAM) dual-core peripheral families and MSTP bit
/// assignments (`RA8D2` HUM `R01UH1065EJ0130` Ch. 4 & §11.2.6..11.2.10).
/// For `RA8P1`-specific 2-bank `MSTPCRA`, `mstp_sram`, and Ethos-U55 `npu`
/// definitions, see `ra8p1` or `forDevice(.ra8p1)`.
pub const ra8 = struct {
    /// `MSTPCRA` silicon reset value (`R01UH1065EJ0130` §11.2.6 p. 443):
    /// `MSTPA0..3` (SRAM0..3) and `MSTPA22..23` (DMAC0/DTC0, DMAC1/DTC1) are `0`
    /// (active out of reset); all other bits reset to `1`.
    pub const mstp_reset_a: u32 = 0xFF3F_FFF0;
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA8D2` 4-bank SRAM module-stop bits (`MSTPA0..3`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 0), bit(.a, 1), bit(.a, 2), bit(.a, 3),
    };
    pub const mstp_dmac0_dtc0 = bit(.a, 22);
    pub const mstp_dmac1_dtc1 = bit(.a, 23);

    pub const sci_channels = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    pub const sci_channel_mask: u16 = 0x03FF;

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
    /// GPT0..13 (`R01UH1065EJ0130` §11.2.10 p. 450).
    /// Note: `GPT4..9` share a single hardware clock-gate bit (`MSTPE27`).
    /// Setting `MSTPE27` to stop any single channel in `4..9` halts all six
    /// channels; check `gpt.isSharedMstp(ch)` before gating off.
    pub const gpt = Family{
        .name = "GPT",
        .base = 0x4032_2000,
        .stride = 0x100,
        .count = 14,
        .shared_mstp = true,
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
    /// Combined `MIPI_CSI` (`0x4034_7000`) + `VIN0` (`0x4034_7400`) capture
    /// subsystem 4 KiB aperture (`R01UH1065EJ0130` Table A3.1 p. 4274), gated
    /// by `MSTPC17`.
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

    /// Ethos-U55 NPU MMIO base (present on `RA8P1` only; see `ra8p1.npu`).
    pub const npu_base: u32 = ra8p1.npu.base;

    /// Complete non-overlapping catalog of MSTP-gated RA8D2 peripheral families.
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

/// `RA8P1` (`R01UH1064EJ0130`) 2-bank SRAM MSTP defaults and Ethos-U55 NPU
/// family (all shared peripheral bases match `ra8`).
pub const ra8p1 = struct {
    /// `MSTPCRA` silicon reset value for 2-bank `RA8P1`: `MSTPA0..1`
    /// (`SRAM0` 1024 KiB, `SRAM1` 640 KiB) and `MSTPA22..23` (`DMAC0/DTC0`,
    /// `DMAC1/DTC1`) are `0` (active out of reset); `MSTPA2..3` remain `1`.
    pub const mstp_reset_a: u32 = 0xFF3F_FFFC;
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA8P1` 2-bank SRAM module-stop bits (`MSTPA0..1`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 0), bit(.a, 1),
    };
    /// Ethos-U55 NPU module-stop bit (`MSTPCRA` bit 16).
    pub const mstp_npu = bit(.a, 16);

    /// Ethos-U55 NPU MMIO window (`0x4014_0000`, 4 KiB, `MSTPA16`).
    pub const npu = Family{
        .name = "NPU",
        .base = 0x4014_0000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{mstp_npu},
    };

    /// Complete non-overlapping catalog of MSTP-gated RA8P1 peripheral families
    /// (all shared `ra8` families plus Ethos-U55 `npu`).
    pub const families = ra8.families ++ [_]Family{npu};
};

/// `RA8E1` (`R01UH1129EJ0110`) MSTP reset defaults, sparse SCI channel
/// inventory (`SCI0..4, SCI9`), and peripheral families (`GPT5` maps to
/// `MSTPE26` independently of `GPT4`, and `ADC`/`DAC` bases differ from
/// dual-core `RA8D2`/`RA8P1`).
pub const ra8e1 = struct {
    pub const mstp_reset_a: u32 = 0xFFB7_7FFC;
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA8E1` single user SRAM bank (`SRAM1` 512 KiB at `0x2206_0000`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 1),
    };

    /// Sparse implemented SCI channels on `RA8E1` (`SCI0..4` and `SCI9`).
    pub const sci_channels = [_]u8{ 0, 1, 2, 3, 4, 9 };
    pub const sci_channel_mask: u16 = 0x021F;

    pub const sci0_4 = Family{
        .name = "SCI0_4",
        .base = 0x4035_8000,
        .stride = 0x100,
        .count = 5,
        .mstp = &.{
            bit(.b, 31), bit(.b, 30), bit(.b, 29), bit(.b, 28), bit(.b, 27),
        },
    };
    pub const sci9 = Family{
        .name = "SCI9",
        .base = 0x4035_8900,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.b, 22)},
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
        .count = 2,
        .mstp = &.{ bit(.b, 9), bit(.b, 8) },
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
        .count = 6,
        .mstp = &.{
            bit(.e, 31), bit(.e, 30), bit(.e, 29), bit(.e, 28), bit(.e, 27), bit(.e, 26),
        },
    };
    pub const poeg = Family{
        .name = "POEG",
        .base = 0x4021_2000,
        .stride = 0x100,
        .count = 4,
        .mstp = &.{ bit(.d, 14), bit(.d, 13), bit(.d, 12), bit(.d, 11) },
    };
    pub const acmphs = Family{
        .name = "ACMPHS",
        .base = 0x4023_6000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.d, 28), bit(.d, 27) },
    };
    pub const adc = Family{
        .name = "ADC12",
        .base = 0x4033_2000,
        .stride = 0x200,
        .count = 2,
        .mstp = &.{ bit(.d, 16), bit(.d, 15) },
    };
    pub const dac = Family{
        .name = "DAC12",
        .base = 0x4033_3000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 20)},
    };
    pub const tsn = Family{
        .name = "TSN",
        .base = 0x4023_5000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 22)},
    };
    pub const canfd = Family{
        .name = "CANFD",
        .base = 0x4038_0000,
        .stride = 0x2000,
        .count = 2,
        .mstp = &.{ bit(.c, 27), bit(.c, 26) },
    };

    pub const families = [_]Family{
        sci0_4,
        sci9,
        spi,
        riic,
        agt,
        ulpt,
        gpt,
        poeg,
        acmphs,
        adc,
        dac,
        tsn,
        canfd,
    };
};

/// `RA4T1` (`R01UH0999EJ0140` Ch. 10) peripheral bases, sparse SCI channel
/// inventory (`SCI0, SCI9`), and MSTP bit assignments.
/// Note: RA4T1 MSTP sits at `0x4008_4000` and `AGT0/1` sit on `MSTPD3/D2`
/// (distinct from RA8 `MSTPD5/D4`).
pub const ra4t1 = struct {
    pub const mstp_reset_a: u32 = 0xFFBF_FF7E; // SRAM0 + DMAC/DTC active
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA4T1` single user SRAM bank (`SRAM0` 40 KiB at `0x2000_0000`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 0),
    };

    /// Sparse implemented SCI channels on `RA4T1` (`SCI0` and `SCI9`).
    pub const sci_channels = [_]u8{ 0, 9 };
    pub const sci_channel_mask: u16 = 0x0201;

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

/// Device-parameterized peripheral inventory, sparse SCI channel list, and
/// MSTP defaults.
pub const DevicePeriph = struct {
    counts: Counts,
    mstp_base: u32,
    mstp_reset_a: u32,
    mstp_reset_rest: u32,
    /// Ordered list of physical SRAM bank MSTP control bits (`len == counts.sram_banks`).
    mstp_sram: []const MstpBit,
    /// Ordered list of implemented SCI channel IDs (sparse on `RA8E1`/`RA4T1`).
    sci_channels: []const u8,
    /// Bitmask of implemented SCI channels (`bit N == 1` iff `SCIN` exists).
    sci_channel_mask: u16,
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

/// Return the ordered slice of implemented SCI channel IDs for `id`.
/// Handles sparse numbering on `RA8E1` (`0..4, 9`) and `RA4T1` (`0, 9`).
pub fn sciChannelsFor(id: device.DeviceId) []const u8 {
    return switch (id) {
        .ra8d2, .ra8p1 => &ra8.sci_channels,
        .ra8e1 => &ra8e1.sci_channels,
        .ra4t1 => &ra4t1.sci_channels,
    };
}

/// Return the bitmask of implemented SCI channels for `id` (`bit N == 1` iff
/// `SCIN` is implemented on silicon).
pub fn sciChannelMaskFor(id: device.DeviceId) u16 {
    return switch (id) {
        .ra8d2, .ra8p1 => ra8.sci_channel_mask,
        .ra8e1 => ra8e1.sci_channel_mask,
        .ra4t1 => ra4t1.sci_channel_mask,
    };
}

/// True if SCI channel `channel` exists on `id` (safe for sparse-channel MCUs
/// such as `RA8E1` and `RA4T1`, where `SCI9` exists despite `counts.sci < 10`).
pub fn hasSciChannel(id: device.DeviceId, channel: u8) bool {
    if (channel >= 16) return false;
    return (sciChannelMaskFor(id) & (@as(u16, 1) << @intCast(channel))) != 0;
}

/// Return device-accurate peripheral inventory, sparse SCI channel list, and
/// MSTP controller defaults.
pub fn forDevice(id: device.DeviceId) DevicePeriph {
    const dev_bus = bus.forDevice(id);
    return switch (id) {
        .ra8d2 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra8.mstp_reset_a,
            .mstp_reset_rest = ra8.mstp_reset_rest,
            .mstp_sram = &ra8.mstp_sram,
            .sci_channels = sciChannelsFor(id),
            .sci_channel_mask = sciChannelMaskFor(id),
        },
        .ra8p1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra8p1.mstp_reset_a,
            .mstp_reset_rest = ra8p1.mstp_reset_rest,
            .mstp_sram = &ra8p1.mstp_sram,
            .sci_channels = sciChannelsFor(id),
            .sci_channel_mask = sciChannelMaskFor(id),
        },
        .ra8e1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra8e1.mstp_reset_a,
            .mstp_reset_rest = ra8e1.mstp_reset_rest,
            .mstp_sram = &ra8e1.mstp_sram,
            .sci_channels = sciChannelsFor(id),
            .sci_channel_mask = sciChannelMaskFor(id),
        },
        .ra4t1 => .{
            .counts = countsFor(id),
            .mstp_base = dev_bus.mstp_base,
            .mstp_reset_a = ra4t1.mstp_reset_a,
            .mstp_reset_rest = ra4t1.mstp_reset_rest,
            .mstp_sram = &ra4t1.mstp_sram,
            .sci_channels = sciChannelsFor(id),
            .sci_channel_mask = sciChannelMaskFor(id),
        },
    };
}

const Window = struct {
    base: u32,
    size: u32,

    fn end(self: Window) u64 {
        return @as(u64, self.base) + self.size;
    }
};

fn verifyFamilies(
    families: []const Family,
    bus_base: u32,
    bus_end: u64,
    fixed_controllers: []const Window,
) void {
    for (families, 0..) |fam, i| {
        if (fam.count == 0 or fam.stride == 0) @compileError("empty peripheral family");
        if (fam.mstp.len != fam.count) @compileError("peripheral count != mstp bit table length");
        if (fam.base < bus_base or fam.end() > bus_end) {
            @compileError("peripheral family outside device Secure peripheral bus window");
        }
        for (fixed_controllers) |ctrl| {
            const overlaps_ctrl = @as(u64, fam.base) < ctrl.end() and @as(u64, ctrl.base) < fam.end();
            if (overlaps_ctrl) @compileError("peripheral family overlaps fixed SoC controller window");
        }
        for (families[i + 1 ..]) |other| {
            const overlaps = @as(u64, fam.base) < other.end() and @as(u64, other.base) < fam.end();
            if (overlaps) @compileError("overlapping peripheral family register windows");
        }
    }
}

comptime {
    @setEvalBranchQuota(20_000);

    const ra8_fixed = [_]Window{
        .{ .base = sysc.base, .size = sysc.window_size },
        .{ .base = bus.icu_common_base, .size = 0x1000 },
        .{ .base = bus.icu_base, .size = 0x1000 },
        .{ .base = bus.cpscu_base, .size = 0x1000 },
        .{ .base = bus.mstp_base, .size = 0x1000 },
        .{ .base = bus.pscu_base, .size = 0x1000 },
    };
    const ra8e1_fixed = [_]Window{
        .{ .base = sysc.base, .size = sysc.window_size },
        .{ .base = bus.ra8e1.icu_common_base, .size = 0x1000 },
        .{ .base = bus.ra8e1.icu_base, .size = 0x1000 },
        .{ .base = bus.ra8e1.cpscu_base, .size = 0x1000 },
        .{ .base = bus.ra8e1.dma_base, .size = 0x400 },
        .{ .base = bus.ra8e1.mstp_base, .size = 0x1000 },
        .{ .base = bus.ra8e1.pscu_base, .size = 0x1000 },
    };
    const ra4t1_fixed = [_]Window{
        .{ .base = sysc.base, .size = sysc.forDevice(.ra4t1).window_size },
        .{ .base = bus.ra4t1.icu_base, .size = 0x1000 },
        .{ .base = bus.ra4t1.mstp_base, .size = 0x1000 },
        .{ .base = bus.ra4t1.pscu_base, .size = 0x1000 },
    };

    verifyFamilies(&ra8.families, bus.periph_base, bus.periph_ns_base, &ra8_fixed);
    verifyFamilies(&ra8p1.families, bus.periph_base, bus.periph_ns_base, &ra8_fixed);
    verifyFamilies(&ra8e1.families, bus.ra8e1.periph_base, bus.ra8e1.periph_ns_base, &ra8e1_fixed);
    verifyFamilies(
        &ra4t1.families,
        bus.ra4t1.periph_base,
        @as(u64, bus.ra4t1.periph_base) + bus.ra4t1.periph_window_size,
        &ra4t1_fixed,
    );

    if (ra8.agt.count != 2) @compileError("RA8 AGT count must be 2");
    if (ra8.acmphs.count != 4) @compileError("RA8 ACMPHS count must be 4");
    if (ra8.i3c.count != 1) @compileError("RA8 I3C count must be 1");

    for ([_]device.DeviceId{ .ra8d2, .ra8p1, .ra8e1, .ra4t1 }) |id| {
        const dp = forDevice(id);
        if (dp.mstp_sram.len != id.sramBankCount()) {
            @compileError("mstp_sram length != device sramBankCount");
        }
        if (dp.sci_channels.len != dp.counts.sci) {
            @compileError("sci_channels length != counts.sci");
        }
        if (@popCount(dp.sci_channel_mask) != dp.counts.sci) {
            @compileError("popCount(sci_channel_mask) != counts.sci");
        }
        for (dp.sci_channels) |ch| {
            if (!hasSciChannel(id, ch)) @compileError("sci_channels entry missing from sci_channel_mask");
        }
    }
}
