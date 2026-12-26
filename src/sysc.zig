//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Derived R_SYSTEM (SYSC / clock / reset / write-protection) register
//! addresses for the RA8 family (`RA8D2`, `RA8P1`, `RA8E1`) and `RA4T1`
//! (`R01UH0999EJ0140` Ch. 8, Ch. 10, Ch. 11).

const bus = @import("bus.zig");
const device = @import("device.zig");

/// R_SYSTEM Secure base address (shared across RA8 and RA4T1).
pub const base: u32 = 0x4001_E000;
/// R_SYSTEM Non-Secure IDAU alias base address.
pub const ns_base: u32 = base + bus.idau_ns_alias_offset;
/// R_SYSTEM register aperture size (4 KiB).
pub const window_size: u32 = 0x1000;

/// RA8-family (`RA8D2`, `RA8P1`, `RA8E1`) register offsets within R_SYSTEM.
/// For `RA4T1`, use `ra4t1.offset` or `prcrOffsetFor` (`PRCR` is at `0x3FE`
/// on RA4T1 while `0x3FA` is `PRCRN`).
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

/// RA4T1 (`R01UH0999EJ0140`) R_SYSTEM register offsets and derived Secure
/// addresses. `PRCR` sits at `0x3FE` (`0x4001_E3FE`) while `0x3FA` is `PRCRN`.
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

/// Return the Secure `PRCR` register offset within `R_SYSTEM` for `id`.
/// RA8 parts use `0x3FA`; `RA4T1` uses `0x3FE` (`0x3FA` is `PRCRN` on RA4T1).
pub fn prcrOffsetFor(id: device.DeviceId) u16 {
    return switch (id) {
        .ra8d2, .ra8p1, .ra8e1 => offset.prcr,
        .ra4t1 => ra4t1.offset.prcr,
    };
}

/// Return the Secure `PRCR` register address for `id`.
pub fn prcrFor(id: device.DeviceId) u32 {
    return base + prcrOffsetFor(id);
}
