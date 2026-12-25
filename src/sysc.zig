//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Derived SYSC / clock / reset register addresses, matching
//! `libs/ra8_hal/inc/ra8_target_model.h`, `libs/ra8_hal/inc/ra8_system_regs.h`,
//! and `libs/ra8_hal/inc/ra8_reset_regs.h`.

const bus = @import("bus.zig");

/// R_SYSTEM Secure base address.
pub const base: u32 = 0x4001_E000;
/// R_SYSTEM Non-Secure IDAU alias base address.
pub const ns_base: u32 = base + bus.idau_ns_alias_offset;
/// R_SYSTEM register aperture size (4 KiB).
pub const window_size: u32 = 0x1000;

/// Register offsets within R_SYSTEM.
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

/// True if `addr` falls within the Secure R_SYSTEM 4 KiB window.
pub fn contains(addr: u32) bool {
    const end: u64 = @as(u64, base) + window_size;
    return addr >= base and @as(u64, addr) < end;
}

/// True if `addr` falls within the Non-Secure R_SYSTEM 4 KiB alias window.
pub fn containsNs(addr: u32) bool {
    const end: u64 = @as(u64, ns_base) + window_size;
    return addr >= ns_base and @as(u64, addr) < end;
}

/// Compute the Secure R_SYSTEM register address for `reg_offset`, or `null`
/// if `reg_offset >= window_size`.
pub fn addrForOffset(reg_offset: u16) ?u32 {
    if (reg_offset >= window_size) return null;
    return base + @as(u32, reg_offset);
}

/// Compute the Non-Secure R_SYSTEM alias address for `reg_offset`, or `null`
/// if `reg_offset >= window_size`.
pub fn nsAddrForOffset(reg_offset: u16) ?u32 {
    if (reg_offset >= window_size) return null;
    return ns_base + @as(u32, reg_offset);
}

/// Return the register offset within Secure R_SYSTEM for `addr`, or `null`
/// if `addr` lies outside `[base, base + window_size)`.
pub fn offsetOfAddr(addr: u32) ?u16 {
    if (!contains(addr)) return null;
    return @intCast(addr - base);
}

/// Return the register offset within Non-Secure R_SYSTEM for `addr`, or `null`
/// if `addr` lies outside `[ns_base, ns_base + window_size)`.
pub fn offsetOfNsAddr(addr: u32) ?u16 {
    if (!containsNs(addr)) return null;
    return @intCast(addr - ns_base);
}
