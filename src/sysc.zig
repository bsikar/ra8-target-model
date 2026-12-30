//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Derived R_SYSTEM (SYSC / clock / reset / write-protection) register
//! addresses for `RA8D2`/`RA8P1` (`R01UH1065EJ0130`), `RA8E1`
//! (`R01UH1129EJ0110`), and `RA4T1` (`R01UH0999EJ0140` Ch. 8, Ch. 10, Ch. 11).
//!
//! Top-level constants preserve the canonical dual-core RA8 (`RA8D2`/`RA8P1`)
//! Secure map. Call `forDevice(id)` for device-accurate register addresses and
//! Non-Secure aliases across all four MCUs:
//! - `RA8D2` / `RA8P1`: `PLLCCR` at `+0x0AC`, `VSCR` at `+0x014`, `PRCR_S` at
//!   `0x4001_E3FA` (`+0x3FA`), `PRCR_NS` at `0x5001_E3FE` (`ns_base + 0x3FE`).
//! - `RA8E1`: `PLLCCR` at `+0x028` (`0x4001_E028`), no `VSCR` (`vscr == null`),
//!   `PRCR_S` at `0x4001_E3FA`, `PRCR_NS` at `0x5001_E3FE`.
//! - `RA4T1`: no `0x5000_0000` NS alias (`ns_base == null`), `PRCR` at
//!   `0x4001_E3FE`, `PRCRN` at `0x4001_E3FA`, and shifted `PLLCCR` (`+0x028`),
//!   `RSTSR0` (`+0x410`), `SOSCCR` (`+0x480`), `LOCOCR` (`+0x490`).

const bus = @import("bus.zig");
const device = @import("device.zig");

/// R_SYSTEM Secure base address (shared across RA8 and RA4T1).
pub const base: u32 = 0x4001_E000;
/// R_SYSTEM Non-Secure IDAU alias base address (RA8 family only; absent on RA4T1).
pub const ns_base: u32 = base + bus.idau_ns_alias_offset;
/// R_SYSTEM register aperture size (4 KiB on RA8; see `forDevice(.ra4t1).window_size`).
pub const window_size: u32 = 0x1000;

/// Offset of `PRCR_NS` within the RA8 Non-Secure `R_SYSTEM` alias (`0x5001_E3FE`).
/// Note: unlike Secure `PRCR` (`+0x3FA`), `PRCR_NS` sits at `+0x3FE` on RA8
/// (including `RA8E1`, `R01UH1129EJ0110` Ch. 12).
pub const prcr_ns_offset: u16 = 0x3FE;
/// Derived Non-Secure `PRCR_NS` address on RA8 parts (`0x5001_E3FE`).
pub const prcr_ns: u32 = ns_base + prcr_ns_offset;

/// Dual-core RA8 (`RA8D2`, `RA8P1`) Secure register offsets within R_SYSTEM.
/// For `RA8E1` (where `PLLCCR` is at `+0x028` and `VSCR` is absent), use
/// `ra8e1.offset` or `forDevice(.ra8e1)`. For `RA4T1`, use `ra4t1.offset` or
/// `forDevice(.ra4t1)`.
pub const offset = struct {
    pub const vscr: u16 = 0x014;
    pub const sckdivcr: u16 = 0x020;
    pub const pllcr: u16 = 0x02A;
    pub const oscsf: u16 = 0x03C;
    pub const pllccr2: u16 = 0x04C;
    pub const scickdivcr: u16 = 0x054;
    pub const octackcr: u16 = 0x075;
    pub const moscwtcr: u16 = 0x0A2;
    pub const pllccr: u16 = 0x0AC;
    pub const rstsr1: u16 = 0x0C0;
    pub const prcr: u16 = 0x3FA;
    pub const lococr: u16 = 0x400;
    pub const rstsr0: u16 = 0xA40;
    pub const syrstmsk0: u16 = 0xAD0;
    pub const sosccr: u16 = 0xC00;
};

pub const vscr: u32 = base + offset.vscr;
pub const sckdivcr: u32 = base + offset.sckdivcr;
pub const pllcr: u32 = base + offset.pllcr;
pub const oscsf: u32 = base + offset.oscsf;
pub const pllccr2: u32 = base + offset.pllccr2;
pub const scickdivcr: u32 = base + offset.scickdivcr;
pub const octackcr: u32 = base + offset.octackcr;
pub const moscwtcr: u32 = base + offset.moscwtcr;
pub const pllccr: u32 = base + offset.pllccr;
pub const rstsr1: u32 = base + offset.rstsr1;
pub const prcr: u32 = base + offset.prcr;
pub const lococr: u32 = base + offset.lococr;
pub const rstsr0: u32 = base + offset.rstsr0;
pub const syrstmsk0: u32 = base + offset.syrstmsk0;
pub const sosccr: u32 = base + offset.sosccr;

/// RA8E1 (`R01UH1129EJ0110`) R_SYSTEM register offsets and derived Secure
/// addresses. Differs from 22nm dual-core RA8D2/RA8P1: `PLLCCR` sits at
/// `+0x028` (`0x4001_E028`) and `VSCR` is not implemented.
pub const ra8e1 = struct {
    pub const offset = struct {
        pub const sckdivcr: u16 = 0x020;
        pub const pllccr: u16 = 0x028;
        pub const pllcr: u16 = 0x02A;
        pub const oscsf: u16 = 0x03C;
        pub const pllccr2: u16 = 0x04C;
        pub const scickdivcr: u16 = 0x054;
        pub const octackcr: u16 = 0x075;
        pub const moscwtcr: u16 = 0x0A2;
        pub const rstsr1: u16 = 0x0C0;
        pub const prcr: u16 = 0x3FA;
        pub const lococr: u16 = 0x400;
        pub const rstsr0: u16 = 0xA40;
        pub const syrstmsk0: u16 = 0xAD0;
        pub const sosccr: u16 = 0xC00;
    };

    pub const sckdivcr: u32 = base + ra8e1.offset.sckdivcr;
    pub const pllccr: u32 = base + ra8e1.offset.pllccr;
    pub const pllcr: u32 = base + ra8e1.offset.pllcr;
    pub const oscsf: u32 = base + ra8e1.offset.oscsf;
    pub const pllccr2: u32 = base + ra8e1.offset.pllccr2;
    pub const scickdivcr: u32 = base + ra8e1.offset.scickdivcr;
    pub const octackcr: u32 = base + ra8e1.offset.octackcr;
    pub const moscwtcr: u32 = base + ra8e1.offset.moscwtcr;
    pub const rstsr1: u32 = base + ra8e1.offset.rstsr1;
    pub const prcr: u32 = base + ra8e1.offset.prcr;
    pub const lococr: u32 = base + ra8e1.offset.lococr;
    pub const rstsr0: u32 = base + ra8e1.offset.rstsr0;
    pub const syrstmsk0: u32 = base + ra8e1.offset.syrstmsk0;
    pub const sosccr: u32 = base + ra8e1.offset.sosccr;
};

/// RA4T1 (`R01UH0999EJ0140`) R_SYSTEM register offsets and derived Secure
/// addresses. `PRCR` sits at `0x3FE` (`0x4001_E3FE`) while `0x3FA` is `PRCRN`.
/// RA4T1 has no `0x5000_0000` Non-Secure alias window.
pub const ra4t1 = struct {
    pub const offset = struct {
        pub const sckdivcr: u16 = 0x020;
        pub const pllccr: u16 = 0x028;
        pub const pllcr: u16 = 0x02A;
        pub const oscsf: u16 = 0x03C;
        pub const rstsr1: u16 = 0x0C0;
        pub const prcrn: u16 = 0x3FA;
        pub const prcr: u16 = 0x3FE;
        pub const rstsr0: u16 = 0x410;
        pub const sosccr: u16 = 0x480;
        pub const lococr: u16 = 0x490;
    };

    pub const sckdivcr: u32 = base + ra4t1.offset.sckdivcr;
    pub const pllccr: u32 = base + ra4t1.offset.pllccr;
    pub const pllcr: u32 = base + ra4t1.offset.pllcr;
    pub const oscsf: u32 = base + ra4t1.offset.oscsf;
    pub const rstsr1: u32 = base + ra4t1.offset.rstsr1;
    pub const prcrn: u32 = base + ra4t1.offset.prcrn;
    pub const prcr: u32 = base + ra4t1.offset.prcr;
    pub const rstsr0: u32 = base + ra4t1.offset.rstsr0;
    pub const sosccr: u32 = base + ra4t1.offset.sosccr;
    pub const lococr: u32 = base + ra4t1.offset.lococr;
};

/// Device-parameterized `R_SYSTEM` register address map.
pub const DeviceSysc = struct {
    base: u32,
    /// Non-Secure `R_SYSTEM` alias base (`0x5001_E000` on RA8; `null` on RA4T1).
    ns_base: ?u32,
    window_size: u32,

    sckdivcr: u32,
    pllccr: u32,
    pllcr: u32,
    oscsf: u32,
    rstsr1: u32,
    /// Secure write-protection register (`0x4001_E3FA` on RA8; `0x4001_E3FE` on RA4T1).
    prcr: u32,
    /// Non-Secure `PRCR_NS` register address (`0x5001_E3FE` on RA8 including RA8E1;
    /// `null` on RA4T1 which has no `0x5000_0000` alias — see `prcrn`).
    prcr_ns: ?u32,
    /// RA4T1 flat-space Non-Secure `PRCRN` register (`0x4001_E3FA` on RA4T1; `null` on RA8).
    prcrn: ?u32,
    lococr: u32,
    rstsr0: u32,
    sosccr: u32,

    // RA8-specific optional registers (`null` when absent on the device).
    vscr: ?u32 = null,
    pllccr2: ?u32 = null,
    scickdivcr: ?u32 = null,
    octackcr: ?u32 = null,
    moscwtcr: ?u32 = null,
    syrstmsk0: ?u32 = null,
};

const ra8_device_sysc = DeviceSysc{
    .base = base,
    .ns_base = ns_base,
    .window_size = window_size,
    .sckdivcr = sckdivcr,
    .pllccr = pllccr,
    .pllcr = pllcr,
    .oscsf = oscsf,
    .rstsr1 = rstsr1,
    .prcr = prcr,
    .prcr_ns = prcr_ns,
    .prcrn = null,
    .lococr = lococr,
    .rstsr0 = rstsr0,
    .sosccr = sosccr,
    .vscr = vscr,
    .pllccr2 = pllccr2,
    .scickdivcr = scickdivcr,
    .octackcr = octackcr,
    .moscwtcr = moscwtcr,
    .syrstmsk0 = syrstmsk0,
};

const ra8e1_device_sysc = DeviceSysc{
    .base = base,
    .ns_base = ns_base,
    .window_size = window_size,
    .sckdivcr = ra8e1.sckdivcr,
    .pllccr = ra8e1.pllccr,
    .pllcr = ra8e1.pllcr,
    .oscsf = ra8e1.oscsf,
    .rstsr1 = ra8e1.rstsr1,
    .prcr = ra8e1.prcr,
    .prcr_ns = prcr_ns,
    .prcrn = null,
    .lococr = ra8e1.lococr,
    .rstsr0 = ra8e1.rstsr0,
    .sosccr = ra8e1.sosccr,
    .vscr = null,
    .pllccr2 = ra8e1.pllccr2,
    .scickdivcr = ra8e1.scickdivcr,
    .octackcr = ra8e1.octackcr,
    .moscwtcr = ra8e1.moscwtcr,
    .syrstmsk0 = ra8e1.syrstmsk0,
};

const ra4t1_device_sysc = DeviceSysc{
    .base = base,
    .ns_base = null,
    .window_size = 0x500,
    .sckdivcr = ra4t1.sckdivcr,
    .pllccr = ra4t1.pllccr,
    .pllcr = ra4t1.pllcr,
    .oscsf = ra4t1.oscsf,
    .rstsr1 = ra4t1.rstsr1,
    .prcr = ra4t1.prcr,
    .prcr_ns = null,
    .prcrn = ra4t1.prcrn,
    .lococr = ra4t1.lococr,
    .rstsr0 = ra4t1.rstsr0,
    .sosccr = ra4t1.sosccr,
};

/// Return the device-accurate `R_SYSTEM` register map for `id`.
pub fn forDevice(id: device.DeviceId) DeviceSysc {
    return switch (id) {
        .ra8d2, .ra8p1 => ra8_device_sysc,
        .ra8e1 => ra8e1_device_sysc,
        .ra4t1 => ra4t1_device_sysc,
    };
}

/// Return the Secure `PRCR` register offset within `R_SYSTEM` for `id`.
/// RA8 parts use `0x3FA`; `RA4T1` uses `0x3FE` (`0x3FA` is `PRCRN` on RA4T1).
pub fn prcrOffsetFor(id: device.DeviceId) u16 {
    return switch (id) {
        .ra8d2, .ra8p1 => offset.prcr,
        .ra8e1 => ra8e1.offset.prcr,
        .ra4t1 => ra4t1.offset.prcr,
    };
}

/// Return the Secure `PRCR` register address for `id`.
pub fn prcrFor(id: device.DeviceId) u32 {
    return base + prcrOffsetFor(id);
}

/// Return the Non-Secure `PRCR_NS` register address for `id` (`0x5001_E3FE` on
/// RA8 parts including `RA8E1`), or `null` on `RA4T1` (which has no `0x5000_0000`
/// Non-Secure alias; use `ra4t1.prcrn` at `0x4001_E3FA`).
pub fn prcrNsFor(id: device.DeviceId) ?u32 {
    return forDevice(id).prcr_ns;
}
