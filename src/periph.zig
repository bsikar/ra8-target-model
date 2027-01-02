//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical peripheral instance counts, sparse SCI channel inventories,
//! register-window geometry, non-MSTP system blocks, and module-stop (MSTP)
//! register/bit encodings across `RA8D2`, `RA8P1`, `RA8E1`, and `RA4T1`.
//!
//! Key silicon counts pinned against Renesas Hardware User's Manuals and FSP
//! device headers (`R7KA8D2KF_core0.h`, `R7KA8P1KF_core0.h`, `R7FA8E1AF.h`,
//! `R7FA4T1BB.h`):
//! - `AGT`: 2 channels (`AGT0..1`, `MSTPD5..4` on RA8; `MSTPD3..2` on RA4T1).
//! - `ACMPHS`: 4 channels on RA8D2/RA8P1 (`ACMPHS0..3`, `MSTPD28..25`),
//!   2 on RA8E1 (`MSTPD28..27`), 3 on RA4T1 (`ACMPHS0..2`, `MSTPD28..26`).
//! - `I3C`: 1 controller (`I3C0`, `MSTPB4`) on RA8D2/RA8P1 (`0x4035_F000`) and
//!   RA4T1 (`0x4011_F000`), 0 on RA8E1.
//! - `SCI`: 10 dense channels (`0..9`) on RA8D2/RA8P1, 6 sparse channels
//!   (`0..4, 9`) on RA8E1, and 2 sparse channels (`0, 9`) on RA4T1.
//! - `FACI`: `0x4011_E000` (cmd `0x4010_0000`) on RA8E1; `0x407F_E000`
//!   (cmd `0x407E_0000`) on RA4T1.
//! - `TFU`: `0x4002_1000` (`MSTPC20`) on RA4T1 only.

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

/// One strided MSTP-gated peripheral family: instance `i` sits at
/// `base + i * stride` and is clock-gated by `mstp[i]`.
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

/// One always-on, un-gated, or sub-aperture peripheral register block
/// (e.g. `PORT`, `PFS`, `PMISC`, `RTC`, `WDT`, `IWDT`, `IPC`, `CPU_CTRL`,
/// `MRMS`, `MACI`, `SDRAMC`, `BUS`, `RMPU`, `FACI`, `FCACHE`, `VIN`, `ETH`
/// sub-blocks).
pub const Block = struct {
    name: []const u8,
    base: u32,
    stride: u32,
    count: u8 = 1,
    /// Optional governing MSTP bit when this block is a sub-aperture of an
    /// MSTP-gated subsystem (e.g. `VIN0` under `MSTPC17`, `GWCA0` under `MSTPC30`).
    mstp: ?MstpBit = null,

    /// Base address of instance `index`, or `null` if out of range or on `u32`
    /// overflow.
    pub fn instanceBase(self: Block, index: u8) ?u32 {
        if (index >= self.count) return null;
        const addr: u64 = @as(u64, self.base) + @as(u64, index) * @as(u64, self.stride);
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// Total byte span occupied by all `count` instances (`count * stride`).
    pub fn span(self: Block) u64 {
        return @as(u64, self.count) * self.stride;
    }

    /// Exclusive end address of the block register window.
    pub fn end(self: Block) u64 {
        return @as(u64, self.base) + self.span();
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
    /// Number of DMAC controllers (each hosting 8 channels).
    dmac: u8 = 0,
    /// Number of DTC controllers.
    dtc: u8 = 0,
    /// Number of WDT instances (`WDT0` or `WDT0..1`).
    wdt: u8 = 0,
    /// Number of RTC instances (`1` on RA8, `0` on RA4T1).
    rtc: u8 = 0,
    /// Number of Ethernet MAC/switch instances (`1` ESWM on RA8D2/RA8P1, `1` ETHERC0 on RA8E1, `0` on RA4T1).
    eth: u8 = 0,
    /// Number of CEU capture units (`1` on RA8, `0` on RA4T1).
    ceu: u8 = 0,
    /// Number of VIN MIPI-CSI capture units (`1` on RA8D2/RA8P1, `0` on RA8E1/RA4T1).
    vin: u8 = 0,
    /// Number of Trigonometric Function Units (`1` on RA4T1, `0` on RA8).
    tfu: u8 = 0,
};

/// Canonical `RA8D2` (4-bank SRAM) dual-core peripheral families, always-on
/// system blocks, and MSTP bit assignments (`RA8D2` HUM `R01UH1065EJ0130`
/// Ch. 4 & §11.2.6..11.2.10, `R7KA8D2KF_core0.h`).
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
    pub const mstp_ethphyclk = bit(.c, 28);
    pub const mstp_eswm = bit(.c, 30);

    pub const dmac_channels_per_unit: u8 = 8;
    pub const dmac_channel_stride: u32 = 0x40;

    pub const sci_channels = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    pub const sci_channel_mask: u16 = 0x03FF;

    /// Dual DMAC controllers (`DMAC0` `0x4000_A000`, `DMAC1` `0x4000_A400`),
    /// each with 8 channels at `0x40` byte stride, gated by `MSTPA22`/`MSTPA23`.
    pub const dmac = Family{
        .name = "DMAC",
        .base = 0x4000_A000,
        .stride = 0x400,
        .count = 2,
        .mstp = &.{ mstp_dmac0_dtc0, mstp_dmac1_dtc1 },
    };
    /// Dual DTC controllers (`DTC0` `0x4000_AC00`, `DTC1` `0x4000_AC80`),
    /// sharing `MSTPA22`/`MSTPA23` with `DMAC0`/`DMAC1`.
    pub const dtc = Family{
        .name = "DTC",
        .base = 0x4000_AC00,
        .stride = 0x80,
        .count = 2,
        .mstp = &.{ mstp_dmac0_dtc0, mstp_dmac1_dtc1 },
    };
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
    /// GPT PWM Output Delay Generation (`GPT_ODC` / `PDG`, `0x4032_4000`, `MSTPD6`).
    pub const pdg = Family{
        .name = "PDG",
        .base = 0x4032_4000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 6)},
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
    /// by `MSTPC17`. See `ra8.vin` for the explicit `VIN0` sub-block.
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
    /// Layer-2 Ethernet Switch (`ESWM` subsystem `0x403C_0000..0x403F_0000`:
    /// `MFWD`, `ESWM`, `COMA`, `ETHA0/1`, `RMAC0/1`, `GWCA0`, `GPTP`), gated by
    /// `MSTPC30`. See `ra8.eth` for individual sub-block windows.
    pub const eswm = Family{
        .name = "ESWM",
        .base = 0x403C_0000,
        .stride = 0x30000,
        .count = 1,
        .mstp = &.{mstp_eswm},
    };

    /// Layer-2 Ethernet Switch (`ESWM`) sub-block windows (`R7KA8D2KF_core0.h`).
    pub const eth = struct {
        pub const mfwd = Block{ .name = "MFWD", .base = 0x403C_0000, .stride = 0x8000, .mstp = mstp_eswm };
        pub const eswm_ctrl = Block{ .name = "ESWM_CTRL", .base = 0x403C_8000, .stride = 0x1000, .mstp = mstp_eswm };
        pub const coma = Block{ .name = "COMA", .base = 0x403C_9000, .stride = 0x1000, .mstp = mstp_eswm };
        pub const etha = Block{ .name = "ETHA", .base = 0x403C_A000, .stride = 0x2000, .count = 2, .mstp = mstp_eswm };
        pub const rmac = Block{ .name = "RMAC", .base = 0x403C_B000, .stride = 0x2000, .count = 2, .mstp = mstp_eswm };
        pub const gwca0 = Block{ .name = "GWCA0", .base = 0x403C_E000, .stride = 0x2000, .mstp = mstp_eswm };
        pub const gptp = Block{ .name = "GPTP", .base = 0x403E_0000, .stride = 0x10000, .mstp = mstp_eswm };
    };

    // Always-on, un-gated, and subsystem register blocks (`R7KA8D2KF_core0.h`).
    pub const rmpu = Block{ .name = "RMPU", .base = 0x4000_0000, .stride = 0x1000 };
    pub const mmpu = Block{ .name = "MMPU", .base = 0x4000_0000, .stride = 0xD00 };
    pub const spmon = Block{ .name = "SPMON", .base = 0x4000_0D00, .stride = 0x100 };
    pub const sram_ctrl = Block{ .name = "SRAM_CTRL", .base = 0x4000_2000, .stride = 0x1000 };
    pub const bus_ctrl = Block{ .name = "BUS", .base = 0x4000_3000, .stride = 0xC00 };
    pub const sdramc = Block{ .name = "SDRAMC", .base = 0x4000_3C00, .stride = 0x400 };
    pub const dma_ctrl = Block{ .name = "DMA_CTRL", .base = 0x4000_A800, .stride = 0x80, .count = 2 };
    /// CPU1 release/halt controller (`CPU1INITVTOR`/`CPU1WAITCR`/`CPU1ACTCSR`, HUM §2.9.1).
    pub const cpu_ctrl = Block{ .name = "CPU_CTRL", .base = 0x4000_F000, .stride = 0x100 };
    pub const cpu_ocd = Block{ .name = "CPU_OCD", .base = 0x4001_1000, .stride = 0x1000 };
    pub const cpu_dbg = Block{ .name = "CPU_DBG", .base = 0x4001_B000, .stride = 0x1000 };
    pub const cache_m33 = Block{ .name = "CACHE_M33", .base = 0x4001_C000, .stride = 0x100 };
    pub const tcm_ctrl = Block{ .name = "TCM_CTRL", .base = 0x4001_C800, .stride = 0x100 };
    /// Low-Power Mode sub-window within `R_SYSTEM` (see `sysc` for full offsets).
    pub const lpm = Block{ .name = "LPM", .base = 0x4001_E00C, .stride = 0x4 };
    /// Voltage Monitor (LVD/PVD) sub-window within `R_SYSTEM` (see `sysc` for full offsets).
    pub const lvd = Block{ .name = "LVD", .base = 0x4001_E0E0, .stride = 0x20 };
    /// VBATT Backup control & `VBTBKR[0..127]` sub-window within `R_SYSTEM`.
    pub const bkup = Block{ .name = "BKUP", .base = 0x4001_EC40, .stride = 0x140 };
    pub const ipc = Block{ .name = "IPC", .base = 0x4002_0000, .stride = 0x1000 };
    /// MRAM Command-Issuing Window (`0x4012_0000`, 64 KiB).
    pub const mram_cmd = Block{ .name = "MRAM_CMD", .base = 0x4012_0000, .stride = 0x10000 };
    /// MRAM Read/ECC Control (`MRMS`, `0x4013_C000`, 8 KiB).
    pub const mrms = Block{ .name = "MRMS", .base = 0x4013_C000, .stride = 0x2000 };
    /// MRAM Sequencer / Programming Interface (`MACI`, `0x4013_E000`, 8 KiB).
    pub const maci = Block{ .name = "MACI", .base = 0x4013_E000, .stride = 0x2000 };
    pub const rtc = Block{ .name = "RTC", .base = 0x4020_2000, .stride = 0x100 };
    pub const iwdt = Block{ .name = "IWDT", .base = 0x4020_2200, .stride = 0x100 };
    pub const wdt = Block{ .name = "WDT", .base = 0x4020_2600, .stride = 0x100, .count = 2 };
    pub const dotf = Block{ .name = "DOTF", .base = 0x4026_8800, .stride = 0x100, .count = 2 };
    pub const mipi_phy = Block{ .name = "MIPI_PHY", .base = 0x4034_6C00, .stride = 0x400 };
    /// Video Input (`VIN0`, `0x4034_7400`) inside the 4 KiB `mipi_csi` aperture.
    pub const vin = Block{ .name = "VIN0", .base = 0x4034_7400, .stride = 0xC00, .mstp = bit(.c, 17) };
    /// CANFD Message RAM ECC (`ECCMB0/1` / `CNECC0/1`, `0x4036_F200`, stride `0x100`).
    pub const cnecc = Block{ .name = "CNECC", .base = 0x4036_F200, .stride = 0x100, .count = 2 };
    pub const port = Block{ .name = "PORT", .base = 0x4040_0000, .stride = 0x20, .count = 15 };
    pub const pfs = Block{ .name = "PFS", .base = 0x4040_0800, .stride = 0x3C0 };
    pub const pmisc = Block{ .name = "PMISC", .base = 0x4040_0D00, .stride = 0x80 };

    /// JTAG Boundary Scan (BSCAN) TAP metadata (non-MMIO IEEE 1149.1 interface).
    pub const bscan = struct {
        pub const jtir_bits: u8 = 4;
        pub const jtidr_bits: u8 = 32;
        pub const jtir_reset: u32 = 0x0E;
        pub const jtidr_reset: u32 = 0x085D_A447;
    };

    /// Ethos-U55 NPU MMIO base (present on `RA8P1` only; see `ra8p1.npu`).
    pub const npu_base: u32 = ra8p1.npu.base;

    /// Complete non-overlapping catalog of MSTP-gated RA8D2 peripheral families.
    pub const families = [_]Family{
        dmac,
        dtc,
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
        pdg,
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
        eswm,
    };

    /// Complete non-overlapping catalog of top-level always-on / un-gated RA8D2
    /// peripheral blocks outside `R_SYSTEM` and `families`.
    pub const blocks = [_]Block{
        rmpu,
        sram_ctrl,
        bus_ctrl,
        sdramc,
        dma_ctrl,
        cpu_ctrl,
        cpu_ocd,
        cpu_dbg,
        cache_m33,
        tcm_ctrl,
        ipc,
        mram_cmd,
        mrms,
        maci,
        rtc,
        iwdt,
        wdt,
        dotf,
        mipi_phy,
        cnecc,
        port,
        pfs,
        pmisc,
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

    /// Always-on / un-gated RA8P1 system blocks (identical to `ra8.blocks`).
    pub const blocks = ra8.blocks;
};

/// `RA8E1` (`R01UH1129EJ0110` / `R7FA8E1AF.h`) MSTP reset defaults, sparse SCI
/// channel inventory (`SCI0..4, SCI9`), peripheral families, and system blocks
/// (`GPT5` maps to `MSTPE26` independently of `GPT4`, `ADC`/`DAC` bases differ
/// from dual-core `RA8D2`/`RA8P1`, `EDMAC0`/`ETHERC0` sit at `0x4035_4000`,
/// and `FACI` sits at `0x4011_E000` with command area `0x4010_0000`).
pub const ra8e1 = struct {
    pub const mstp_reset_a: u32 = 0xFFB7_7FFC;
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA8E1` single user SRAM bank (`SRAM1` 512 KiB at `0x2206_0000`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 1),
    };
    pub const mstp_dmac_dtc = bit(.a, 22);

    /// Sparse implemented SCI channels on `RA8E1` (`SCI0..4` and `SCI9`).
    pub const sci_channels = [_]u8{ 0, 1, 2, 3, 4, 9 };
    pub const sci_channel_mask: u16 = 0x021F;

    pub const dmac = Family{
        .name = "DMAC",
        .base = 0x4000_A000,
        .stride = 0x200,
        .count = 1,
        .mstp = &.{mstp_dmac_dtc},
    };
    pub const dtc = Family{
        .name = "DTC",
        .base = 0x4000_AC00,
        .stride = 0x80,
        .count = 1,
        .mstp = &.{mstp_dmac_dtc},
    };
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
    pub const ospi = Family{
        .name = "OSPI",
        .base = 0x4026_8000,
        .stride = 0x400,
        .count = 1,
        .mstp = &.{bit(.b, 16)},
    };
    pub const usbfs = Family{
        .name = "USBFS",
        .base = 0x4025_0000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.b, 11)},
    };
    /// Combined `EDMAC0` (`0x4035_4000`) + `ETHERC0` (`0x4035_4100`) 10/100 RMII
    /// Ethernet controller (`R7FA8E1AF.h`, `MSTPB15`).
    pub const etherc0 = Family{
        .name = "ETHERC0",
        .base = 0x4035_4000,
        .stride = 0x1000,
        .count = 1,
        .mstp = &.{bit(.b, 15)},
    };
    pub const edmac0_base: u32 = 0x4035_4000;
    pub const etherc0_base: u32 = 0x4035_4100;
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
    pub const ssie = Family{
        .name = "SSIE",
        .base = 0x4025_D000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.c, 8), bit(.c, 7) },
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
    pub const rsip = Family{
        .name = "RSIP",
        .base = 0x403B_0000,
        .stride = 0x2000,
        .count = 1,
        .mstp = &.{bit(.c, 31)},
    };

    // Always-on / system peripheral blocks on RA8E1 (`R7FA8E1AF.h`).
    pub const rmpu = Block{ .name = "RMPU", .base = 0x4000_0000, .stride = 0x1000 };
    pub const sram_ctrl = Block{ .name = "SRAM_CTRL", .base = 0x4000_2000, .stride = 0x1000 };
    pub const bus_ctrl = Block{ .name = "BUS", .base = 0x4000_3000, .stride = 0x1000 };
    pub const fcache = Block{ .name = "FCACHE", .base = 0x4001_C100, .stride = 0x100 };
    /// RA8E1 FACI command-issuing area (`R_FACI_HP_CMD_BASE = 0x4010_0000`).
    pub const faci_cmd = Block{ .name = "FACI_CMD", .base = 0x4010_0000, .stride = 0x1000 };
    /// RA8E1 FACI control registers (`R_FACI_HP_BASE = 0x4011_E000`).
    pub const faci = Block{ .name = "FACI", .base = 0x4011_E000, .stride = 0x1000 };
    pub const rtc = Block{ .name = "RTC", .base = 0x4020_2000, .stride = 0x100 };
    pub const iwdt = Block{ .name = "IWDT", .base = 0x4020_2200, .stride = 0x100 };
    pub const wdt = Block{ .name = "WDT", .base = 0x4020_2600, .stride = 0x100 };
    pub const dotf = Block{ .name = "DOTF", .base = 0x4026_8800, .stride = 0x100 };
    pub const cnecc = Block{ .name = "CNECC", .base = 0x4036_F200, .stride = 0x100, .count = 2 };
    pub const port = Block{ .name = "PORT", .base = 0x4040_0000, .stride = 0x20, .count = 10 };
    pub const pfs = Block{ .name = "PFS", .base = 0x4040_0800, .stride = 0x280 };
    pub const pmisc = Block{ .name = "PMISC", .base = 0x4040_0D00, .stride = 0x80 };

    pub const families = [_]Family{
        dmac,
        dtc,
        sci0_4,
        sci9,
        spi,
        riic,
        ospi,
        usbfs,
        etherc0,
        agt,
        ulpt,
        gpt,
        poeg,
        acmphs,
        adc,
        dac,
        tsn,
        ssie,
        canfd,
        cac,
        crc,
        doc,
        elc,
        ceu,
        rsip,
    };

    pub const blocks = [_]Block{
        rmpu,
        sram_ctrl,
        bus_ctrl,
        fcache,
        faci_cmd,
        faci,
        rtc,
        iwdt,
        wdt,
        dotf,
        cnecc,
        port,
        pfs,
        pmisc,
    };
};

/// `RA4T1` (`R01UH0999EJ0140` Ch. 10 / `R7FA4T1BB.h`) peripheral bases, sparse
/// SCI channel inventory (`SCI0, SCI9`), system blocks, and MSTP bit
/// assignments.
/// Note: RA4T1 MSTP sits at `0x4008_4000`, `AGT0/1` sit on `MSTPD3/D2`
/// (distinct from RA8 `MSTPD5/D4`), `ACMPHS0..2` sit at `0x400F_4000`
/// (`MSTPD28..26`), and `FACI` sits in FLBIU (`0x407E_0000`/`0x407F_E000`).
pub const ra4t1 = struct {
    pub const mstp_reset_a: u32 = 0xFFBF_FF7E; // SRAM0 + DMAC/DTC active
    pub const mstp_reset_rest: u32 = 0xFFFF_FFFF;

    /// `RA4T1` single user SRAM bank (`SRAM0` 40 KiB at `0x2000_0000`).
    pub const mstp_sram = [_]MstpBit{
        bit(.a, 0),
    };
    pub const mstp_dmac_dtc = bit(.a, 22);

    /// Sparse implemented SCI channels on `RA4T1` (`SCI0` and `SCI9`).
    pub const sci_channels = [_]u8{ 0, 9 };
    pub const sci_channel_mask: u16 = 0x0201;

    pub const dmac = Family{
        .name = "DMAC",
        .base = 0x4000_5000,
        .stride = 0x200,
        .count = 1,
        .mstp = &.{mstp_dmac_dtc},
    };
    pub const dtc = Family{
        .name = "DTC",
        .base = 0x4000_5400,
        .stride = 0x40,
        .count = 1,
        .mstp = &.{mstp_dmac_dtc},
    };
    pub const tfu = Family{
        .name = "TFU",
        .base = 0x4002_1000,
        .stride = 0x20,
        .count = 1,
        .mstp = &.{bit(.c, 20)},
    };
    pub const elc = Family{
        .name = "ELC",
        .base = 0x4008_2000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.c, 14)},
    };
    pub const cac = Family{
        .name = "CAC",
        .base = 0x4008_3600,
        .stride = 0x10,
        .count = 1,
        .mstp = &.{bit(.c, 0)},
    };
    pub const poeg = Family{
        .name = "POEG",
        .base = 0x4008_A000,
        .stride = 0x100,
        .count = 4,
        .mstp = &.{ bit(.d, 14), bit(.d, 13), bit(.d, 12), bit(.d, 11) },
    };
    pub const canfd = Family{
        .name = "CANFD",
        .base = 0x400B_0000,
        .stride = 0x2000,
        .count = 1,
        .mstp = &.{bit(.c, 27)},
    };
    pub const agt = Family{
        .name = "AGT",
        .base = 0x400E_8000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.d, 3), bit(.d, 2) },
    };
    pub const tsn = Family{
        .name = "TSN",
        .base = 0x400F_3000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 22)},
    };
    pub const acmphs = Family{
        .name = "ACMPHS",
        .base = 0x400F_4000,
        .stride = 0x100,
        .count = 3,
        .mstp = &.{ bit(.d, 28), bit(.d, 27), bit(.d, 26) },
    };
    pub const crc = Family{
        .name = "CRC",
        .base = 0x4010_8000,
        .stride = 0x20,
        .count = 1,
        .mstp = &.{bit(.c, 1)},
    };
    pub const doc = Family{
        .name = "DOC",
        .base = 0x4010_9000,
        .stride = 0x20,
        .count = 1,
        .mstp = &.{bit(.c, 13)},
    };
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
    pub const spi = Family{
        .name = "SPI",
        .base = 0x4011_A000,
        .stride = 0x100,
        .count = 2,
        .mstp = &.{ bit(.b, 19), bit(.b, 18) },
    };
    pub const i3c = Family{
        .name = "I3C",
        .base = 0x4011_F000,
        .stride = 0x400,
        .count = 1,
        .mstp = &.{bit(.b, 4)},
    };
    pub const trng = Family{
        .name = "TRNG",
        .base = 0x4016_2000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.c, 28)},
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
    pub const adc = Family{
        .name = "ADC12",
        .base = 0x4017_0000,
        .stride = 0x200,
        .count = 1,
        .mstp = &.{bit(.d, 16)},
    };
    pub const dac = Family{
        .name = "DAC12",
        .base = 0x4017_1000,
        .stride = 0x100,
        .count = 1,
        .mstp = &.{bit(.d, 20)},
    };

    // Preserved legacy individual MSTP bit aliases.
    pub const mstp_i3c0 = bit(.b, 4);
    pub const mstp_spi0 = bit(.b, 19);
    pub const mstp_spi1 = bit(.b, 18);

    // Always-on / system peripheral blocks on RA4T1 (`R7FA4T1BB.h`).
    pub const rmpu = Block{ .name = "RMPU", .base = 0x4000_0000, .stride = 0x1000 };
    pub const sram_ctrl = Block{ .name = "SRAM_CTRL", .base = 0x4000_2000, .stride = 0x1000 };
    pub const bus_ctrl = Block{ .name = "BUS", .base = 0x4000_3000, .stride = 0x1000 };
    pub const dma_ctrl = Block{ .name = "DMA_CTRL", .base = 0x4000_5200, .stride = 0x200 };
    pub const fcache = Block{ .name = "FCACHE", .base = 0x4001_C000, .stride = 0x200 };
    pub const port = Block{ .name = "PORT", .base = 0x4008_0000, .stride = 0x20, .count = 9 };
    pub const pfs = Block{ .name = "PFS", .base = 0x4008_0800, .stride = 0x240 };
    pub const pmisc = Block{ .name = "PMISC", .base = 0x4008_0D00, .stride = 0x40 };
    pub const iwdt = Block{ .name = "IWDT", .base = 0x4008_3200, .stride = 0x100 };
    pub const wdt = Block{ .name = "WDT", .base = 0x4008_3400, .stride = 0x100 };
    /// RA4T1 FACI command-issuing area in FLBIU (`0x407E_0000`).
    pub const faci_cmd = Block{ .name = "FACI_CMD", .base = 0x407E_0000, .stride = 0x1000 };
    /// RA4T1 FACI control registers in FLBIU (`0x407F_E000`).
    pub const faci = Block{ .name = "FACI", .base = 0x407F_E000, .stride = 0x1000 };

    pub const families = [_]Family{
        dmac,
        dtc,
        tfu,
        elc,
        cac,
        poeg,
        canfd,
        agt,
        tsn,
        acmphs,
        crc,
        doc,
        sci0,
        sci9,
        spi,
        i3c,
        trng,
        gpt,
        adc,
        dac,
    };

    /// Always-on peripheral blocks inside the primary PSBIU/PLBIU/PHBIU bus
    /// (`0x4000_0000..0x4018_0000`). FLBIU blocks (`faci_cmd`, `faci`) sit at
    /// `0x407E_0000..0x4080_0000` (see `flbiu_blocks`).
    pub const blocks = [_]Block{
        rmpu,
        sram_ctrl,
        bus_ctrl,
        dma_ctrl,
        fcache,
        port,
        pfs,
        pmisc,
        iwdt,
        wdt,
    };

    /// RA4T1 Flash Bus Interface Unit (FLBIU `0x407E_0000..0x4080_0000`) blocks.
    pub const flbiu_blocks = [_]Block{
        faci_cmd,
        faci,
    };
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
    .dmac = 2,
    .dtc = 2,
    .wdt = 2,
    .rtc = 1,
    .eth = 1,
    .ceu = 1,
    .vin = 1,
    .tfu = 0,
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
    .dmac = 2,
    .dtc = 2,
    .wdt = 2,
    .rtc = 1,
    .eth = 1,
    .ceu = 1,
    .vin = 1,
    .tfu = 0,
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
    .dmac = 1,
    .dtc = 1,
    .wdt = 1,
    .rtc = 1,
    .eth = 1,
    .ceu = 1,
    .vin = 0,
    .tfu = 0,
};

const ra4t1_counts = Counts{
    .agt = 2,
    .acmphs = 3,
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
    .dmac = 1,
    .dtc = 1,
    .wdt = 1,
    .rtc = 0,
    .eth = 0,
    .ceu = 0,
    .vin = 0,
    .tfu = 1,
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

fn verifyBlocks(
    blocks: []const Block,
    families: []const Family,
    bus_base: u32,
    bus_end: u64,
    fixed_controllers: []const Window,
) void {
    for (blocks, 0..) |blk, i| {
        if (blk.count == 0 or blk.stride == 0) @compileError("empty peripheral block");
        if (blk.base < bus_base or blk.end() > bus_end) {
            @compileError("peripheral block outside device Secure peripheral bus window");
        }
        for (fixed_controllers) |ctrl| {
            const overlaps_ctrl = @as(u64, blk.base) < ctrl.end() and @as(u64, ctrl.base) < blk.end();
            if (overlaps_ctrl) @compileError("peripheral block overlaps fixed SoC controller window");
        }
        for (families) |fam| {
            const overlaps_fam = @as(u64, blk.base) < fam.end() and @as(u64, fam.base) < blk.end();
            if (overlaps_fam) @compileError("peripheral block overlaps MSTP-gated peripheral family");
        }
        for (blocks[i + 1 ..]) |other| {
            const overlaps = @as(u64, blk.base) < other.end() and @as(u64, other.base) < blk.end();
            if (overlaps) @compileError("overlapping peripheral block register windows");
        }
    }
}

comptime {
    @setEvalBranchQuota(50_000);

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
    verifyBlocks(&ra8.blocks, &ra8.families, bus.periph_base, bus.periph_ns_base, &ra8_fixed);
    verifyFamilies(&ra8p1.families, bus.periph_base, bus.periph_ns_base, &ra8_fixed);
    verifyBlocks(&ra8p1.blocks, &ra8p1.families, bus.periph_base, bus.periph_ns_base, &ra8_fixed);
    verifyFamilies(&ra8e1.families, bus.ra8e1.periph_base, bus.ra8e1.periph_ns_base, &ra8e1_fixed);
    verifyBlocks(&ra8e1.blocks, &ra8e1.families, bus.ra8e1.periph_base, bus.ra8e1.periph_ns_base, &ra8e1_fixed);
    verifyFamilies(
        &ra4t1.families,
        bus.ra4t1.periph_base,
        @as(u64, bus.ra4t1.periph_base) + bus.ra4t1.periph_window_size,
        &ra4t1_fixed,
    );
    verifyBlocks(
        &ra4t1.blocks,
        &ra4t1.families,
        bus.ra4t1.periph_base,
        @as(u64, bus.ra4t1.periph_base) + bus.ra4t1.periph_window_size,
        &ra4t1_fixed,
    );
    verifyBlocks(
        &ra4t1.flbiu_blocks,
        &.{},
        bus.ra4t1.flbiu_base,
        @as(u64, bus.ra4t1.flbiu_base) + bus.ra4t1.flbiu_window_size,
        &.{},
    );

    if (ra8.agt.count != 2) @compileError("RA8 AGT count must be 2");
    if (ra8.acmphs.count != 4) @compileError("RA8 ACMPHS count must be 4");
    if (ra8.i3c.count != 1) @compileError("RA8 I3C count must be 1");
    if (ra4t1.acmphs.count != 3) @compileError("RA4T1 ACMPHS count must be 3");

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
