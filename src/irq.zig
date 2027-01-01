//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical Interrupt Controller Unit (ICU), NVIC line geometry, IELSR
//! bitfield definitions, and verified ELC/ICU event numbers across `RA8D2`,
//! `RA8P1`, `RA8E1`, and `RA4T1`.

const bus = @import("bus.zig");
const device = @import("device.zig");
const periph = @import("periph.zig");

/// Shared IELSR bitfield layout across RA8 and RA4T1 (`IELSR[n]`):
/// - `IELS`: event link select (`[9:0]` 10-bit on RA8, `[8:0]` 9-bit on RA4T1)
/// - `IR` `[16]`: latched interrupt status flag (write 0 to clear)
/// - `DTCE` `[24]`: DTC activation enable
pub const ielsr = struct {
    pub const iels_shift: u5 = 0;
    pub const ra8_iels_mask: u32 = 0x0000_03FF;
    pub const ra4t1_iels_mask: u32 = 0x0000_01FF;
    pub const ir_bit: u5 = 16;
    pub const ir_mask: u32 = @as(u32, 1) << ir_bit;
    pub const dtce_bit: u5 = 24;
    pub const dtce_mask: u32 = @as(u32, 1) << dtce_bit;
};

/// Console SCI UART ELC/ICU event triple (`RXI`, `TXI`, `TEI`).
pub const ConsoleEvents = struct {
    channel: u8,
    rxi: u16,
    txi: u16,
    tei: u16,
};

/// Per-core ICU and NVIC geometry for secondary CPU1 (Cortex-M33 on dual-core
/// `RA8D2`/`RA8P1`). On `RA8D2`/`RA8P1`, ICU0 (CPU0) and ICU1 (CPU1) are banked
/// by the issuing bus initiator at the same `0x4000_C000` address (`HUM Ch. 14.2`).
pub const CoreIrq = struct {
    icu_base: u32,
    ielsr_offset: u32,
    ielsr0_addr: u32,
    ielsr_count: u16,
    delsr_offset: u32,
    delsr0_addr: u32,
    delsr_count: u8,
    nvic_irq_lines: u16,
    nvic_prio_bits: u8,
    /// True when CPU1 accesses its private ICU registers through the same bus
    /// address as CPU0 (banked per bus initiator in hardware).
    banked_at_same_address: bool,

    /// Address of CPU1 `IELSR[slot]`, or `null` if `slot >= ielsr_count` or on
    /// `u32` overflow.
    pub fn ielsrAddr(self: CoreIrq, slot: u16) ?u32 {
        if (slot >= self.ielsr_count) return null;
        const addr: u64 = @as(u64, self.ielsr0_addr) + @as(u64, slot) * 4;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// Address of CPU1 `DELSR[channel]`, or `null` if `channel >= delsr_count`
    /// or on `u32` overflow.
    pub fn delsrAddr(self: CoreIrq, channel: u8) ?u32 {
        if (channel >= self.delsr_count) return null;
        const addr: u64 = @as(u64, self.delsr0_addr) + @as(u64, channel) * 4;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }
};

/// Device-parameterized ICU and NVIC interrupt geometry.
pub const DeviceIrq = struct {
    /// Shared `ICU_COMMON` base (`0x4000_6000`: `IRQCR`, `NMICR`, `INTSELR`).
    icu_common_base: u32,
    /// Per-CPU `ICU` base (`0x4000_C000` on RA8; `0x4000_6000` unified on RA4T1).
    icu_base: u32,
    /// Offset of `IELSR[0]` relative to `icu_base` (`0x0300`).
    ielsr_offset: u32,
    ielsr0_addr: u32,
    ielsr_count: u16,
    /// Offset of `DELSR[0]` within its owning block (`0x0280` in `ICU` on
    /// `RA8D2`/`RA8P1`/`RA4T1`; `0x0080` in `R_DMA` on `RA8E1`).
    delsr_offset: u32,
    /// Absolute Secure address of `DELSR[0]`.
    delsr0_addr: u32,
    delsr_count: u8,
    irqcr_count: u8,
    nvic_irq_lines: u16,
    nvic_prio_bits: u8,
    iels_mask: u32,
    has_dual_core_icu: bool,
    /// Secondary CPU1 (Cortex-M33) ICU/NVIC geometry on dual-core MCUs (`null`
    /// on single-core `RA8E1`/`RA4T1`).
    cpu1: ?CoreIrq = null,

    /// Address of `IELSR[slot]`, or `null` if `slot >= ielsr_count` or on
    /// `u32` overflow.
    pub fn ielsrAddr(self: DeviceIrq, slot: u16) ?u32 {
        if (slot >= self.ielsr_count) return null;
        const addr: u64 = @as(u64, self.ielsr0_addr) + @as(u64, slot) * 4;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// Address of `DELSR[channel]`, or `null` if `channel >= delsr_count` or
    /// on `u32` overflow.
    pub fn delsrAddr(self: DeviceIrq, channel: u8) ?u32 {
        if (channel >= self.delsr_count) return null;
        const addr: u64 = @as(u64, self.delsr0_addr) + @as(u64, channel) * 4;
        if (addr > 0xFFFF_FFFF) return null;
        return @intCast(addr);
    }

    /// True if `event_no` is a non-zero ELC event code representable in this
    /// device's `IELSR.IELS` field.
    pub fn isValidEvent(self: DeviceIrq, event_no: u16) bool {
        return event_no != 0 and (@as(u32, event_no) & ~self.iels_mask) == 0;
    }
};

/// Verified canonical ELC/ICU event numbers per MCU family.
pub const events = struct {
    /// Dual-core RA8 (`RA8D2` / `RA8P1`, HUM `R01UH1065EJ0130` Table 14.5).
    pub const ra8 = struct {
        pub const none: u16 = 0x000;
        pub const icu_irq0: u16 = 0x001;
        pub const icu_irq1: u16 = 0x002;
        pub const icu_irq12: u16 = 0x00D;
        pub const icu_irq13: u16 = 0x00E;
        pub const icu_irq15: u16 = 0x010;
        pub const dmac0_int: u16 = 0x040;
        pub const ipc_irq0: u16 = 0x05B;
        pub const ipc_irq1: u16 = 0x05C;
        pub const ulpt0_int: u16 = 0x080;
        pub const ulpt0_compare_a: u16 = 0x081;
        pub const ulpt0_compare_b: u16 = 0x082;
        pub const agt0_int: u16 = 0x086;
        pub const rtc_alarm: u16 = 0x095;
        pub const rtc_periodic: u16 = 0x096;
        pub const usbfs_int: u16 = 0x09A;
        pub const usbfs_resume: u16 = 0x09B;
        pub const pdm_dat0: u16 = 0x0BF;
        pub const pdm_dat1: u16 = 0x0C0;
        pub const pdm_dat2: u16 = 0x0C1;
        pub const usbhs_int_resume: u16 = 0x2C3;
        pub const sci8_rxi: u16 = 0x2FC;
        pub const sci8_txi: u16 = 0x2FD;
        pub const sci8_tei: u16 = 0x2FE;
        pub const can0_rxf: u16 = 0x322;
        pub const can0_mram_eri: u16 = 0x338;
        pub const can1_mram_eri: u16 = 0x339;
        pub const adc_scan_end: u16 = 0x34D;
    };

    /// RA8P1-only ELC/ICU events (Ethos-U55 NPU, `R01UH1064EJ0130`).
    pub const ra8p1 = struct {
        pub const npu_irq: u16 = 0x067;
    };

    /// Single-core RA8E1 (`R01UH1129EJ0110` Table 13.4).
    pub const ra8e1 = struct {
        pub const none: u16 = 0x000;
        pub const sci9_rxi: u16 = 0x163;
        pub const sci9_txi: u16 = 0x164;
        pub const sci9_tei: u16 = 0x165;
    };

    /// Single-core RA4T1 (`R01UH0999EJ0140` Table 12.4).
    pub const ra4t1 = struct {
        pub const none: u16 = 0x000;
        pub const agt0_int: u16 = 0x040;
        pub const agt1_int: u16 = 0x043;
        pub const gpt0_overflow: u16 = 0x0C6;
        pub const sci0_rxi: u16 = 0x180;
        pub const sci0_txi: u16 = 0x181;
        pub const sci0_tei: u16 = 0x182;
        pub const sci9_rxi: u16 = 0x1B6;
        pub const sci9_txi: u16 = 0x1B7;
        pub const sci9_tei: u16 = 0x1B8;
    };
};

const ra8_cpu1_irq = CoreIrq{
    .icu_base = bus.icu_base,
    .ielsr_offset = 0x0300,
    .ielsr0_addr = bus.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x0280,
    .delsr0_addr = bus.icu_base + 0x0280,
    .delsr_count = 8,
    .nvic_irq_lines = 96,
    .nvic_prio_bits = 4,
    .banked_at_same_address = true,
};

const ra8_dual_irq = DeviceIrq{
    .icu_common_base = bus.icu_common_base,
    .icu_base = bus.icu_base,
    .ielsr_offset = 0x0300,
    .ielsr0_addr = bus.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x0280,
    .delsr0_addr = bus.icu_base + 0x0280,
    .delsr_count = 8,
    .irqcr_count = 32,
    .nvic_irq_lines = 96,
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra8_iels_mask,
    .has_dual_core_icu = true,
    .cpu1 = ra8_cpu1_irq,
};

const ra8e1_irq = DeviceIrq{
    .icu_common_base = bus.ra8e1.icu_common_base,
    .icu_base = bus.ra8e1.icu_base,
    .ielsr_offset = 0x0300,
    .ielsr0_addr = bus.ra8e1.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x0080,
    .delsr0_addr = bus.ra8e1.dma_base + 0x0080,
    .delsr_count = 8,
    .irqcr_count = 16,
    .nvic_irq_lines = 96,
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra8_iels_mask,
    .has_dual_core_icu = false,
    .cpu1 = null,
};

const ra4t1_irq = DeviceIrq{
    .icu_common_base = bus.ra4t1.icu_common_base,
    .icu_base = bus.ra4t1.icu_base,
    .ielsr_offset = 0x0300,
    .ielsr0_addr = bus.ra4t1.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x0280,
    .delsr0_addr = bus.ra4t1.icu_base + 0x0280,
    .delsr_count = 8,
    .irqcr_count = 15,
    .nvic_irq_lines = 98, // 0..95 IELSR + IRQ96/97 CTIIRQ[0]/[1]
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra4t1_iels_mask,
    .has_dual_core_icu = false,
    .cpu1 = null,
};

/// Return device-accurate ICU / NVIC interrupt geometry for `id`.
pub fn forDevice(id: device.DeviceId) DeviceIrq {
    return switch (id) {
        .ra8d2, .ra8p1 => ra8_dual_irq,
        .ra8e1 => ra8e1_irq,
        .ra4t1 => ra4t1_irq,
    };
}

/// Return the default VCOM console SCI channel and `(RXI, TXI, TEI)` ELC event
/// numbers for `id`.
pub fn consoleSciEvents(id: device.DeviceId) ConsoleEvents {
    return switch (id) {
        .ra8d2, .ra8p1 => .{
            .channel = 8,
            .rxi = events.ra8.sci8_rxi,
            .txi = events.ra8.sci8_txi,
            .tei = events.ra8.sci8_tei,
        },
        .ra8e1 => .{
            .channel = 9,
            .rxi = events.ra8e1.sci9_rxi,
            .txi = events.ra8e1.sci9_txi,
            .tei = events.ra8e1.sci9_tei,
        },
        .ra4t1 => .{
            .channel = 9,
            .rxi = events.ra4t1.sci9_rxi,
            .txi = events.ra4t1.sci9_txi,
            .tei = events.ra4t1.sci9_tei,
        },
    };
}

comptime {
    for ([_]device.DeviceId{ .ra8d2, .ra8p1, .ra8e1, .ra4t1 }) |id| {
        const d = forDevice(id);
        const b = bus.forDevice(id);
        if (d.icu_common_base != b.icu_common_base) @compileError("irq.icu_common_base mismatch with bus.forDevice");
        if (d.icu_base != b.icu_base) @compileError("irq.icu_base mismatch with bus.forDevice");
        if (d.ielsr0_addr != b.icu_ielsr0) @compileError("irq.ielsr0_addr mismatch with bus.forDevice");
        if (d.icu_base + d.ielsr_offset != d.ielsr0_addr) @compileError("irq.ielsr0_addr != icu_base + ielsr_offset");
        if (d.has_dual_core_icu != (d.cpu1 != null)) @compileError("has_dual_core_icu disagrees with cpu1 geometry");
        if (d.cpu1) |c1| {
            if (c1.icu_base + c1.ielsr_offset != c1.ielsr0_addr) @compileError("cpu1 ielsr0_addr mismatch");
            if (c1.icu_base + c1.delsr_offset != c1.delsr0_addr) @compileError("cpu1 delsr0_addr mismatch");
        }
        const con = consoleSciEvents(id);
        if (!d.isValidEvent(con.rxi) or !d.isValidEvent(con.txi) or !d.isValidEvent(con.tei)) {
            @compileError("console SCI event exceeds device IELS width");
        }
        if (!periph.hasSciChannel(id, con.channel)) {
            @compileError("console SCI channel absent from device sparse SCI channel table");
        }
    }
}
