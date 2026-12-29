//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! SoC bus windows, IDAU Non-Secure alias offset, security-attribution
//! controllers (CPSCU / PSCU / SAMON), module-stop (MSTP) and ICU bases, and
//! Armv8-M Private Peripheral Bus (PPB) bases.
//!
//! Top-level constants preserve the canonical RA8D2/RA8 Secure map for
//! backward compatibility. Call `forDevice(id)` for device-accurate bases
//! across `RA8D2`, `RA8P1`, `RA8E1`, and `RA4T1` (notably, `RA4T1` has no
//! `0x5000_0000` Non-Secure peripheral alias, places `PSCU` at `0x400E_0000`,
//! `MSTP` at `0x4008_4000`, and `ICU.IELSR0` at `0x4000_6300`).

const device = @import("device.zig");

/// Secure peripheral bus base (RA8D2 HUM Ch 4.1).
pub const periph_base: u32 = 0x4000_0000;
/// IDAU bit[28] Non-Secure alias offset (RA8D2 HUM Ch 51; RA8 family only).
pub const idau_ns_alias_offset: u32 = 0x1000_0000;
/// Non-Secure peripheral bus alias base (RA8 family only; absent on RA4T1).
pub const periph_ns_base: u32 = periph_base + idau_ns_alias_offset;
/// Exclusive upper bound of the IDAU bit[28]-aliased low memory/peripheral space
/// (Code MRAM 0x0000_0000..0x2000_0000, SRAM 0x2000_0000..0x4000_0000,
/// Peripherals 0x4000_0000..0x6000_0000). Excludes SDRAM, OSPI CS0/CS1, and PPB.
pub const idau_low_space_limit: u32 = 0x6000_0000;

/// Secure CPSCU controller base (RA8 family).
pub const cpscu_base: u32 = 0x4000_8000;
/// Secure MSTP controller base (RA8 family).
pub const mstp_base: u32 = 0x4020_3000;
/// Non-Secure MSTP alias base (RA8 family).
pub const mstp_ns_base: u32 = mstp_base + idau_ns_alias_offset;
/// Secure ICU controller base (shared across RA8 and RA4T1).
pub const icu_base: u32 = 0x4000_6000;
/// Secure ICU.IELSR0 base (RA8 family: `0x4000_6000 + 0x6300`).
pub const icu_ielsr0: u32 = 0x4000_C300;
/// Secure PSCU peripheral attribution base (RA8 family).
pub const pscu_base: u32 = 0x4020_4000;
/// PSCU.PSARB (MSTPCRB attribution, RA8 family).
pub const pscu_psarb: u32 = 0x4020_4004;
/// PSCU.PSARC (MSTPCRC attribution, RA8 family).
pub const pscu_psarc: u32 = 0x4020_4008;
/// PSCU.PSARD (MSTPCRD attribution, RA8 family).
pub const pscu_psard: u32 = 0x4020_400C;
/// PSCU.PSARE (MSTPCRE attribution, RA8 family).
pub const pscu_psare: u32 = 0x4020_4010;
/// PSCU.CMSAMON code MRAM split monitor (RA8 family).
pub const samon_cms: u32 = 0x4020_4030;
/// PSCU.SFSAMON SiP flash split monitor (RA8 family).
pub const samon_sfs: u32 = 0x4020_403C;

/// RA4T1-specific (`R01UH0999EJ0140`) bus controller bases.
/// RA4T1 does not map a `0x5000_0000` Non-Secure peripheral alias window and
/// does not implement CPSCU.
pub const ra4t1 = struct {
    pub const periph_base: u32 = 0x4000_0000;
    pub const periph_window_size: u32 = 0x0018_0000; // PSBIU/PLBIU/PHBIU 0x4000_0000..0x4018_0000
    pub const flbiu_base: u32 = 0x407E_0000;
    pub const flbiu_window_size: u32 = 0x0002_0000;
    pub const pscu_base: u32 = 0x400E_0000;
    pub const pscu_psarb: u32 = ra4t1.pscu_base + 0x04;
    pub const pscu_psarc: u32 = ra4t1.pscu_base + 0x08;
    pub const pscu_psard: u32 = ra4t1.pscu_base + 0x0C;
    pub const pscu_psare: u32 = ra4t1.pscu_base + 0x10;
    pub const pscu_mssar: u32 = ra4t1.pscu_base + 0x14;
    pub const mstp_base: u32 = 0x4008_4000;
    pub const icu_base: u32 = 0x4000_6000;
    pub const icu_ielsr0: u32 = 0x4000_6300;
};

/// Armv8-M Private Peripheral Bus base.
pub const core_ppb_base: u32 = 0xE000_0000;
/// Armv8-M Private Peripheral Bus architectural window size (1 MiB).
pub const ppb_window_size: u32 = 0x0010_0000;
/// Armv8-M Secure-to-Non-Secure SCS alias offset (+128 KiB).
pub const scs_ns_alias_offset: u32 = 0x0002_0000;
/// Armv8-M System Control Space window size (4 KiB).
pub const scs_window_size: u32 = 0x0000_1000;
/// Instrumentation Trace Macrocell base.
pub const core_itm_base: u32 = 0xE000_0000;
/// Data Watchpoint and Trace base.
pub const core_dwt_base: u32 = 0xE000_1000;
/// Flash Patch and Breakpoint base.
pub const core_fpb_base: u32 = 0xE000_2000;
/// System Control Space (Secure) base.
pub const core_scs_base: u32 = 0xE000_E000;
/// NVIC_ITNS0..15 IRQ target array base.
pub const core_itns_base: u32 = 0xE000_E380;
/// System Control Block (Secure) base.
pub const core_scb_base: u32 = 0xE000_ED00;
/// Debug Control Block base.
pub const core_dcb_base: u32 = 0xE000_EDF0;
/// System Control Space Non-Secure alias base.
pub const core_scs_ns_base: u32 = 0xE002_E000;
/// System Control Block Non-Secure alias base.
pub const core_scb_ns_base: u32 = 0xE002_ED00;

/// Device-parameterized SoC bus, security-controller, MSTP, ICU, and PPB map.
pub const DeviceBus = struct {
    periph_base: u32,
    /// Non-Secure peripheral bus alias base (`0x5000_0000` on RA8; `null` on RA4T1).
    periph_ns_base: ?u32,
    /// IDAU bit[28] Non-Secure alias offset (`0x1000_0000` on RA8; `null` on RA4T1).
    idau_ns_alias_offset: ?u32,
    /// Exclusive upper bound of bit[28]-aliased low space (`0x6000_0000` on RA8; `null` on RA4T1).
    idau_low_space_limit: ?u32,
    /// Secure CPSCU base (`0x4000_8000` on RA8; `null` on RA4T1).
    cpscu_base: ?u32,
    pscu_base: u32,
    pscu_psarb: u32,
    pscu_psarc: u32,
    pscu_psard: u32,
    pscu_psare: u32,
    mstp_base: u32,
    /// Non-Secure MSTP alias base (`0x5020_3000` on RA8; `null` on RA4T1).
    mstp_ns_base: ?u32,
    icu_base: u32,
    icu_ielsr0: u32,
    core_ppb_base: u32,
    core_scs_base: u32,
    core_scs_ns_base: u32,
    core_scb_base: u32,
    core_scb_ns_base: u32,

    /// Translate a Secure peripheral address into its Non-Secure IDAU alias,
    /// or `null` when the device has no bit[28] NS alias (`RA4T1`) or `addr`
    /// lies outside `[periph_base, periph_ns_base)`.
    pub fn toNonSecurePeriph(self: DeviceBus, addr: u32) ?u32 {
        const off = self.idau_ns_alias_offset orelse return null;
        const ns_base = self.periph_ns_base orelse return null;
        if (addr < self.periph_base or addr >= ns_base) return null;
        return addr + off;
    }
};

const ra8_device_bus = DeviceBus{
    .periph_base = periph_base,
    .periph_ns_base = periph_ns_base,
    .idau_ns_alias_offset = idau_ns_alias_offset,
    .idau_low_space_limit = idau_low_space_limit,
    .cpscu_base = cpscu_base,
    .pscu_base = pscu_base,
    .pscu_psarb = pscu_psarb,
    .pscu_psarc = pscu_psarc,
    .pscu_psard = pscu_psard,
    .pscu_psare = pscu_psare,
    .mstp_base = mstp_base,
    .mstp_ns_base = mstp_ns_base,
    .icu_base = icu_base,
    .icu_ielsr0 = icu_ielsr0,
    .core_ppb_base = core_ppb_base,
    .core_scs_base = core_scs_base,
    .core_scs_ns_base = core_scs_ns_base,
    .core_scb_base = core_scb_base,
    .core_scb_ns_base = core_scb_ns_base,
};

const ra4t1_device_bus = DeviceBus{
    .periph_base = ra4t1.periph_base,
    .periph_ns_base = null,
    .idau_ns_alias_offset = null,
    .idau_low_space_limit = null,
    .cpscu_base = null,
    .pscu_base = ra4t1.pscu_base,
    .pscu_psarb = ra4t1.pscu_psarb,
    .pscu_psarc = ra4t1.pscu_psarc,
    .pscu_psard = ra4t1.pscu_psard,
    .pscu_psare = ra4t1.pscu_psare,
    .mstp_base = ra4t1.mstp_base,
    .mstp_ns_base = null,
    .icu_base = ra4t1.icu_base,
    .icu_ielsr0 = ra4t1.icu_ielsr0,
    .core_ppb_base = core_ppb_base,
    .core_scs_base = core_scs_base,
    .core_scs_ns_base = core_scs_ns_base,
    .core_scb_base = core_scb_base,
    .core_scb_ns_base = core_scb_ns_base,
};

/// Return the device-accurate SoC bus map for `id`.
pub fn forDevice(id: device.DeviceId) DeviceBus {
    return switch (id) {
        .ra8d2, .ra8p1, .ra8e1 => ra8_device_bus,
        .ra4t1 => ra4t1_device_bus,
    };
}
