//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! SoC bus windows, IDAU Non-Secure alias offset, security-attribution
//! controllers (CPSCU / PSCU / SAMON), and Armv8-M Private Peripheral Bus
//! (PPB) bases.

/// Secure peripheral bus base (RA8D2 HUM Ch 4.1).
pub const periph_base: u32 = 0x4000_0000;
/// IDAU bit[28] Non-Secure alias offset (RA8D2 HUM Ch 51).
pub const idau_ns_alias_offset: u32 = 0x1000_0000;
/// Non-Secure peripheral bus alias base.
pub const periph_ns_base: u32 = periph_base + idau_ns_alias_offset;
/// Exclusive upper bound of the IDAU bit[28]-aliased low memory/peripheral space
/// (Code MRAM 0x0000_0000..0x2000_0000, SRAM 0x2000_0000..0x4000_0000,
/// Peripherals 0x4000_0000..0x6000_0000). Excludes SDRAM, OSPI CS0/CS1, and PPB.
pub const idau_low_space_limit: u32 = 0x6000_0000;

/// Secure CPSCU controller base.
pub const cpscu_base: u32 = 0x4000_8000;
/// Secure PSCU peripheral attribution base.
pub const pscu_base: u32 = 0x4020_4000;
/// PSCU.PSARB (MSTPCRB attribution).
pub const pscu_psarb: u32 = 0x4020_4004;
/// PSCU.PSARC (MSTPCRC attribution).
pub const pscu_psarc: u32 = 0x4020_4008;
/// PSCU.PSARD (MSTPCRD attribution).
pub const pscu_psard: u32 = 0x4020_400C;
/// PSCU.PSARE (MSTPCRE attribution).
pub const pscu_psare: u32 = 0x4020_4010;
/// PSCU.CMSAMON code MRAM split monitor.
pub const samon_cms: u32 = 0x4020_4030;
/// PSCU.SFSAMON SiP flash split monitor.
pub const samon_sfs: u32 = 0x4020_403C;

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

/// True if `addr` lies in the Secure peripheral bus `[0x4000_0000, 0x5000_0000)`.
pub fn isPeripheralSecure(addr: u32) bool {
    return addr >= periph_base and addr < periph_ns_base;
}

/// True if `addr` lies in the Non-Secure peripheral alias `[0x5000_0000, 0x6000_0000)`.
pub fn isPeripheralNonSecure(addr: u32) bool {
    return addr >= periph_ns_base and addr < idau_low_space_limit;
}

/// True if `addr` lies in the 1 MiB Armv8-M Private Peripheral Bus `[0xE000_0000, 0xE010_0000)`.
pub fn isPpb(addr: u32) bool {
    const end: u64 = @as(u64, core_ppb_base) + ppb_window_size;
    return addr >= core_ppb_base and @as(u64, addr) < end;
}

/// Map a Secure peripheral address to its Non-Secure IDAU alias, or `null` if out of range.
pub fn periphToNonSecure(addr: u32) ?u32 {
    if (!isPeripheralSecure(addr)) return null;
    return addr + idau_ns_alias_offset;
}

/// Map a Non-Secure peripheral alias back to its Secure address, or `null` if out of range.
pub fn periphToSecure(addr: u32) ?u32 {
    if (!isPeripheralNonSecure(addr)) return null;
    return addr - idau_ns_alias_offset;
}

/// Map a Secure address in the IDAU bit[28]-aliased low space (`< 0x6000_0000`,
/// bit[28] clear) to its Non-Secure alias. Rejects SDRAM, OSPI CS0/CS1, PPB,
/// and addresses that already have bit[28] set.
pub fn idauToNonSecure(addr: u32) ?u32 {
    if (addr >= idau_low_space_limit) return null;
    if ((addr & idau_ns_alias_offset) != 0) return null;
    return addr | idau_ns_alias_offset;
}

/// Map a Non-Secure address in the IDAU bit[28]-aliased low space (`< 0x6000_0000`,
/// bit[28] set) back to its Secure alias. Rejects SDRAM, OSPI CS0/CS1, PPB,
/// and addresses whose bit[28] is clear.
pub fn idauToSecure(addr: u32) ?u32 {
    if (addr >= idau_low_space_limit) return null;
    if ((addr & idau_ns_alias_offset) == 0) return null;
    return addr & ~idau_ns_alias_offset;
}

/// Map a Secure SCS address `[0xE000_E000, 0xE000_F000)` to its Non-Secure SCS alias.
pub fn scsToNonSecure(addr: u32) ?u32 {
    const end: u64 = @as(u64, core_scs_base) + scs_window_size;
    if (addr < core_scs_base or @as(u64, addr) >= end) return null;
    return addr + scs_ns_alias_offset;
}

/// Map a Non-Secure SCS alias `[0xE002_E000, 0xE002_F000)` back to its Secure SCS address.
pub fn scsToSecure(addr: u32) ?u32 {
    const end: u64 = @as(u64, core_scs_ns_base) + scs_window_size;
    if (addr < core_scs_ns_base or @as(u64, addr) >= end) return null;
    return addr - scs_ns_alias_offset;
}
