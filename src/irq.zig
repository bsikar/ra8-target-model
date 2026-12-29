//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical Interrupt Controller Unit (ICU), NVIC line geometry, IELSR
//! bitfield definitions, and verified ELC/ICU event numbers across `RA8D2`,
//! `RA8P1`, `RA8E1`, and `RA4T1`.

const bus = @import("bus.zig");
const device = @import("device.zig");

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

/// Device-parameterized ICU and NVIC interrupt geometry.
pub const DeviceIrq = struct {
    icu_base: u32,
    ielsr_offset: u32,
    ielsr0_addr: u32,
    ielsr_count: u16,
    delsr_offset: u32,
    delsr_count: u8,
    irqcr_count: u8,
    nvic_irq_lines: u16,
    nvic_prio_bits: u8,
    iels_mask: u32,
    has_dual_core_icu: bool,

    /// Address of `IELSR[slot]`, or `null` if `slot >= ielsr_count`.
    pub fn ielsrAddr(self: DeviceIrq, slot: u16) ?u32 {
        if (slot >= self.ielsr_count) return null;
        return self.ielsr0_addr + @as(u32, slot) * 4;
    }

    /// Address of `DELSR[channel]`, or `null` if `channel >= delsr_count`.
    pub fn delsrAddr(self: DeviceIrq, channel: u8) ?u32 {
        if (channel >= self.delsr_count) return null;
        return self.icu_base + self.delsr_offset + @as(u32, channel) * 4;
    }

    /// True if `event_no` is a non-zero ELC event code representable in this
    /// device's `IELSR.IELS` field.
    pub fn isValidEvent(self: DeviceIrq, event_no: u16) bool {
        return event_no != 0 and (@as(u32, event_no) & ~self.iels_mask) == 0;
    }
};

/// Verified canonical ELC/ICU event numbers per MCU family.
pub const events = struct {
    /// Dual-core RA8 (`RA8D2` / `RA8P1`, HUM Table 14.4 / Table 19.3).
    pub const ra8 = struct {
        pub const none: u16 = 0x000;
        pub const icu_irq0: u16 = 0x001;
        pub const icu_irq1: u16 = 0x002;
        pub const icu_irq12: u16 = 0x00D;
        pub const icu_irq13: u16 = 0x00E;
        pub const icu_irq15: u16 = 0x010;
        pub const ipc_irq0: u16 = 0x05B;
        pub const ipc_irq1: u16 = 0x05C;
        pub const npu_irq: u16 = 0x067; // RA8P1 Ethos-U55 only
        pub const ulpt0_int: u16 = 0x080;
        pub const ulpt0_compare_a: u16 = 0x081;
        pub const ulpt0_compare_b: u16 = 0x082;
        pub const usbfs_int: u16 = 0x09A;
        pub const usbfs_resume: u16 = 0x09B;
        pub const adc_scan_end: u16 = 0x09C;
        pub const rtc_alarm: u16 = 0x0BB;
        pub const rtc_periodic: u16 = 0x0BC;
        pub const pdm_dat0: u16 = 0x0BF;
        pub const pdm_dat1: u16 = 0x0C0;
        pub const pdm_dat2: u16 = 0x0C1;
        pub const agt0_int: u16 = 0x0DF;
        pub const dmac0_int: u16 = 0x0E0;
        pub const sci8_rxi: u16 = 0x122;
        pub const sci8_txi: u16 = 0x123;
        pub const sci8_tei: u16 = 0x124;
        pub const usbhs_int_resume: u16 = 0x2C3;
        pub const can0_mram_eri: u16 = 0x338;
        pub const can1_mram_eri: u16 = 0x339;
        pub const can0_rxf: u16 = 0x33D;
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

const ra8_dual_irq = DeviceIrq{
    .icu_base = bus.icu_base,
    .ielsr_offset = 0x6300,
    .ielsr0_addr = bus.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x6280,
    .delsr_count = 8,
    .irqcr_count = 32,
    .nvic_irq_lines = 96,
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra8_iels_mask,
    .has_dual_core_icu = true,
};

const ra8e1_irq = DeviceIrq{
    .icu_base = bus.icu_base,
    .ielsr_offset = 0x6300,
    .ielsr0_addr = bus.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x6280,
    .delsr_count = 8,
    .irqcr_count = 16,
    .nvic_irq_lines = 96,
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra8_iels_mask,
    .has_dual_core_icu = false,
};

const ra4t1_irq = DeviceIrq{
    .icu_base = bus.ra4t1.icu_base,
    .ielsr_offset = 0x0300,
    .ielsr0_addr = bus.ra4t1.icu_ielsr0,
    .ielsr_count = 96,
    .delsr_offset = 0x0280,
    .delsr_count = 8,
    .irqcr_count = 15,
    .nvic_irq_lines = 98, // 0..95 IELSR + IRQ96/97 CTIIRQ[0]/[1]
    .nvic_prio_bits = 4,
    .iels_mask = ielsr.ra4t1_iels_mask,
    .has_dual_core_icu = false,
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
        if (d.icu_base != b.icu_base) @compileError("irq.icu_base mismatch with bus.forDevice");
        if (d.ielsr0_addr != b.icu_ielsr0) @compileError("irq.ielsr0_addr mismatch with bus.forDevice");
        if (d.icu_base + d.ielsr_offset != d.ielsr0_addr) @compileError("irq.ielsr0_addr != icu_base + ielsr_offset");
        const con = consoleSciEvents(id);
        if (!d.isValidEvent(con.rxi) or !d.isValidEvent(con.txi) or !d.isValidEvent(con.tei)) {
            @compileError("console SCI event exceeds device IELS width");
        }
    }
}
