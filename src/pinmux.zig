//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical I/O Port (`R_PORTn`), Pin Function Select (`R_PFS.PmnPFS`),
//! Miscellaneous Port Control (`R_PMISC`: `PFENET`, `PWPR`, `PWPRS`, `PMSAR`),
//! and canonical 5-bit `PSEL` peripheral mux encodings across `RA8D2`, `RA8P1`,
//! `RA8E1`, and `RA4T1`.
//!
//! Key architectural differences captured by `forDevice(id)`:
//! - `RA8D2` / `RA8P1` (`R01UH1065EJ0130` Ch. 20): `PORT0` at `0x4040_0000`
//!   (15 ports `0..14`), `PFS` at `0x4040_0800`, `PMISC` at `0x4040_0D00`
//!   (`PWPR` `+0x00C`, `PWPRS` `+0x014`, `PMSAR[0..13]` `+0x030`).
//! - `RA8E1` (`R01UH1129EJ0110` Ch. 19): same `0x4040_0000`/`0x4040_0800`/
//!   `0x4040_0D00` bases, 10 implemented ports (`PORT0..PORT9`).
//! - `RA4T1` (`R01UH0999EJ0140` Ch. 18): `PORT0` at `0x4008_0000` (sparse
//!   ports `0..5, 8`), `PFS` at `0x4008_0800`, `PMISC` at `0x4008_0D00`
//!   (`PWPR` `+0x003`, `PWPRS` `+0x005`, `PMSAR` `+0x010`).

const bus = @import("bus.zig");
const device = @import("device.zig");

/// Byte stride between adjacent `R_PORTn` register blocks (`PORTn = port0_base + n * 0x20`).
pub const port_stride: u32 = 0x20;
/// Maximum pins per port (`0..15`).
pub const pins_per_port: u8 = 16;
/// Byte stride between adjacent 32-bit `PmnPFS` registers.
pub const pfs_pin_stride: u32 = 4;
/// Byte stride between adjacent ports within `R_PFS` (`16 * 4 = 0x40`).
pub const pfs_port_stride: u32 = @as(u32, pins_per_port) * pfs_pin_stride;

/// Shared `R_PORTn` register offsets (`PCNTR1..PCNTR4`, 32-bit words).
pub const port_reg = struct {
    pub const pcntr1: u16 = 0x00; // PODR[31:16] | PDR[15:0]
    pub const pcntr2: u16 = 0x04; // EIDR[31:16] | PIDR[15:0]
    pub const pcntr3: u16 = 0x08; // PORR[31:16] | POSR[15:0]
    pub const pcntr4: u16 = 0x0C; // EORR[31:16] | EOSR[15:0]
    pub const block_size: u32 = 0x10;
};

/// `PmnPFS` drive-strength encodings (`DSCR[11:10]`).
pub const Dscr = enum(u2) {
    low = 0,
    middle = 1,
    high_speed_high = 2,
    high = 3,

    /// Return the `DSCR` value shifted into `PmnPFS[11:10]`.
    pub fn bits(self: Dscr) u32 {
        return @as(u32, @backingInt(self)) << pfs.dscr_shift;
    }
};

/// `PmnPFS` 32-bit register bit positions, field masks, and glitch-free routing
/// helpers (HUM Ch. 20.2.4 / `R01UH1065EJ0130` & `R01UH0999EJ0140`).
pub const pfs = struct {
    pub const podr_bit: u5 = 0;
    pub const pidr_bit: u5 = 1;
    pub const pdr_bit: u5 = 2;
    pub const pcr_bit: u5 = 4;
    pub const pim_bit: u5 = 5;
    pub const ncodr_bit: u5 = 6;
    pub const pmos_bit: u5 = 7;
    pub const dscr_shift: u5 = 10;
    pub const eofr_shift: u5 = 12;
    pub const isel_bit: u5 = 14;
    pub const asel_bit: u5 = 15;
    pub const pmr_bit: u5 = 16;
    pub const psel_shift: u5 = 24;

    pub const podr_mask: u32 = @as(u32, 1) << podr_bit;
    pub const pidr_mask: u32 = @as(u32, 1) << pidr_bit;
    pub const pdr_mask: u32 = @as(u32, 1) << pdr_bit;
    pub const pcr_mask: u32 = @as(u32, 1) << pcr_bit;
    pub const pim_mask: u32 = @as(u32, 1) << pim_bit;
    pub const ncodr_mask: u32 = @as(u32, 1) << ncodr_bit;
    pub const pmos_mask: u32 = @as(u32, 1) << pmos_bit;
    pub const dscr_mask: u32 = @as(u32, 0x3) << dscr_shift;
    pub const eofr_mask: u32 = @as(u32, 0x3) << eofr_shift;
    pub const isel_mask: u32 = @as(u32, 1) << isel_bit;
    pub const asel_mask: u32 = @as(u32, 1) << asel_bit;
    pub const pmr_mask: u32 = @as(u32, 1) << pmr_bit;
    pub const psel_mask: u32 = @as(u32, 0x1F) << psel_shift;

    /// Encode a 5-bit peripheral function selector into `PmnPFS.PSEL[28:24]`.
    pub fn encodePsel(sel: u8) u32 {
        return (@as(u32, sel) << psel_shift) & psel_mask;
    }

    /// Extract the 5-bit `PSEL` value from a `PmnPFS` register word.
    pub fn decodePsel(reg_val: u32) u8 {
        return @intCast((reg_val & psel_mask) >> psel_shift);
    }

    /// Return the canonical three-step `PmnPFS` write sequence required by HUM
    /// §20.2.4 when switching a pin to peripheral function `sel` without
    /// glitching an active peripheral output:
    /// 1. Clear `PMR` (return pad to GPIO mode).
    /// 2. Write `PSEL` with `PMR = 0` (preserving `extra_flags` without `PMR`).
    /// 3. Set `PMR = 1` with `PSEL` and `extra_flags` in place.
    pub fn routeSteps(sel: u8, extra_flags: u32) [3]u32 {
        const clean_flags = extra_flags & ~(pmr_mask | psel_mask);
        const with_psel = encodePsel(sel) | clean_flags;
        return .{
            clean_flags,
            with_psel,
            with_psel | pmr_mask,
        };
    }
};

/// `R_PMISC.PWPR` / `PWPRS` write-protect register bits and two-step sequences.
pub const pwpr = struct {
    pub const pfswe_bit: u3 = 6;
    pub const b0wi_bit: u3 = 7;
    pub const pfswe_mask: u8 = @as(u8, 1) << pfswe_bit;
    pub const b0wi_mask: u8 = @as(u8, 1) << b0wi_bit;
    /// Two-step unlock sequence: clear `B0WI`, then set `PFSWE`.
    pub const unlock_seq = [2]u8{ 0x00, pfswe_mask };
    /// Two-step lock sequence: clear `PFSWE`, then set `B0WI`.
    pub const lock_seq = [2]u8{ 0x00, b0wi_mask };
};

/// Canonical 5-bit `PmnPFS.PSEL[28:24]` peripheral mux encodings aligned with
/// Renesas HUM Ch. 20 / FSP `ioport_peripheral_t` (`r_ioport.h` &
/// `ra8d2/bsp_override.h`).
pub const psel = struct {
    pub const io_debug: u8 = 0x00;
    pub const agt: u8 = 0x01;
    /// GPT external trigger (`GTETRGA/B`) / GPT group 0.
    pub const gpt_trig: u8 = 0x02;
    pub const gpt0: u8 = 0x02;
    /// GPT timer I/O (`GTIOCnA/B`) / GPT group 1.
    pub const gpt: u8 = 0x03;
    pub const gpt1: u8 = 0x03;
    /// SCI even channels (`SCI0/2/4/6/8`).
    pub const sci_even: u8 = 0x04;
    /// SCI odd channels (`SCI1/3/5/7/9`).
    pub const sci_odd: u8 = 0x05;
    pub const spi: u8 = 0x06;
    /// RIIC (`IIC0..2`) and `I3C0`.
    pub const iic: u8 = 0x07;
    pub const i3c: u8 = 0x07;
    pub const key: u8 = 0x08;
    pub const clkout_rtc: u8 = 0x09;
    pub const cac_ad: u8 = 0x0A;
    /// External bus / SDRAM (`SDRAMC`).
    pub const bus: u8 = 0x0B;
    pub const sdram: u8 = 0x0B;
    pub const acmphs: u8 = 0x0C;
    pub const ctsu: u8 = 0x0C;
    pub const lcdc: u8 = 0x0D;
    pub const ceu: u8 = 0x0F;
    pub const canfd: u8 = 0x10;
    pub const qspi: u8 = 0x11;
    pub const ssie: u8 = 0x12;
    pub const usbfs: u8 = 0x13;
    pub const usbhs: u8 = 0x14;
    pub const gpt2: u8 = 0x14;
    pub const sdhi: u8 = 0x15;
    pub const gpt3: u8 = 0x15;
    pub const ether_mii: u8 = 0x16;
    pub const gpt4: u8 = 0x16;
    pub const ether_rmii: u8 = 0x17;
    /// RA8D2/RA8P1 ESWM RGMII Ethernet (HUM §20.6 / FSP `ra8d2/bsp_override.h`).
    pub const ether_rgmii: u8 = 0x18;
    pub const pdc: u8 = 0x18;
    pub const glcdc: u8 = 0x19;
    pub const cac: u8 = 0x19;
    pub const trace: u8 = 0x1A;
    /// RA8D2/RA8P1 PDM-IF (`PDMCLKn`/`PDMDATn`) and GPT group 5.
    pub const pdm: u8 = 0x1B;
    pub const gpt5: u8 = 0x1B;
    /// Octal-SPI / xSPI (`OSPI0`/`OSPI1`).
    pub const ospi: u8 = 0x1C;
    pub const xspi: u8 = 0x1C;
    pub const cec: u8 = 0x1D;
    pub const ulpt: u8 = 0x1E;
    pub const mipi: u8 = 0x1F;
};

/// Packed `(port, pin)` identifier compatible with Renesas FSP
/// `BSP_IO_PORT_XX_PIN_YY` (`(port << 8) | pin`) and `ra8_hal` `Pin`.
pub const Pin = struct {
    port: u8,
    pin: u4,

    /// Pack into canonical 16-bit `(port << 8) | pin` form.
    pub fn pack(port: u8, pin: u4) u16 {
        return (@as(u16, port) << 8) | @as(u16, pin);
    }

    /// Encode this `Pin` as `(port << 8) | pin`.
    pub fn toRaw(self: Pin) u16 {
        return pack(self.port, self.pin);
    }

    /// Decode a packed 16-bit `(port << 8) | pin` value, returning `null` if
    /// the low byte exceeds `15`.
    pub fn fromRaw(raw: u16) ?Pin {
        const pin_raw: u8 = @truncate(raw);
        if (pin_raw >= pins_per_port) return null;
        return .{
            .port = @truncate(raw >> 8),
            .pin = @intCast(pin_raw),
        };
    }

    /// Flat index `port * 16 + pin` into `R_PFS`.
    pub fn flatIndex(self: Pin) u16 {
        return @as(u16, self.port) * pins_per_port + self.pin;
    }
};

/// Device-parameterized `R_PORT` / `R_PFS` / `R_PMISC` geometry.
pub const DevicePinmux = struct {
    port0_base: u32,
    port_stride: u32,
    pfs_base: u32,
    pmisc_base: u32,
    /// Non-Secure `PWPR` offset relative to `pmisc_base` (`0x00C` RA8; `0x003` RA4T1).
    pwpr_offset: u16,
    /// Secure `PWPRS` offset relative to `pmisc_base` (`0x014` RA8; `0x005` RA4T1).
    pwprs_offset: u16,
    /// `PMSAR[0]` offset relative to `pmisc_base` (`0x030` RA8; `0x010` RA4T1).
    pmsar_offset: u16,
    /// Number of addressable port slots (`0..port_count - 1`).
    port_count: u8,
    /// Number of hardware `PMSAR` registers (`BSP_FEATURE_BSP_NUM_PMSAR`).
    pmsar_count: u8,
    /// Bitmask of silicon-implemented ports (`bit N == 1` iff `PORTN` exists).
    implemented_port_mask: u16,

    /// True if `port` is implemented on this silicon.
    pub fn hasPort(self: DevicePinmux, port: u8) bool {
        if (port >= 16 or port >= self.port_count) return false;
        return (self.implemented_port_mask & (@as(u16, 1) << @intCast(port))) != 0;
    }

    /// True if `(port, pin)` addresses a valid pin slot on this silicon.
    pub fn isValidPin(self: DevicePinmux, port: u8, pin: u8) bool {
        return self.hasPort(port) and pin < pins_per_port;
    }

    /// Secure base address of `R_PORT<port>`, or `null` if `port` is absent.
    pub fn portBase(self: DevicePinmux, port: u8) ?u32 {
        if (!self.hasPort(port)) return null;
        const addr: u64 = @as(u64, self.port0_base) + @as(u64, port) * self.port_stride;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// Secure address of `P<port><pin>PFS`, or `null` if out of range.
    pub fn pfsAddr(self: DevicePinmux, port: u8, pin: u8) ?u32 {
        if (!self.isValidPin(port, pin)) return null;
        const flat: u64 = @as(u64, port) * pins_per_port + pin;
        const addr: u64 = @as(u64, self.pfs_base) + flat * pfs_pin_stride;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// Secure address of `R_PMISC.PWPR`.
    pub fn pwprAddr(self: DevicePinmux) u32 {
        return self.pmisc_base + self.pwpr_offset;
    }

    /// Secure address of `R_PMISC.PWPRS`.
    pub fn pwprsAddr(self: DevicePinmux) u32 {
        return self.pmisc_base + self.pwprs_offset;
    }

    /// Secure address of `R_PMISC.PMSAR[port]`, or `null` if `port >= pmsar_count`.
    pub fn pmsarAddr(self: DevicePinmux, port: u8) ?u32 {
        if (port >= self.pmsar_count) return null;
        const addr: u64 = @as(u64, self.pmisc_base) + self.pmsar_offset + @as(u64, port) * 4;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }
};

pub const ra8 = DevicePinmux{
    .port0_base = 0x4040_0000,
    .port_stride = port_stride,
    .pfs_base = 0x4040_0800,
    .pmisc_base = 0x4040_0D00,
    .pwpr_offset = 0x00C,
    .pwprs_offset = 0x014,
    .pmsar_offset = 0x030,
    .port_count = 15,
    .pmsar_count = 14,
    .implemented_port_mask = 0x7FFF, // PORT0..PORT14
};

pub const ra8e1 = DevicePinmux{
    .port0_base = 0x4040_0000,
    .port_stride = port_stride,
    .pfs_base = 0x4040_0800,
    .pmisc_base = 0x4040_0D00,
    .pwpr_offset = 0x00C,
    .pwprs_offset = 0x014,
    .pmsar_offset = 0x030,
    .port_count = 10,
    .pmsar_count = 10,
    .implemented_port_mask = 0x03FF, // PORT0..PORT9
};

pub const ra4t1 = DevicePinmux{
    .port0_base = 0x4008_0000,
    .port_stride = port_stride,
    .pfs_base = 0x4008_0800,
    .pmisc_base = 0x4008_0D00,
    .pwpr_offset = 0x003,
    .pwprs_offset = 0x005,
    .pmsar_offset = 0x010,
    .port_count = 9,
    .pmsar_count = 9,
    .implemented_port_mask = 0x013F, // PORT0..PORT5, PORT8
};

/// Return device-accurate `R_PORT` / `R_PFS` / `R_PMISC` geometry for `id`.
pub fn forDevice(id: device.DeviceId) DevicePinmux {
    return switch (id) {
        .ra8d2, .ra8p1 => ra8,
        .ra8e1 => ra8e1,
        .ra4t1 => ra4t1,
    };
}

comptime {
    for ([_]device.DeviceId{ .ra8d2, .ra8p1, .ra8e1, .ra4t1 }) |id| {
        const pm = forDevice(id);
        const b = bus.forDevice(id);
        if (pm.port0_base < b.periph_base) @compileError("pinmux port0_base below peripheral bus");
        if (pm.pfs_base <= pm.port0_base) @compileError("pinmux pfs_base must follow port window");
        if (pm.pmisc_base <= pm.pfs_base) @compileError("pinmux pmisc_base must follow pfs window");
        if (pm.pwprAddr() == pm.pwprsAddr()) @compileError("PWPR and PWPRS offsets must be distinct");
        if (!pm.hasPort(0)) @compileError("PORT0 must be implemented on every MCU");
    }
    const psel_decls = @typeInfo(psel).@"struct".decl_names;
    for (psel_decls) |name| {
        const val: u8 = @field(psel, name);
        if (val > 0x1F) @compileError("PSEL value exceeds 5-bit PmnPFS.PSEL field");
    }
}
