//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Derived R_SYSTEM (SYSC / clock-tree / PLL1 & PLL2 / domain clock dividers /
//! LPM / LVD / reset / write-protection) register offsets and addresses for
//! `RA8D2`/`RA8P1` (`R01UH1065EJ0130`), `RA8E1` (`R01UH1129EJ0110`), and
//! `RA4T1` (`R01UH0999EJ0140` Ch. 8, Ch. 10, Ch. 11).
//!
//! Top-level constants preserve the canonical dual-core RA8 (`RA8D2`/`RA8P1`)
//! Secure map. Call `forDevice(id)` for device-accurate register addresses and
//! Non-Secure aliases across all four MCUs:
//! - `RA8D2` / `RA8P1`: `PLLCCR` at `+0x0AC`, `PLL2CCR` at `+0x0C8`, `VSCR` at
//!   `+0x014`, `PRCR_S` at `0x4001_E3FA` (`+0x3FA`), `PRCR_NS` at `0x5001_E3FE`
//!   (`ns_base + 0x3FE`). `PDCTRNPU` (`+0x114`) is populated on `RA8P1` only.
//! - `RA8E1`: `PLLCCR` at `+0x028` (`0x4001_E028`), `PLL2CCR` at `+0x048`
//!   (`0x4001_E048`), no `VSCR` (`vscr == null`), `PRCR_S` at `0x4001_E3FA`,
//!   `PRCR_NS` at `0x5001_E3FE`.
//! - `RA4T1`: no `0x5000_0000` NS alias (`ns_base == null`), `PRCR` at
//!   `0x4001_E3FE`, `PRCRN` at `0x4001_E3FA`, and shifted `PLLCCR` (`+0x028`),
//!   `DPSBYCR` (`+0x400`), `RSTSR0` (`+0x410`), `SOSCCR` (`+0x480`),
//!   `LOCOCR` (`+0x490`).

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

/// `SCKDIVCR` (`+0x020`) 4-bit system clock divider field shifts.
pub const sckdivcr_shift = struct {
    pub const pckd: u5 = 0;
    pub const pckc: u5 = 4;
    pub const pckb: u5 = 8;
    pub const pcka: u5 = 12;
    pub const bck: u5 = 16;
    pub const pcke: u5 = 20;
    pub const ick: u5 = 24;
    pub const fck: u5 = 28;
};

/// `SCKDIVCR2` (`+0x024`) 4-bit core/NPU/MRAM clock divider field shifts (RA8).
pub const sckdivcr2_shift = struct {
    pub const cpuclk0: u5 = 0;
    pub const cpuclk1: u5 = 4;
    pub const npuclk: u5 = 8;
    pub const mriclk: u5 = 12;
};

/// `SCKSCR.CKSEL[2:0]` (`+0x026`) system clock source selectors.
pub const cksel = struct {
    pub const hoco: u8 = 0;
    pub const moco: u8 = 1;
    pub const loco: u8 = 2;
    pub const main: u8 = 3;
    pub const subclk: u8 = 4;
    pub const pll1: u8 = 5;
    pub const pll2: u8 = 6;
};

/// `OSCSF` (`+0x03C`) oscillator stabilization flag bit positions.
pub const oscsf_bit = struct {
    pub const hocosf: u3 = 0;
    pub const moscsf: u3 = 3;
    pub const pll1sf: u3 = 5;
    pub const pll2sf: u3 = 6;
};

/// `PRCR` key and write-enable group bitmasks.
pub const prcr_bits = struct {
    pub const key: u16 = 0xA500;
    pub const prc0_cgc: u16 = 1 << 0;
    pub const prc1_lpm: u16 = 1 << 1;
    pub const prc3_lvd: u16 = 1 << 3;
    pub const prc4_sar: u16 = 1 << 4;
    pub const prc5_rst: u16 = 1 << 5;
};

/// Dual-core RA8 (`RA8D2`, `RA8P1`) Secure register offsets within R_SYSTEM
/// (verified against Renesas `R7KA8D2KF_core0.h` / `R7KA8P1KF_core0.h`).
/// For `RA8E1` (where `PLLCCR` is at `+0x028`, `PLL2CCR` at `+0x048`, and `VSCR`
/// is absent), use `ra8e1.offset` or `forDevice(.ra8e1)`. For `RA4T1`, use
/// `ra4t1.offset` or `forDevice(.ra4t1)`.
pub const offset = struct {
    // Low-power mode & voltage scaling
    pub const sbycr: u16 = 0x00C;
    pub const sscr2: u16 = 0x00E;
    pub const vscr: u16 = 0x014;
    // System clock dividers, source, oscillators & PLL1/PLL2
    pub const sckdivcr: u16 = 0x020;
    pub const sckdivcr2: u16 = 0x024;
    pub const sckscr: u16 = 0x026;
    pub const pllcr: u16 = 0x02A;
    pub const bckcr: u16 = 0x030;
    pub const mosccr: u16 = 0x032;
    pub const hococr: u16 = 0x036;
    pub const mococr: u16 = 0x038;
    pub const oscsf: u16 = 0x03C;
    pub const ckocr: u16 = 0x03E;
    pub const trckcr: u16 = 0x03F;
    pub const pll2cr: u16 = 0x04A;
    pub const pllccr2: u16 = 0x04C;
    pub const pll2ccr2: u16 = 0x04E;
    // Peripheral domain clock dividers and selectors
    pub const ebckocr: u16 = 0x052;
    pub const sdckocr: u16 = 0x053;
    pub const scickdivcr: u16 = 0x054;
    pub const scickcr: u16 = 0x055;
    pub const spickdivcr: u16 = 0x056;
    pub const spickcr: u16 = 0x057;
    pub const adcckdivcr: u16 = 0x05A;
    pub const adcckcr: u16 = 0x05B;
    pub const gptckdivcr: u16 = 0x05C;
    pub const gptckcr: u16 = 0x05D;
    pub const lcdckdivcr: u16 = 0x05E;
    pub const lcdckcr: u16 = 0x05F;
    pub const usbckdivcr: u16 = 0x06C;
    pub const octackdivcr: u16 = 0x06D;
    pub const canfdckdivcr: u16 = 0x06E;
    pub const usb60ckdivcr: u16 = 0x06F;
    pub const i3cckdivcr: u16 = 0x070;
    pub const usbckcr: u16 = 0x074;
    pub const octackcr: u16 = 0x075;
    pub const canfdckcr: u16 = 0x076;
    pub const usb60ckcr: u16 = 0x077;
    pub const i3cckcr: u16 = 0x078;
    // Power control, oscillator waits, PLL1/PLL2 multipliers & Ethernet clocks
    pub const opccr: u16 = 0x0A0;
    pub const moscwtcr: u16 = 0x0A2;
    pub const hocowtcr: u16 = 0x0A5;
    pub const sopccr: u16 = 0x0AA;
    pub const pllccr: u16 = 0x0AC;
    pub const rstsr1: u16 = 0x0C0;
    pub const pll2ccr: u16 = 0x0C8;
    pub const eswckdivcr: u16 = 0x0D5;
    pub const eswpckdivcr: u16 = 0x0D6;
    pub const eswckcr: u16 = 0x0DB;
    pub const eswpckcr: u16 = 0x0DC;
    // LVD1/2 status & power domain controls
    pub const lvd1cr1: u16 = 0x0E0;
    pub const lvd1sr: u16 = 0x0E1;
    pub const lvd2cr1: u16 = 0x0E2;
    pub const lvd2sr: u16 = 0x0E3;
    pub const cpudscr: u16 = 0x100;
    pub const pdctrgd: u16 = 0x110;
    pub const pdctrnpu: u16 = 0x114;
    pub const pdctreswm: u16 = 0x118;
    // Write-protection, LOCO, deep standby, reset & sub-clock
    pub const prcr: u16 = 0x3FA;
    pub const lococr: u16 = 0x400;
    pub const dpsbycr: u16 = 0xA00;
    pub const rstsr0: u16 = 0xA40;
    pub const rstsr2: u16 = 0xA44;
    pub const lpscr: u16 = 0xA90;
    pub const sscr1: u16 = 0xA98;
    pub const syrstmsk0: u16 = 0xAD0;
    pub const syrstmsk1: u16 = 0xAD4;
    pub const syrstmsk2: u16 = 0xAD8;
    pub const ldoscr: u16 = 0xB00;
    pub const pll1ldocr: u16 = 0xB04;
    pub const pll2ldocr: u16 = 0xB08;
    pub const hocoldocr: u16 = 0xB0C;
    pub const sosccr: u16 = 0xC00;
    pub const somcr: u16 = 0xC01;
};

pub const sbycr: u32 = base + offset.sbycr;
pub const sscr2: u32 = base + offset.sscr2;
pub const vscr: u32 = base + offset.vscr;
pub const sckdivcr: u32 = base + offset.sckdivcr;
pub const sckdivcr2: u32 = base + offset.sckdivcr2;
pub const sckscr: u32 = base + offset.sckscr;
pub const pllcr: u32 = base + offset.pllcr;
pub const bckcr: u32 = base + offset.bckcr;
pub const mosccr: u32 = base + offset.mosccr;
pub const hococr: u32 = base + offset.hococr;
pub const mococr: u32 = base + offset.mococr;
pub const oscsf: u32 = base + offset.oscsf;
pub const ckocr: u32 = base + offset.ckocr;
pub const trckcr: u32 = base + offset.trckcr;
pub const pll2cr: u32 = base + offset.pll2cr;
pub const pllccr2: u32 = base + offset.pllccr2;
pub const pll2ccr2: u32 = base + offset.pll2ccr2;
pub const ebckocr: u32 = base + offset.ebckocr;
pub const sdckocr: u32 = base + offset.sdckocr;
pub const scickdivcr: u32 = base + offset.scickdivcr;
pub const scickcr: u32 = base + offset.scickcr;
pub const spickdivcr: u32 = base + offset.spickdivcr;
pub const spickcr: u32 = base + offset.spickcr;
pub const adcckdivcr: u32 = base + offset.adcckdivcr;
pub const adcckcr: u32 = base + offset.adcckcr;
pub const gptckdivcr: u32 = base + offset.gptckdivcr;
pub const gptckcr: u32 = base + offset.gptckcr;
pub const lcdckdivcr: u32 = base + offset.lcdckdivcr;
pub const lcdckcr: u32 = base + offset.lcdckcr;
pub const usbckdivcr: u32 = base + offset.usbckdivcr;
pub const octackdivcr: u32 = base + offset.octackdivcr;
pub const canfdckdivcr: u32 = base + offset.canfdckdivcr;
pub const usb60ckdivcr: u32 = base + offset.usb60ckdivcr;
pub const i3cckdivcr: u32 = base + offset.i3cckdivcr;
pub const usbckcr: u32 = base + offset.usbckcr;
pub const octackcr: u32 = base + offset.octackcr;
pub const canfdckcr: u32 = base + offset.canfdckcr;
pub const usb60ckcr: u32 = base + offset.usb60ckcr;
pub const i3cckcr: u32 = base + offset.i3cckcr;
pub const opccr: u32 = base + offset.opccr;
pub const moscwtcr: u32 = base + offset.moscwtcr;
pub const hocowtcr: u32 = base + offset.hocowtcr;
pub const sopccr: u32 = base + offset.sopccr;
pub const pllccr: u32 = base + offset.pllccr;
pub const rstsr1: u32 = base + offset.rstsr1;
pub const pll2ccr: u32 = base + offset.pll2ccr;
pub const eswckdivcr: u32 = base + offset.eswckdivcr;
pub const eswpckdivcr: u32 = base + offset.eswpckdivcr;
pub const eswckcr: u32 = base + offset.eswckcr;
pub const eswpckcr: u32 = base + offset.eswpckcr;
pub const lvd1cr1: u32 = base + offset.lvd1cr1;
pub const lvd1sr: u32 = base + offset.lvd1sr;
pub const lvd2cr1: u32 = base + offset.lvd2cr1;
pub const lvd2sr: u32 = base + offset.lvd2sr;
pub const cpudscr: u32 = base + offset.cpudscr;
pub const pdctrgd: u32 = base + offset.pdctrgd;
pub const pdctrnpu: u32 = base + offset.pdctrnpu;
pub const pdctreswm: u32 = base + offset.pdctreswm;
pub const prcr: u32 = base + offset.prcr;
pub const lococr: u32 = base + offset.lococr;
pub const dpsbycr: u32 = base + offset.dpsbycr;
pub const rstsr0: u32 = base + offset.rstsr0;
pub const rstsr2: u32 = base + offset.rstsr2;
pub const lpscr: u32 = base + offset.lpscr;
pub const sscr1: u32 = base + offset.sscr1;
pub const syrstmsk0: u32 = base + offset.syrstmsk0;
pub const syrstmsk1: u32 = base + offset.syrstmsk1;
pub const syrstmsk2: u32 = base + offset.syrstmsk2;
pub const ldoscr: u32 = base + offset.ldoscr;
pub const pll1ldocr: u32 = base + offset.pll1ldocr;
pub const pll2ldocr: u32 = base + offset.pll2ldocr;
pub const hocoldocr: u32 = base + offset.hocoldocr;
pub const sosccr: u32 = base + offset.sosccr;
pub const somcr: u32 = base + offset.somcr;

/// RA8E1 (`R01UH1129EJ0110` / `R7FA8E1AF.h`) R_SYSTEM register offsets and
/// derived Secure addresses. Differs from 22nm dual-core RA8D2/RA8P1: `PLLCCR`
/// sits at `+0x028` (`0x4001_E028`), `PLL2CCR` sits at `+0x048`, and `VSCR`
/// is not implemented.
pub const ra8e1 = struct {
    pub const offset = struct {
        pub const sbycr: u16 = 0x00C;
        pub const sscr2: u16 = 0x00E;
        pub const sckdivcr: u16 = 0x020;
        pub const sckdivcr2: u16 = 0x024;
        pub const sckscr: u16 = 0x026;
        pub const pllccr: u16 = 0x028;
        pub const pllcr: u16 = 0x02A;
        pub const bckcr: u16 = 0x030;
        pub const mosccr: u16 = 0x032;
        pub const hococr: u16 = 0x036;
        pub const mococr: u16 = 0x038;
        pub const oscsf: u16 = 0x03C;
        pub const ckocr: u16 = 0x03E;
        pub const trckcr: u16 = 0x03F;
        pub const pll2ccr: u16 = 0x048;
        pub const pll2cr: u16 = 0x04A;
        pub const pllccr2: u16 = 0x04C;
        pub const pll2ccr2: u16 = 0x04E;
        pub const ebckocr: u16 = 0x052;
        pub const sdckocr: u16 = 0x053;
        pub const scickdivcr: u16 = 0x054;
        pub const scickcr: u16 = 0x055;
        pub const spickdivcr: u16 = 0x056;
        pub const spickcr: u16 = 0x057;
        pub const adcckdivcr: u16 = 0x05A;
        pub const adcckcr: u16 = 0x05B;
        pub const gptckdivcr: u16 = 0x05C;
        pub const gptckcr: u16 = 0x05D;
        pub const usbckdivcr: u16 = 0x06C;
        pub const octackdivcr: u16 = 0x06D;
        pub const canfdckdivcr: u16 = 0x06E;
        pub const usbckcr: u16 = 0x074;
        pub const octackcr: u16 = 0x075;
        pub const canfdckcr: u16 = 0x076;
        pub const opccr: u16 = 0x0A0;
        pub const moscwtcr: u16 = 0x0A2;
        pub const hocowtcr: u16 = 0x0A5;
        pub const sopccr: u16 = 0x0AA;
        pub const rstsr1: u16 = 0x0C0;
        pub const lvd1cr1: u16 = 0x0E0;
        pub const lvd1sr: u16 = 0x0E1;
        pub const lvd2cr1: u16 = 0x0E2;
        pub const lvd2sr: u16 = 0x0E3;
        pub const prcr: u16 = 0x3FA;
        pub const lococr: u16 = 0x400;
        pub const dpsbycr: u16 = 0xA00;
        pub const rstsr0: u16 = 0xA40;
        pub const rstsr2: u16 = 0xA44;
        pub const lpscr: u16 = 0xA90;
        pub const sscr1: u16 = 0xA98;
        pub const syrstmsk0: u16 = 0xAD0;
        pub const syrstmsk1: u16 = 0xAD4;
        pub const syrstmsk2: u16 = 0xAD8;
        pub const pll1ldocr: u16 = 0xB04;
        pub const pll2ldocr: u16 = 0xB08;
        pub const hocoldocr: u16 = 0xB0C;
        pub const sosccr: u16 = 0xC00;
        pub const somcr: u16 = 0xC01;
    };

    pub const sbycr: u32 = base + ra8e1.offset.sbycr;
    pub const sscr2: u32 = base + ra8e1.offset.sscr2;
    pub const sckdivcr: u32 = base + ra8e1.offset.sckdivcr;
    pub const sckdivcr2: u32 = base + ra8e1.offset.sckdivcr2;
    pub const sckscr: u32 = base + ra8e1.offset.sckscr;
    pub const pllccr: u32 = base + ra8e1.offset.pllccr;
    pub const pllcr: u32 = base + ra8e1.offset.pllcr;
    pub const bckcr: u32 = base + ra8e1.offset.bckcr;
    pub const mosccr: u32 = base + ra8e1.offset.mosccr;
    pub const hococr: u32 = base + ra8e1.offset.hococr;
    pub const mococr: u32 = base + ra8e1.offset.mococr;
    pub const oscsf: u32 = base + ra8e1.offset.oscsf;
    pub const ckocr: u32 = base + ra8e1.offset.ckocr;
    pub const trckcr: u32 = base + ra8e1.offset.trckcr;
    pub const pll2ccr: u32 = base + ra8e1.offset.pll2ccr;
    pub const pll2cr: u32 = base + ra8e1.offset.pll2cr;
    pub const pllccr2: u32 = base + ra8e1.offset.pllccr2;
    pub const pll2ccr2: u32 = base + ra8e1.offset.pll2ccr2;
    pub const ebckocr: u32 = base + ra8e1.offset.ebckocr;
    pub const sdckocr: u32 = base + ra8e1.offset.sdckocr;
    pub const scickdivcr: u32 = base + ra8e1.offset.scickdivcr;
    pub const scickcr: u32 = base + ra8e1.offset.scickcr;
    pub const spickdivcr: u32 = base + ra8e1.offset.spickdivcr;
    pub const spickcr: u32 = base + ra8e1.offset.spickcr;
    pub const adcckdivcr: u32 = base + ra8e1.offset.adcckdivcr;
    pub const adcckcr: u32 = base + ra8e1.offset.adcckcr;
    pub const gptckdivcr: u32 = base + ra8e1.offset.gptckdivcr;
    pub const gptckcr: u32 = base + ra8e1.offset.gptckcr;
    pub const usbckdivcr: u32 = base + ra8e1.offset.usbckdivcr;
    pub const octackdivcr: u32 = base + ra8e1.offset.octackdivcr;
    pub const canfdckdivcr: u32 = base + ra8e1.offset.canfdckdivcr;
    pub const usbckcr: u32 = base + ra8e1.offset.usbckcr;
    pub const octackcr: u32 = base + ra8e1.offset.octackcr;
    pub const canfdckcr: u32 = base + ra8e1.offset.canfdckcr;
    pub const opccr: u32 = base + ra8e1.offset.opccr;
    pub const moscwtcr: u32 = base + ra8e1.offset.moscwtcr;
    pub const hocowtcr: u32 = base + ra8e1.offset.hocowtcr;
    pub const sopccr: u32 = base + ra8e1.offset.sopccr;
    pub const rstsr1: u32 = base + ra8e1.offset.rstsr1;
    pub const lvd1cr1: u32 = base + ra8e1.offset.lvd1cr1;
    pub const lvd1sr: u32 = base + ra8e1.offset.lvd1sr;
    pub const lvd2cr1: u32 = base + ra8e1.offset.lvd2cr1;
    pub const lvd2sr: u32 = base + ra8e1.offset.lvd2sr;
    pub const prcr: u32 = base + ra8e1.offset.prcr;
    pub const lococr: u32 = base + ra8e1.offset.lococr;
    pub const dpsbycr: u32 = base + ra8e1.offset.dpsbycr;
    pub const rstsr0: u32 = base + ra8e1.offset.rstsr0;
    pub const rstsr2: u32 = base + ra8e1.offset.rstsr2;
    pub const lpscr: u32 = base + ra8e1.offset.lpscr;
    pub const sscr1: u32 = base + ra8e1.offset.sscr1;
    pub const syrstmsk0: u32 = base + ra8e1.offset.syrstmsk0;
    pub const syrstmsk1: u32 = base + ra8e1.offset.syrstmsk1;
    pub const syrstmsk2: u32 = base + ra8e1.offset.syrstmsk2;
    pub const pll1ldocr: u32 = base + ra8e1.offset.pll1ldocr;
    pub const pll2ldocr: u32 = base + ra8e1.offset.pll2ldocr;
    pub const hocoldocr: u32 = base + ra8e1.offset.hocoldocr;
    pub const sosccr: u32 = base + ra8e1.offset.sosccr;
    pub const somcr: u32 = base + ra8e1.offset.somcr;
};

/// RA4T1 (`R01UH0999EJ0140` / `R7FA4T1BB.h`) R_SYSTEM register offsets and
/// derived Secure addresses. `PRCR` sits at `0x3FE` (`0x4001_E3FE`) while
/// `0x3FA` is `PRCRN`. RA4T1 has no `0x5000_0000` Non-Secure alias window.
pub const ra4t1 = struct {
    pub const offset = struct {
        pub const sbycr: u16 = 0x00C;
        pub const sckdivcr: u16 = 0x020;
        pub const sckscr: u16 = 0x026;
        pub const pllccr: u16 = 0x028;
        pub const pllcr: u16 = 0x02A;
        pub const bckcr: u16 = 0x030;
        pub const mosccr: u16 = 0x032;
        pub const hococr: u16 = 0x036;
        pub const hococr2: u16 = 0x037;
        pub const mococr: u16 = 0x038;
        pub const oscsf: u16 = 0x03C;
        pub const ckocr: u16 = 0x03E;
        pub const trckcr: u16 = 0x03F;
        pub const mocoutcr: u16 = 0x061;
        pub const hocoutcr: u16 = 0x062;
        pub const canfdckdivcr: u16 = 0x06E;
        pub const i3cckdivcr: u16 = 0x071;
        pub const canfdckcr: u16 = 0x076;
        pub const i3cckcr: u16 = 0x079;
        pub const opccr: u16 = 0x0A0;
        pub const moscwtcr: u16 = 0x0A2;
        pub const hocowtcr: u16 = 0x0A5;
        pub const sopccr: u16 = 0x0AA;
        pub const rstsr1: u16 = 0x0C0;
        pub const lvd1cr1: u16 = 0x0E0;
        pub const lvd1sr: u16 = 0x0E1;
        pub const lvd2cr1: u16 = 0x0E2;
        pub const lvd2sr: u16 = 0x0E3;
        pub const lvdsar: u16 = 0x3CC;
        pub const prcrn: u16 = 0x3FA;
        pub const prcr: u16 = 0x3FE;
        pub const dpsbycr: u16 = 0x400;
        pub const rstsr0: u16 = 0x410;
        pub const rstsr2: u16 = 0x411;
        pub const momcr: u16 = 0x413;
        pub const lvd1cmpcr: u16 = 0x417;
        pub const lvd2cmpcr: u16 = 0x418;
        pub const lvd1cr0: u16 = 0x41A;
        pub const lvd2cr0: u16 = 0x41B;
        pub const sosccr: u16 = 0x480;
        pub const somcr: u16 = 0x481;
        pub const lococr: u16 = 0x490;
        pub const locoutcr: u16 = 0x492;
    };

    pub const sbycr: u32 = base + ra4t1.offset.sbycr;
    pub const sckdivcr: u32 = base + ra4t1.offset.sckdivcr;
    pub const sckscr: u32 = base + ra4t1.offset.sckscr;
    pub const pllccr: u32 = base + ra4t1.offset.pllccr;
    pub const pllcr: u32 = base + ra4t1.offset.pllcr;
    pub const bckcr: u32 = base + ra4t1.offset.bckcr;
    pub const mosccr: u32 = base + ra4t1.offset.mosccr;
    pub const hococr: u32 = base + ra4t1.offset.hococr;
    pub const hococr2: u32 = base + ra4t1.offset.hococr2;
    pub const mococr: u32 = base + ra4t1.offset.mococr;
    pub const oscsf: u32 = base + ra4t1.offset.oscsf;
    pub const ckocr: u32 = base + ra4t1.offset.ckocr;
    pub const trckcr: u32 = base + ra4t1.offset.trckcr;
    pub const mocoutcr: u32 = base + ra4t1.offset.mocoutcr;
    pub const hocoutcr: u32 = base + ra4t1.offset.hocoutcr;
    pub const canfdckdivcr: u32 = base + ra4t1.offset.canfdckdivcr;
    pub const i3cckdivcr: u32 = base + ra4t1.offset.i3cckdivcr;
    pub const canfdckcr: u32 = base + ra4t1.offset.canfdckcr;
    pub const i3cckcr: u32 = base + ra4t1.offset.i3cckcr;
    pub const opccr: u32 = base + ra4t1.offset.opccr;
    pub const moscwtcr: u32 = base + ra4t1.offset.moscwtcr;
    pub const hocowtcr: u32 = base + ra4t1.offset.hocowtcr;
    pub const sopccr: u32 = base + ra4t1.offset.sopccr;
    pub const rstsr1: u32 = base + ra4t1.offset.rstsr1;
    pub const lvd1cr1: u32 = base + ra4t1.offset.lvd1cr1;
    pub const lvd1sr: u32 = base + ra4t1.offset.lvd1sr;
    pub const lvd2cr1: u32 = base + ra4t1.offset.lvd2cr1;
    pub const lvd2sr: u32 = base + ra4t1.offset.lvd2sr;
    pub const lvdsar: u32 = base + ra4t1.offset.lvdsar;
    pub const prcrn: u32 = base + ra4t1.offset.prcrn;
    pub const prcr: u32 = base + ra4t1.offset.prcr;
    pub const dpsbycr: u32 = base + ra4t1.offset.dpsbycr;
    pub const rstsr0: u32 = base + ra4t1.offset.rstsr0;
    pub const rstsr2: u32 = base + ra4t1.offset.rstsr2;
    pub const momcr: u32 = base + ra4t1.offset.momcr;
    pub const lvd1cmpcr: u32 = base + ra4t1.offset.lvd1cmpcr;
    pub const lvd2cmpcr: u32 = base + ra4t1.offset.lvd2cmpcr;
    pub const lvd1cr0: u32 = base + ra4t1.offset.lvd1cr0;
    pub const lvd2cr0: u32 = base + ra4t1.offset.lvd2cr0;
    pub const sosccr: u32 = base + ra4t1.offset.sosccr;
    pub const somcr: u32 = base + ra4t1.offset.somcr;
    pub const lococr: u32 = base + ra4t1.offset.lococr;
    pub const locoutcr: u32 = base + ra4t1.offset.locoutcr;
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

    // Common clock-tree & LPM registers present on all 4 MCUs.
    sbycr: u32 = sbycr,
    sckscr: u32 = sckscr,
    mosccr: u32 = mosccr,
    hococr: u32 = hococr,
    mococr: u32 = mococr,
    ckocr: u32 = ckocr,
    opccr: u32 = opccr,
    sopccr: u32 = sopccr,
    dpsbycr: u32 = dpsbycr,
    rstsr2: u32 = rstsr2,
    somcr: u32 = somcr,
    canfdckdivcr: u32 = canfdckdivcr,
    canfdckcr: u32 = canfdckcr,

    // Device-specific optional registers (`null` when absent on the device).
    vscr: ?u32 = null,
    sckdivcr2: ?u32 = null,
    pllccr2: ?u32 = null,
    pll2cr: ?u32 = null,
    pll2ccr: ?u32 = null,
    pll2ccr2: ?u32 = null,
    sdckocr: ?u32 = null,
    scickdivcr: ?u32 = null,
    scickcr: ?u32 = null,
    spickdivcr: ?u32 = null,
    spickcr: ?u32 = null,
    adcckdivcr: ?u32 = null,
    adcckcr: ?u32 = null,
    gptckdivcr: ?u32 = null,
    gptckcr: ?u32 = null,
    lcdckdivcr: ?u32 = null,
    lcdckcr: ?u32 = null,
    usbckdivcr: ?u32 = null,
    usbckcr: ?u32 = null,
    octackdivcr: ?u32 = null,
    octackcr: ?u32 = null,
    usb60ckdivcr: ?u32 = null,
    usb60ckcr: ?u32 = null,
    i3cckdivcr: ?u32 = null,
    i3cckcr: ?u32 = null,
    eswckdivcr: ?u32 = null,
    eswpckdivcr: ?u32 = null,
    eswckcr: ?u32 = null,
    eswpckcr: ?u32 = null,
    moscwtcr: ?u32 = null,
    hocowtcr: ?u32 = null,
    lpscr: ?u32 = null,
    sscr1: ?u32 = null,
    sscr2: ?u32 = null,
    cpudscr: ?u32 = null,
    pdctrgd: ?u32 = null,
    /// RA8P1-only Ethos-U55 NPU power-domain control register (`0x4001_E114`).
    pdctrnpu: ?u32 = null,
    pdctreswm: ?u32 = null,
    syrstmsk0: ?u32 = null,
};

const ra8d2_device_sysc = DeviceSysc{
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
    .sbycr = sbycr,
    .sckscr = sckscr,
    .mosccr = mosccr,
    .hococr = hococr,
    .mococr = mococr,
    .ckocr = ckocr,
    .opccr = opccr,
    .sopccr = sopccr,
    .dpsbycr = dpsbycr,
    .rstsr2 = rstsr2,
    .somcr = somcr,
    .canfdckdivcr = canfdckdivcr,
    .canfdckcr = canfdckcr,
    .vscr = vscr,
    .sckdivcr2 = sckdivcr2,
    .pllccr2 = pllccr2,
    .pll2cr = pll2cr,
    .pll2ccr = pll2ccr,
    .pll2ccr2 = pll2ccr2,
    .sdckocr = sdckocr,
    .scickdivcr = scickdivcr,
    .scickcr = scickcr,
    .spickdivcr = spickdivcr,
    .spickcr = spickcr,
    .adcckdivcr = adcckdivcr,
    .adcckcr = adcckcr,
    .gptckdivcr = gptckdivcr,
    .gptckcr = gptckcr,
    .lcdckdivcr = lcdckdivcr,
    .lcdckcr = lcdckcr,
    .usbckdivcr = usbckdivcr,
    .usbckcr = usbckcr,
    .octackdivcr = octackdivcr,
    .octackcr = octackcr,
    .usb60ckdivcr = usb60ckdivcr,
    .usb60ckcr = usb60ckcr,
    .i3cckdivcr = i3cckdivcr,
    .i3cckcr = i3cckcr,
    .eswckdivcr = eswckdivcr,
    .eswpckdivcr = eswpckdivcr,
    .eswckcr = eswckcr,
    .eswpckcr = eswpckcr,
    .moscwtcr = moscwtcr,
    .hocowtcr = hocowtcr,
    .lpscr = lpscr,
    .sscr1 = sscr1,
    .sscr2 = sscr2,
    .cpudscr = cpudscr,
    .pdctrgd = pdctrgd,
    .pdctrnpu = null,
    .pdctreswm = pdctreswm,
    .syrstmsk0 = syrstmsk0,
};

const ra8p1_device_sysc = blk: {
    var d = ra8d2_device_sysc;
    d.pdctrnpu = pdctrnpu;
    break :blk d;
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
    .sbycr = ra8e1.sbycr,
    .sckscr = ra8e1.sckscr,
    .mosccr = ra8e1.mosccr,
    .hococr = ra8e1.hococr,
    .mococr = ra8e1.mococr,
    .ckocr = ra8e1.ckocr,
    .opccr = ra8e1.opccr,
    .sopccr = ra8e1.sopccr,
    .dpsbycr = ra8e1.dpsbycr,
    .rstsr2 = ra8e1.rstsr2,
    .somcr = ra8e1.somcr,
    .canfdckdivcr = ra8e1.canfdckdivcr,
    .canfdckcr = ra8e1.canfdckcr,
    .vscr = null,
    .sckdivcr2 = ra8e1.sckdivcr2,
    .pllccr2 = ra8e1.pllccr2,
    .pll2cr = ra8e1.pll2cr,
    .pll2ccr = ra8e1.pll2ccr,
    .pll2ccr2 = ra8e1.pll2ccr2,
    .sdckocr = ra8e1.sdckocr,
    .scickdivcr = ra8e1.scickdivcr,
    .scickcr = ra8e1.scickcr,
    .spickdivcr = ra8e1.spickdivcr,
    .spickcr = ra8e1.spickcr,
    .adcckdivcr = ra8e1.adcckdivcr,
    .adcckcr = ra8e1.adcckcr,
    .gptckdivcr = ra8e1.gptckdivcr,
    .gptckcr = ra8e1.gptckcr,
    .usbckdivcr = ra8e1.usbckdivcr,
    .usbckcr = ra8e1.usbckcr,
    .octackdivcr = ra8e1.octackdivcr,
    .octackcr = ra8e1.octackcr,
    .moscwtcr = ra8e1.moscwtcr,
    .hocowtcr = ra8e1.hocowtcr,
    .lpscr = ra8e1.lpscr,
    .sscr1 = ra8e1.sscr1,
    .sscr2 = ra8e1.sscr2,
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
    .sbycr = ra4t1.sbycr,
    .sckscr = ra4t1.sckscr,
    .mosccr = ra4t1.mosccr,
    .hococr = ra4t1.hococr,
    .mococr = ra4t1.mococr,
    .ckocr = ra4t1.ckocr,
    .opccr = ra4t1.opccr,
    .sopccr = ra4t1.sopccr,
    .dpsbycr = ra4t1.dpsbycr,
    .rstsr2 = ra4t1.rstsr2,
    .somcr = ra4t1.somcr,
    .canfdckdivcr = ra4t1.canfdckdivcr,
    .canfdckcr = ra4t1.canfdckcr,
    .i3cckdivcr = ra4t1.i3cckdivcr,
    .i3cckcr = ra4t1.i3cckcr,
    .moscwtcr = ra4t1.moscwtcr,
    .hocowtcr = ra4t1.hocowtcr,
};

/// Return the device-accurate `R_SYSTEM` register map for `id`.
pub fn forDevice(id: device.DeviceId) DeviceSysc {
    return switch (id) {
        .ra8d2 => ra8d2_device_sysc,
        .ra8p1 => ra8p1_device_sysc,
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
