//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical Interrupt Controller Unit (ICU), NVIC line geometry, IELSR
//! bitfield definitions, and complete Renesas HUM / FSP-verified ELC/ICU event
//! tables across `RA8D2`, `RA8P1`, `RA8E1`, and `RA4T1`.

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

/// Verified canonical ELC/ICU event tables per MCU family, pinned directly
/// against Renesas HUMs and FSP `bsp_elc.h` (`ra8d2`, `ra8p1`, `ra8e1`, `ra4t1`).
pub const events = struct {
    /// Dual-core RA8 (`RA8D2` / `RA8P1`, HUM `R01UH1065EJ0130` Table 14.5 /
    /// FSP `ra8d2/bsp_elc.h`).
    pub const ra8 = struct {
        pub const none: u16 = 0x000;
        pub const icu_irq0: u16 = 0x001;
        pub const icu_irq1: u16 = 0x002;
        pub const icu_irq2: u16 = 0x003;
        pub const icu_irq3: u16 = 0x004;
        pub const icu_irq4: u16 = 0x005;
        pub const icu_irq5: u16 = 0x006;
        pub const icu_irq6: u16 = 0x007;
        pub const icu_irq7: u16 = 0x008;
        pub const icu_irq8: u16 = 0x009;
        pub const icu_irq9: u16 = 0x00A;
        pub const icu_irq10: u16 = 0x00B;
        pub const icu_irq11: u16 = 0x00C;
        pub const icu_irq12: u16 = 0x00D;
        pub const icu_irq13: u16 = 0x00E;
        pub const icu_irq14: u16 = 0x00F;
        pub const icu_irq15: u16 = 0x010;
        pub const icu_irq16: u16 = 0x011;
        pub const icu_irq17: u16 = 0x012;
        pub const icu_irq18: u16 = 0x013;
        pub const icu_irq19: u16 = 0x014;
        pub const icu_irq20: u16 = 0x015;
        pub const icu_irq21: u16 = 0x016;
        pub const icu_irq22: u16 = 0x017;
        pub const icu_irq23: u16 = 0x018;
        pub const icu_irq24: u16 = 0x019;
        pub const icu_irq25: u16 = 0x01A;
        pub const icu_irq26: u16 = 0x01B;
        pub const icu_irq27: u16 = 0x01C;
        pub const icu_irq28: u16 = 0x01D;
        pub const icu_irq29: u16 = 0x01E;
        pub const icu_irq30: u16 = 0x01F;
        pub const icu_irq31: u16 = 0x020;
        pub const dmac0_int: u16 = 0x040;
        pub const dmac1_int: u16 = 0x041;
        pub const dmac2_int: u16 = 0x042;
        pub const dmac3_int: u16 = 0x043;
        pub const dmac4_int: u16 = 0x044;
        pub const dmac5_int: u16 = 0x045;
        pub const dmac6_int: u16 = 0x046;
        pub const dmac7_int: u16 = 0x047;
        pub const dmac10_int: u16 = 0x048;
        pub const dmac11_int: u16 = 0x049;
        pub const dmac12_int: u16 = 0x04A;
        pub const dmac13_int: u16 = 0x04B;
        pub const dmac14_int: u16 = 0x04C;
        pub const dmac15_int: u16 = 0x04D;
        pub const dmac16_int: u16 = 0x04E;
        pub const dmac17_int: u16 = 0x04F;
        pub const dtc_end: u16 = 0x052;
        pub const dtc1_end: u16 = 0x055;
        pub const dma_transerr: u16 = 0x056;
        pub const dma1_transerr: u16 = 0x057;
        pub const dbg_ctiirq0: u16 = 0x058;
        pub const dbg_ctiirq1: u16 = 0x059;
        pub const dbg_jbrxi: u16 = 0x05A;
        pub const ipc_irq0: u16 = 0x05B;
        pub const ipc_irq1: u16 = 0x05C;
        pub const lm0_err: u16 = 0x05F;
        pub const lm1_err: u16 = 0x060;
        pub const cpu0_lockup: u16 = 0x061;
        pub const cpu1_lockup: u16 = 0x062;
        pub const bus_err: u16 = 0x063;
        pub const cm_err: u16 = 0x064;
        pub const fpu_exc: u16 = 0x065;
        pub const mram_mrcrd: u16 = 0x068;
        pub const mram_mrerd: u16 = 0x069;
        pub const mram_mrcpr: u16 = 0x06B;
        pub const mram_mrepr: u16 = 0x06C;
        pub const mram_endofpe: u16 = 0x06D;
        pub const lvd_lvd1: u16 = 0x070;
        pub const lvd_lvd2: u16 = 0x071;
        pub const vbatt_tadi: u16 = 0x075;
        pub const cgc_mosc_stop: u16 = 0x076;
        pub const cgc_sosc_stop: u16 = 0x077;
        pub const ulpt0_int: u16 = 0x080;
        pub const ulpt0_compare_a: u16 = 0x081;
        pub const ulpt0_compare_b: u16 = 0x082;
        pub const ulpt1_int: u16 = 0x083;
        pub const ulpt1_compare_a: u16 = 0x084;
        pub const ulpt1_compare_b: u16 = 0x085;
        pub const agt0_int: u16 = 0x086;
        pub const agt0_compare_a: u16 = 0x087;
        pub const agt0_compare_b: u16 = 0x088;
        pub const agt1_int: u16 = 0x089;
        pub const agt1_compare_a: u16 = 0x08A;
        pub const agt1_compare_b: u16 = 0x08B;
        pub const iwdt_underflow: u16 = 0x092;
        pub const wdt0_underflow: u16 = 0x093;
        pub const wdt1_underflow: u16 = 0x094;
        pub const rtc_alarm: u16 = 0x095;
        pub const rtc_period: u16 = 0x096;
        pub const rtc_carry: u16 = 0x097;
        pub const usbfs_fifo_0: u16 = 0x098;
        pub const usbfs_fifo_1: u16 = 0x099;
        pub const usbfs_int: u16 = 0x09A;
        pub const usbfs_resume: u16 = 0x09B;
        pub const iic0_rxi: u16 = 0x09C;
        pub const iic0_txi: u16 = 0x09D;
        pub const iic0_tei: u16 = 0x09E;
        pub const iic0_eri: u16 = 0x09F;
        pub const iic0_wui: u16 = 0x0A0;
        pub const iic1_rxi: u16 = 0x0A1;
        pub const iic1_txi: u16 = 0x0A2;
        pub const iic1_tei: u16 = 0x0A3;
        pub const iic1_eri: u16 = 0x0A4;
        pub const iic2_rxi: u16 = 0x0A6;
        pub const iic2_txi: u16 = 0x0A7;
        pub const iic2_tei: u16 = 0x0A8;
        pub const iic2_eri: u16 = 0x0A9;
        pub const sdhimmc0_accs: u16 = 0x0AB;
        pub const sdhimmc0_sdio: u16 = 0x0AC;
        pub const sdhimmc0_card: u16 = 0x0AD;
        pub const sdhimmc0_dma_req: u16 = 0x0AE;
        pub const sdhimmc1_accs: u16 = 0x0AF;
        pub const sdhimmc1_sdio: u16 = 0x0B0;
        pub const sdhimmc1_card: u16 = 0x0B1;
        pub const sdhimmc1_dma_req: u16 = 0x0B2;
        pub const ssi0_txi: u16 = 0x0B3;
        pub const ssi0_rxi: u16 = 0x0B4;
        pub const ssi0_int: u16 = 0x0B6;
        pub const ssi1_txi: u16 = 0x0B9;
        pub const ssi1_rxi: u16 = 0x0B9;
        pub const ssi1_int: u16 = 0x0BA;
        pub const xspi_err: u16 = 0x0BB;
        pub const xspi_cmp: u16 = 0x0BC;
        pub const xspi1_err: u16 = 0x0BD;
        pub const xspi1_cmp: u16 = 0x0BE;
        pub const pdm_dat0: u16 = 0x0BF;
        pub const pdm_dat1: u16 = 0x0C0;
        pub const pdm_dat2: u16 = 0x0C1;
        pub const pdm_sdet: u16 = 0x0C2;
        pub const pdm_err0: u16 = 0x0C3;
        pub const pdm_err1: u16 = 0x0C4;
        pub const pdm_err2: u16 = 0x0C5;
        pub const acmphs0_int: u16 = 0x0C6;
        pub const acmphs1_int: u16 = 0x0C7;
        pub const acmphs2_int: u16 = 0x0C8;
        pub const acmphs3_int: u16 = 0x0C9;
        pub const elc_software_event_0: u16 = 0x0CC;
        pub const elc_software_event_1: u16 = 0x0CD;
        pub const elc_software_event_2: u16 = 0x0CE;
        pub const elc_software_event_3: u16 = 0x0CF;
        pub const ioport_event_1: u16 = 0x0D0;
        pub const ioport_event_2: u16 = 0x0D1;
        pub const ioport_event_3: u16 = 0x0D2;
        pub const ioport_event_4: u16 = 0x0D3;
        pub const cac_frequency_error: u16 = 0x0D4;
        pub const cac_measurement_end: u16 = 0x0D5;
        pub const cac_overflow: u16 = 0x0D6;
        pub const poeg0_event: u16 = 0x0D7;
        pub const poeg1_event: u16 = 0x0D8;
        pub const poeg2_event: u16 = 0x0D9;
        pub const poeg3_event: u16 = 0x0DA;
        pub const ops_uvw_edge: u16 = 0x180;
        pub const gpt0_capture_compare_a: u16 = 0x181;
        pub const gpt0_capture_compare_b: u16 = 0x182;
        pub const gpt0_compare_c: u16 = 0x183;
        pub const gpt0_compare_d: u16 = 0x184;
        pub const gpt0_compare_e: u16 = 0x185;
        pub const gpt0_compare_f: u16 = 0x186;
        pub const gpt0_counter_overflow: u16 = 0x187;
        pub const gpt0_counter_underflow: u16 = 0x188;
        pub const gpt0_pc: u16 = 0x189;
        pub const gpt1_capture_compare_a: u16 = 0x18A;
        pub const gpt1_capture_compare_b: u16 = 0x18B;
        pub const gpt1_compare_c: u16 = 0x18C;
        pub const gpt1_compare_d: u16 = 0x18D;
        pub const gpt1_compare_e: u16 = 0x18E;
        pub const gpt1_compare_f: u16 = 0x18F;
        pub const gpt1_counter_overflow: u16 = 0x190;
        pub const gpt1_counter_underflow: u16 = 0x191;
        pub const gpt1_pc: u16 = 0x192;
        pub const gpt2_capture_compare_a: u16 = 0x193;
        pub const gpt2_capture_compare_b: u16 = 0x194;
        pub const gpt2_compare_c: u16 = 0x195;
        pub const gpt2_compare_d: u16 = 0x196;
        pub const gpt2_compare_e: u16 = 0x197;
        pub const gpt2_compare_f: u16 = 0x198;
        pub const gpt2_counter_overflow: u16 = 0x199;
        pub const gpt2_counter_underflow: u16 = 0x19A;
        pub const gpt2_pc: u16 = 0x19B;
        pub const gpt3_capture_compare_a: u16 = 0x19C;
        pub const gpt3_capture_compare_b: u16 = 0x19D;
        pub const gpt3_compare_c: u16 = 0x19E;
        pub const gpt3_compare_d: u16 = 0x19F;
        pub const gpt3_compare_e: u16 = 0x1A0;
        pub const gpt3_compare_f: u16 = 0x1A1;
        pub const gpt3_counter_overflow: u16 = 0x1A2;
        pub const gpt3_counter_underflow: u16 = 0x1A3;
        pub const gpt3_pc: u16 = 0x1A4;
        pub const gpt4_capture_compare_a: u16 = 0x1A5;
        pub const gpt4_capture_compare_b: u16 = 0x1A6;
        pub const gpt4_compare_c: u16 = 0x1A7;
        pub const gpt4_compare_d: u16 = 0x1A8;
        pub const gpt4_compare_e: u16 = 0x1A9;
        pub const gpt4_compare_f: u16 = 0x1AA;
        pub const gpt4_counter_overflow: u16 = 0x1AB;
        pub const gpt4_counter_underflow: u16 = 0x1AC;
        pub const gpt5_capture_compare_a: u16 = 0x1AE;
        pub const gpt5_capture_compare_b: u16 = 0x1AF;
        pub const gpt5_compare_c: u16 = 0x1B0;
        pub const gpt5_compare_d: u16 = 0x1B1;
        pub const gpt5_compare_e: u16 = 0x1B2;
        pub const gpt5_compare_f: u16 = 0x1B3;
        pub const gpt5_counter_overflow: u16 = 0x1B4;
        pub const gpt5_counter_underflow: u16 = 0x1B5;
        pub const gpt6_capture_compare_a: u16 = 0x1B7;
        pub const gpt6_capture_compare_b: u16 = 0x1B8;
        pub const gpt6_compare_c: u16 = 0x1B9;
        pub const gpt6_compare_d: u16 = 0x1BA;
        pub const gpt6_compare_e: u16 = 0x1BB;
        pub const gpt6_compare_f: u16 = 0x1BC;
        pub const gpt6_counter_overflow: u16 = 0x1BD;
        pub const gpt6_counter_underflow: u16 = 0x1BE;
        pub const gpt7_capture_compare_a: u16 = 0x1C0;
        pub const gpt7_capture_compare_b: u16 = 0x1C1;
        pub const gpt7_compare_c: u16 = 0x1C2;
        pub const gpt7_compare_d: u16 = 0x1C3;
        pub const gpt7_compare_e: u16 = 0x1C4;
        pub const gpt7_compare_f: u16 = 0x1C5;
        pub const gpt7_counter_overflow: u16 = 0x1C6;
        pub const gpt7_counter_underflow: u16 = 0x1C7;
        pub const gpt8_capture_compare_a: u16 = 0x1C9;
        pub const gpt8_capture_compare_b: u16 = 0x1CA;
        pub const gpt8_compare_c: u16 = 0x1CB;
        pub const gpt8_compare_d: u16 = 0x1CC;
        pub const gpt8_compare_e: u16 = 0x1CD;
        pub const gpt8_compare_f: u16 = 0x1CE;
        pub const gpt8_counter_overflow: u16 = 0x1CF;
        pub const gpt8_counter_underflow: u16 = 0x1D0;
        pub const gpt9_capture_compare_a: u16 = 0x1D2;
        pub const gpt9_capture_compare_b: u16 = 0x1D3;
        pub const gpt9_compare_c: u16 = 0x1D4;
        pub const gpt9_compare_d: u16 = 0x1D5;
        pub const gpt9_compare_e: u16 = 0x1D6;
        pub const gpt9_compare_f: u16 = 0x1D7;
        pub const gpt9_counter_overflow: u16 = 0x1D8;
        pub const gpt9_counter_underflow: u16 = 0x1D9;
        pub const gpt10_capture_compare_a: u16 = 0x1DB;
        pub const gpt10_capture_compare_b: u16 = 0x1DC;
        pub const gpt10_compare_c: u16 = 0x1DD;
        pub const gpt10_compare_d: u16 = 0x1DE;
        pub const gpt10_compare_e: u16 = 0x1DF;
        pub const gpt10_compare_f: u16 = 0x1E0;
        pub const gpt10_counter_overflow: u16 = 0x1E1;
        pub const gpt10_counter_underflow: u16 = 0x1E2;
        pub const gpt10_pc: u16 = 0x1E3;
        pub const gpt11_capture_compare_a: u16 = 0x1E4;
        pub const gpt11_capture_compare_b: u16 = 0x1E5;
        pub const gpt11_compare_c: u16 = 0x1E6;
        pub const gpt11_compare_d: u16 = 0x1E7;
        pub const gpt11_compare_e: u16 = 0x1E8;
        pub const gpt11_compare_f: u16 = 0x1E9;
        pub const gpt11_counter_overflow: u16 = 0x1EA;
        pub const gpt11_counter_underflow: u16 = 0x1EB;
        pub const gpt11_pc: u16 = 0x1EC;
        pub const gpt12_capture_compare_a: u16 = 0x1ED;
        pub const gpt12_capture_compare_b: u16 = 0x1EE;
        pub const gpt12_compare_c: u16 = 0x1EF;
        pub const gpt12_compare_d: u16 = 0x1F0;
        pub const gpt12_compare_e: u16 = 0x1F1;
        pub const gpt12_compare_f: u16 = 0x1F2;
        pub const gpt12_counter_overflow: u16 = 0x1F3;
        pub const gpt12_counter_underflow: u16 = 0x1F4;
        pub const gpt12_pc: u16 = 0x1F5;
        pub const gpt13_capture_compare_a: u16 = 0x1F6;
        pub const gpt13_capture_compare_b: u16 = 0x1F7;
        pub const gpt13_compare_c: u16 = 0x1F8;
        pub const gpt13_compare_d: u16 = 0x1F9;
        pub const gpt13_compare_e: u16 = 0x1FA;
        pub const gpt13_compare_f: u16 = 0x1FB;
        pub const gpt13_counter_overflow: u16 = 0x1FC;
        pub const gpt13_counter_underflow: u16 = 0x1FD;
        pub const gpt13_pc: u16 = 0x1FE;
        pub const ether_fwei: u16 = 0x29A;
        pub const ether_caei: u16 = 0x29B;
        pub const ether_gwei: u16 = 0x29C;
        pub const ether_eaei0: u16 = 0x29D;
        pub const ether_eaei1: u16 = 0x29E;
        pub const ether_ptpsi0: u16 = 0x29F;
        pub const ether_ptpsi1: u16 = 0x2A0;
        pub const ether_fwsi: u16 = 0x2A1;
        pub const ether_swsi: u16 = 0x2A2;
        pub const ether_cami: u16 = 0x2A3;
        pub const ether_easi0: u16 = 0x2A4;
        pub const ether_easi1: u16 = 0x2A5;
        pub const ether_gwdi0: u16 = 0x2A6;
        pub const ether_gwdi1: u16 = 0x2A7;
        pub const ether_gwdi2: u16 = 0x2A8;
        pub const ether_gwdi3: u16 = 0x2A9;
        pub const ether_gwdi4: u16 = 0x2AA;
        pub const ether_gwdi5: u16 = 0x2AB;
        pub const ether_gwdi6: u16 = 0x2AC;
        pub const ether_gwdi7: u16 = 0x2AD;
        pub const ether_tsdi0: u16 = 0x2AE;
        pub const ether_tsdi1: u16 = 0x2AF;
        pub const ether_mdio0: u16 = 0x2B0;
        pub const ether_mdio1: u16 = 0x2B1;
        pub const ether_rmpi0: u16 = 0x2B2;
        pub const ether_rmpi1: u16 = 0x2B3;
        pub const gptp_ptpout0: u16 = 0x2B4;
        pub const gptp_ptpout1: u16 = 0x2B5;
        pub const gptp_ptpout2: u16 = 0x2B6;
        pub const gptp_ptpout3: u16 = 0x2B7;
        pub const gptp0_match: u16 = 0x2B8;
        pub const gptp1_match: u16 = 0x2B9;
        pub const usbhs_fifo_0: u16 = 0x2C1;
        pub const usbhs_fifo_1: u16 = 0x2C2;
        pub const usbhs_usb_int_resume: u16 = 0x2C3;
        pub const sci0_rxi: u16 = 0x2C4;
        pub const sci0_txi: u16 = 0x2C5;
        pub const sci0_tei: u16 = 0x2C6;
        pub const sci0_eri: u16 = 0x2C7;
        pub const sci0_aed: u16 = 0x2C8;
        pub const sci0_bfd: u16 = 0x2C9;
        pub const sci0_am: u16 = 0x2CA;
        pub const sci1_rxi: u16 = 0x2CB;
        pub const sci1_txi: u16 = 0x2CC;
        pub const sci1_tei: u16 = 0x2CD;
        pub const sci1_eri: u16 = 0x2CE;
        pub const sci1_aed: u16 = 0x2CF;
        pub const sci1_bfd: u16 = 0x2D0;
        pub const sci1_am: u16 = 0x2D1;
        pub const sci2_rxi: u16 = 0x2D2;
        pub const sci2_txi: u16 = 0x2D3;
        pub const sci2_tei: u16 = 0x2D4;
        pub const sci2_eri: u16 = 0x2D5;
        pub const sci2_aed: u16 = 0x2D6;
        pub const sci2_bfd: u16 = 0x2D7;
        pub const sci2_am: u16 = 0x2D8;
        pub const sci3_rxi: u16 = 0x2D9;
        pub const sci3_txi: u16 = 0x2DA;
        pub const sci3_tei: u16 = 0x2DB;
        pub const sci3_eri: u16 = 0x2DC;
        pub const sci3_aed: u16 = 0x2DD;
        pub const sci3_bfd: u16 = 0x2DE;
        pub const sci3_am: u16 = 0x2DF;
        pub const sci4_rxi: u16 = 0x2E0;
        pub const sci4_txi: u16 = 0x2E1;
        pub const sci4_tei: u16 = 0x2E2;
        pub const sci4_eri: u16 = 0x2E3;
        pub const sci4_aed: u16 = 0x2E4;
        pub const sci4_bfd: u16 = 0x2E5;
        pub const sci4_am: u16 = 0x2E6;
        pub const sci5_rxi: u16 = 0x2E7;
        pub const sci5_txi: u16 = 0x2E8;
        pub const sci5_tei: u16 = 0x2E9;
        pub const sci5_eri: u16 = 0x2EA;
        pub const sci5_aed: u16 = 0x2EB;
        pub const sci5_bfd: u16 = 0x2EC;
        pub const sci5_am: u16 = 0x2ED;
        pub const sci6_rxi: u16 = 0x2EE;
        pub const sci6_txi: u16 = 0x2EF;
        pub const sci6_tei: u16 = 0x2F0;
        pub const sci6_eri: u16 = 0x2F1;
        pub const sci6_aed: u16 = 0x2F2;
        pub const sci6_bfd: u16 = 0x2F3;
        pub const sci6_am: u16 = 0x2F4;
        pub const sci7_rxi: u16 = 0x2F5;
        pub const sci7_txi: u16 = 0x2F6;
        pub const sci7_tei: u16 = 0x2F7;
        pub const sci7_eri: u16 = 0x2F8;
        pub const sci7_aed: u16 = 0x2F9;
        pub const sci7_bfd: u16 = 0x2FA;
        pub const sci7_am: u16 = 0x2FB;
        pub const sci8_rxi: u16 = 0x2FC;
        pub const sci8_txi: u16 = 0x2FD;
        pub const sci8_tei: u16 = 0x2FE;
        pub const sci8_eri: u16 = 0x2FF;
        pub const sci8_aed: u16 = 0x300;
        pub const sci8_bfd: u16 = 0x301;
        pub const sci8_am: u16 = 0x302;
        pub const sci9_rxi: u16 = 0x303;
        pub const sci9_txi: u16 = 0x304;
        pub const sci9_tei: u16 = 0x305;
        pub const sci9_eri: u16 = 0x306;
        pub const sci9_aed: u16 = 0x307;
        pub const sci9_bfd: u16 = 0x308;
        pub const sci9_am: u16 = 0x309;
        pub const sci10_rxi: u16 = 0x30A;
        pub const sci10_txi: u16 = 0x30B;
        pub const sci10_tei: u16 = 0x30C;
        pub const sci10_eri: u16 = 0x30D;
        pub const sci10_aed: u16 = 0x30E;
        pub const sci10_bfd: u16 = 0x30F;
        pub const sci10_am: u16 = 0x310;
        pub const sci11_rxi: u16 = 0x311;
        pub const sci11_txi: u16 = 0x312;
        pub const sci11_tei: u16 = 0x313;
        pub const sci11_eri: u16 = 0x314;
        pub const sci11_aed: u16 = 0x315;
        pub const sci11_bfd: u16 = 0x316;
        pub const sci11_am: u16 = 0x317;
        pub const spi0_rxi: u16 = 0x318;
        pub const spi0_txi: u16 = 0x319;
        pub const spi0_idle: u16 = 0x31A;
        pub const spi0_eri: u16 = 0x31B;
        pub const spi0_tei: u16 = 0x31C;
        pub const spi1_rxi: u16 = 0x31D;
        pub const spi1_txi: u16 = 0x31E;
        pub const spi1_idle: u16 = 0x31F;
        pub const spi1_eri: u16 = 0x320;
        pub const spi1_tei: u16 = 0x321;
        pub const can_rxf: u16 = 0x322;
        pub const can_glerr: u16 = 0x323;
        pub const can0_dmareq0: u16 = 0x324;
        pub const can0_dmareq1: u16 = 0x325;
        pub const can1_dmareq0: u16 = 0x328;
        pub const can1_dmareq1: u16 = 0x329;
        pub const can0_tx: u16 = 0x32C;
        pub const can0_cherr: u16 = 0x32D;
        pub const can0_comfrx: u16 = 0x32E;
        pub const can0_cf_dmareq: u16 = 0x32F;
        pub const can0_rxmb: u16 = 0x330;
        pub const can1_tx: u16 = 0x331;
        pub const can1_cherr: u16 = 0x332;
        pub const can1_comfrx: u16 = 0x333;
        pub const can1_cf_dmareq: u16 = 0x334;
        pub const can1_rxmb: u16 = 0x335;
        pub const can0_mram_eri: u16 = 0x338;
        pub const can1_mram_eri: u16 = 0x339;
        pub const i3c0_response: u16 = 0x33A;
        pub const i3c0_command: u16 = 0x33B;
        pub const i3c0_ibi: u16 = 0x33C;
        pub const i3c0_rx: u16 = 0x33D;
        pub const iicb0_rxi: u16 = 0x33D;
        pub const i3c0_tx: u16 = 0x33E;
        pub const iicb0_txi: u16 = 0x33E;
        pub const i3c0_rcv_status: u16 = 0x33F;
        pub const i3c0_hresp: u16 = 0x340;
        pub const i3c0_hcmd: u16 = 0x341;
        pub const i3c0_hrx: u16 = 0x342;
        pub const i3c0_htx: u16 = 0x343;
        pub const i3c0_tend: u16 = 0x344;
        pub const iicb0_tei: u16 = 0x344;
        pub const i3c0_eei: u16 = 0x345;
        pub const iicb0_eri: u16 = 0x345;
        pub const i3c0_stev: u16 = 0x346;
        pub const i3c0_mrefovf: u16 = 0x347;
        pub const i3c0_mrefcpt: u16 = 0x348;
        pub const i3c0_amev: u16 = 0x349;
        pub const i3c0_wu: u16 = 0x34A;
        pub const adc_limclpi: u16 = 0x34B;
        pub const adc_fifoovf: u16 = 0x34C;
        pub const adc_adi0: u16 = 0x34D;
        pub const adc_adi1: u16 = 0x34E;
        pub const adc_adi2: u16 = 0x34F;
        pub const adc_adi3: u16 = 0x350;
        pub const adc_adi4: u16 = 0x351;
        pub const adc_adi5: u16 = 0x352;
        pub const adc_adi6: u16 = 0x353;
        pub const adc_adi7: u16 = 0x354;
        pub const adc_adi8: u16 = 0x355;
        pub const adc_fiforeq0: u16 = 0x356;
        pub const adc_fiforeq1: u16 = 0x357;
        pub const adc_fiforeq2: u16 = 0x358;
        pub const adc_fiforeq3: u16 = 0x359;
        pub const adc_fiforeq4: u16 = 0x35A;
        pub const adc_fiforeq5: u16 = 0x35B;
        pub const adc_fiforeq6: u16 = 0x35C;
        pub const adc_fiforeq7: u16 = 0x35D;
        pub const adc_fiforeq8: u16 = 0x35E;
        pub const adc_cmpi0: u16 = 0x35F;
        pub const adc_cmpi1: u16 = 0x360;
        pub const adc_ccmpm0: u16 = 0x361;
        pub const adc_ccmpum0: u16 = 0x362;
        pub const adc_err0: u16 = 0x363;
        pub const adc_resovf0: u16 = 0x364;
        pub const adc_calreq0: u16 = 0x365;
        pub const adc_calend0: u16 = 0x366;
        pub const adc_cmpi2: u16 = 0x367;
        pub const adc_cmpi3: u16 = 0x368;
        pub const adc_ccmpm1: u16 = 0x369;
        pub const adc_ccmpum1: u16 = 0x36A;
        pub const adc_err1: u16 = 0x36B;
        pub const adc_resovf1: u16 = 0x36C;
        pub const adc_calreq1: u16 = 0x36D;
        pub const adc_calend1: u16 = 0x36E;
        pub const doc_int: u16 = 0x36F;
        pub const rsip_tadi: u16 = 0x371;
        pub const glcdc_line_detect: u16 = 0x382;
        pub const glcdc_underflow_1: u16 = 0x383;
        pub const glcdc_underflow_2: u16 = 0x384;
        pub const drw_int: u16 = 0x385;
        pub const mipidsi_seq0: u16 = 0x388;
        pub const mipidsi_seq1: u16 = 0x389;
        pub const mipidsi_vin1: u16 = 0x38A;
        pub const mipidsi_rcv: u16 = 0x38B;
        pub const mipidsi_ferr: u16 = 0x38C;
        pub const mipidsi_ppi: u16 = 0x38D;
        pub const mipicsi_rx: u16 = 0x38F;
        pub const mipicsi_dl: u16 = 0x390;
        pub const mipicsi_vc: u16 = 0x391;
        pub const mipicsi_pm: u16 = 0x392;
        pub const mipicsi_gst: u16 = 0x393;
        pub const vin_irq: u16 = 0x395;
        pub const vin_err: u16 = 0x396;
        pub const ceu_ceui: u16 = 0x397;
        pub const rtc_periodic: u16 = rtc_period;
        pub const usbhs_int_resume: u16 = usbhs_usb_int_resume;
        pub const can0_rxf: u16 = can_rxf;
        pub const adc_scan_end: u16 = adc_adi0;

        /// External pin interrupt event `ICU_IRQ<n>` (`n` in `0..31`).
        pub fn icuIrq(n: u8) ?u16 {
            if (n >= 32) return null;
            return icu_irq0 + n;
        }

        /// DMAC0 channel interrupt event `DMAC<ch>_INT` (`ch` in `0..7`).
        pub fn dmac0Int(ch: u8) ?u16 {
            if (ch >= 8) return null;
            return dmac0_int + ch;
        }

        /// DMAC1 channel interrupt event `DMAC1<ch>_INT` (`ch` in `0..7`).
        pub fn dmac1Int(ch: u8) ?u16 {
            if (ch >= 8) return null;
            return dmac10_int + ch;
        }
    };

    /// RA8P1-only ELC/ICU events (Ethos-U55 NPU, `R01UH1064EJ0130` /
    /// FSP `ra8p1/bsp_elc.h`). All other RA8P1 events match `events.ra8`.
    pub const ra8p1 = struct {
        pub const npu_irq: u16 = 0x067;
    };

    /// Single-core RA8E1 (`R01UH1129EJ0110` Table 13.4 / FSP `ra8e1/bsp_elc.h`).
    pub const ra8e1 = struct {
        pub const none: u16 = 0x000;
        pub const icu_irq0: u16 = 0x001;
        pub const icu_irq1: u16 = 0x002;
        pub const icu_irq2: u16 = 0x003;
        pub const icu_irq3: u16 = 0x004;
        pub const icu_irq4: u16 = 0x005;
        pub const icu_irq5: u16 = 0x006;
        pub const icu_irq6: u16 = 0x007;
        pub const icu_irq7: u16 = 0x008;
        pub const icu_irq8: u16 = 0x009;
        pub const icu_irq9: u16 = 0x00A;
        pub const icu_irq10: u16 = 0x00B;
        pub const icu_irq11: u16 = 0x00C;
        pub const icu_irq12: u16 = 0x00D;
        pub const icu_irq13: u16 = 0x00E;
        pub const icu_irq14: u16 = 0x00F;
        pub const icu_irq15: u16 = 0x010;
        pub const dmac0_int: u16 = 0x011;
        pub const dmac1_int: u16 = 0x012;
        pub const dmac2_int: u16 = 0x013;
        pub const dmac3_int: u16 = 0x014;
        pub const dmac4_int: u16 = 0x015;
        pub const dmac5_int: u16 = 0x016;
        pub const dmac6_int: u16 = 0x017;
        pub const dmac7_int: u16 = 0x018;
        pub const dtc_end: u16 = 0x021;
        pub const dtc_complete: u16 = 0x022;
        pub const dma_transerr: u16 = 0x027;
        pub const dbg_ctiirq0: u16 = 0x029;
        pub const dbg_ctiirq1: u16 = 0x02A;
        pub const dbg_jbrxi: u16 = 0x02B;
        pub const fcu_fiferr: u16 = 0x030;
        pub const fcu_frdyi: u16 = 0x031;
        pub const lvd_lvd1: u16 = 0x038;
        pub const lvd_lvd2: u16 = 0x039;
        pub const vbatt_tadi: u16 = 0x03D;
        pub const cgc_mosc_stop: u16 = 0x03E;
        pub const ulpt0_int: u16 = 0x040;
        pub const ulpt0_compare_a: u16 = 0x041;
        pub const ulpt0_compare_b: u16 = 0x042;
        pub const ulpt1_int: u16 = 0x043;
        pub const ulpt1_compare_a: u16 = 0x044;
        pub const ulpt1_compare_b: u16 = 0x045;
        pub const agt0_int: u16 = 0x046;
        pub const agt0_compare_a: u16 = 0x047;
        pub const agt0_compare_b: u16 = 0x048;
        pub const agt1_int: u16 = 0x049;
        pub const agt1_compare_a: u16 = 0x04A;
        pub const agt1_compare_b: u16 = 0x04B;
        pub const iwdt_underflow: u16 = 0x052;
        pub const wdt0_underflow: u16 = 0x053;
        pub const rtc_alarm: u16 = 0x055;
        pub const rtc_period: u16 = 0x056;
        pub const rtc_carry: u16 = 0x057;
        pub const usbfs_fifo_0: u16 = 0x058;
        pub const usbfs_fifo_1: u16 = 0x059;
        pub const usbfs_int: u16 = 0x05A;
        pub const usbfs_resume: u16 = 0x05B;
        pub const iic0_rxi: u16 = 0x05C;
        pub const iic0_txi: u16 = 0x05D;
        pub const iic0_tei: u16 = 0x05E;
        pub const iic0_eri: u16 = 0x05F;
        pub const iic0_wui: u16 = 0x060;
        pub const iic1_rxi: u16 = 0x061;
        pub const iic1_txi: u16 = 0x062;
        pub const iic1_tei: u16 = 0x063;
        pub const iic1_eri: u16 = 0x064;
        pub const ssi0_txi: u16 = 0x073;
        pub const ssi0_rxi: u16 = 0x074;
        pub const ssi0_int: u16 = 0x076;
        pub const ssi1_txi: u16 = 0x079;
        pub const ssi1_rxi: u16 = 0x079;
        pub const ssi1_int: u16 = 0x07A;
        pub const acmphs0_int: u16 = 0x07B;
        pub const acmphs1_int: u16 = 0x07C;
        pub const elc_software_event_0: u16 = 0x083;
        pub const elc_software_event_1: u16 = 0x084;
        pub const ioport_event_1: u16 = 0x088;
        pub const ioport_event_2: u16 = 0x089;
        pub const ioport_event_3: u16 = 0x08A;
        pub const ioport_event_4: u16 = 0x08B;
        pub const cac_frequency_error: u16 = 0x08C;
        pub const cac_measurement_end: u16 = 0x08D;
        pub const cac_overflow: u16 = 0x08E;
        pub const poeg0_event: u16 = 0x08F;
        pub const poeg1_event: u16 = 0x090;
        pub const poeg2_event: u16 = 0x091;
        pub const poeg3_event: u16 = 0x092;
        pub const gpt0_capture_compare_a: u16 = 0x0A1;
        pub const gpt0_capture_compare_b: u16 = 0x0A2;
        pub const gpt0_compare_c: u16 = 0x0A3;
        pub const gpt0_compare_d: u16 = 0x0A4;
        pub const gpt0_compare_e: u16 = 0x0A5;
        pub const gpt0_compare_f: u16 = 0x0A6;
        pub const gpt0_counter_overflow: u16 = 0x0A7;
        pub const gpt0_counter_underflow: u16 = 0x0A8;
        pub const gpt0_pc: u16 = 0x0A9;
        pub const gpt1_capture_compare_a: u16 = 0x0AA;
        pub const gpt1_capture_compare_b: u16 = 0x0AB;
        pub const gpt1_compare_c: u16 = 0x0AC;
        pub const gpt1_compare_d: u16 = 0x0AD;
        pub const gpt1_compare_e: u16 = 0x0AE;
        pub const gpt1_compare_f: u16 = 0x0AF;
        pub const gpt1_counter_overflow: u16 = 0x0B0;
        pub const gpt1_counter_underflow: u16 = 0x0B1;
        pub const gpt1_pc: u16 = 0x0B2;
        pub const gpt2_capture_compare_a: u16 = 0x0B3;
        pub const gpt2_capture_compare_b: u16 = 0x0B4;
        pub const gpt2_compare_c: u16 = 0x0B5;
        pub const gpt2_compare_d: u16 = 0x0B6;
        pub const gpt2_compare_e: u16 = 0x0B7;
        pub const gpt2_compare_f: u16 = 0x0B8;
        pub const gpt2_counter_overflow: u16 = 0x0B9;
        pub const gpt2_counter_underflow: u16 = 0x0BA;
        pub const gpt2_pc: u16 = 0x0BB;
        pub const gpt3_capture_compare_a: u16 = 0x0BC;
        pub const gpt3_capture_compare_b: u16 = 0x0BD;
        pub const gpt3_compare_c: u16 = 0x0BE;
        pub const gpt3_compare_d: u16 = 0x0BF;
        pub const gpt3_compare_e: u16 = 0x0C0;
        pub const gpt3_compare_f: u16 = 0x0C1;
        pub const gpt3_counter_overflow: u16 = 0x0C2;
        pub const gpt3_counter_underflow: u16 = 0x0C3;
        pub const gpt3_pc: u16 = 0x0C4;
        pub const gpt4_capture_compare_a: u16 = 0x0C5;
        pub const gpt4_capture_compare_b: u16 = 0x0C6;
        pub const gpt4_compare_c: u16 = 0x0C7;
        pub const gpt4_compare_d: u16 = 0x0C8;
        pub const gpt4_compare_e: u16 = 0x0C9;
        pub const gpt4_compare_f: u16 = 0x0CA;
        pub const gpt4_counter_overflow: u16 = 0x0CB;
        pub const gpt4_counter_underflow: u16 = 0x0CC;
        pub const gpt5_capture_compare_a: u16 = 0x0CE;
        pub const gpt5_capture_compare_b: u16 = 0x0CF;
        pub const gpt5_compare_c: u16 = 0x0D0;
        pub const gpt5_compare_d: u16 = 0x0D1;
        pub const gpt5_compare_e: u16 = 0x0D2;
        pub const gpt5_compare_f: u16 = 0x0D3;
        pub const gpt5_counter_overflow: u16 = 0x0D4;
        pub const gpt5_counter_underflow: u16 = 0x0D5;
        pub const gpt10_capture_compare_a: u16 = 0x0FB;
        pub const gpt10_capture_compare_b: u16 = 0x0FC;
        pub const gpt10_compare_c: u16 = 0x0FD;
        pub const gpt10_compare_d: u16 = 0x0FE;
        pub const gpt10_compare_e: u16 = 0x0FF;
        pub const gpt10_compare_f: u16 = 0x100;
        pub const gpt10_counter_overflow: u16 = 0x101;
        pub const gpt10_counter_underflow: u16 = 0x102;
        pub const gpt10_pc: u16 = 0x103;
        pub const gpt11_capture_compare_a: u16 = 0x104;
        pub const gpt11_capture_compare_b: u16 = 0x105;
        pub const gpt11_compare_c: u16 = 0x106;
        pub const gpt11_compare_d: u16 = 0x107;
        pub const gpt11_compare_e: u16 = 0x108;
        pub const gpt11_compare_f: u16 = 0x109;
        pub const gpt11_counter_overflow: u16 = 0x10A;
        pub const gpt11_counter_underflow: u16 = 0x10B;
        pub const gpt12_capture_compare_a: u16 = 0x10D;
        pub const gpt12_capture_compare_b: u16 = 0x10E;
        pub const gpt12_compare_c: u16 = 0x10F;
        pub const gpt12_compare_d: u16 = 0x110;
        pub const gpt12_compare_e: u16 = 0x111;
        pub const gpt12_compare_f: u16 = 0x112;
        pub const gpt12_counter_overflow: u16 = 0x113;
        pub const gpt12_counter_underflow: u16 = 0x114;
        pub const gpt13_capture_compare_a: u16 = 0x116;
        pub const gpt13_capture_compare_b: u16 = 0x117;
        pub const gpt13_compare_c: u16 = 0x118;
        pub const gpt13_compare_d: u16 = 0x119;
        pub const gpt13_compare_e: u16 = 0x11A;
        pub const gpt13_compare_f: u16 = 0x11B;
        pub const gpt13_counter_overflow: u16 = 0x11C;
        pub const gpt13_counter_underflow: u16 = 0x11D;
        pub const edmac0_eint: u16 = 0x120;
        pub const sci0_rxi: u16 = 0x124;
        pub const sci0_txi: u16 = 0x125;
        pub const sci0_tei: u16 = 0x126;
        pub const sci0_eri: u16 = 0x127;
        pub const sci0_aed: u16 = 0x128;
        pub const sci0_bfd: u16 = 0x129;
        pub const sci0_am: u16 = 0x12A;
        pub const sci1_rxi: u16 = 0x12B;
        pub const sci1_txi: u16 = 0x12C;
        pub const sci1_tei: u16 = 0x12D;
        pub const sci1_eri: u16 = 0x12E;
        pub const sci1_aed: u16 = 0x12F;
        pub const sci1_bfd: u16 = 0x130;
        pub const sci1_am: u16 = 0x131;
        pub const sci2_rxi: u16 = 0x132;
        pub const sci2_txi: u16 = 0x133;
        pub const sci2_tei: u16 = 0x134;
        pub const sci2_eri: u16 = 0x135;
        pub const sci2_am: u16 = 0x138;
        pub const sci3_rxi: u16 = 0x139;
        pub const sci3_txi: u16 = 0x13A;
        pub const sci3_tei: u16 = 0x13B;
        pub const sci3_eri: u16 = 0x13C;
        pub const sci3_am: u16 = 0x13F;
        pub const sci4_rxi: u16 = 0x140;
        pub const sci4_txi: u16 = 0x141;
        pub const sci4_tei: u16 = 0x142;
        pub const sci4_eri: u16 = 0x143;
        pub const sci4_am: u16 = 0x146;
        pub const sci9_rxi: u16 = 0x163;
        pub const sci9_txi: u16 = 0x164;
        pub const sci9_tei: u16 = 0x165;
        pub const sci9_eri: u16 = 0x166;
        pub const sci9_am: u16 = 0x169;
        pub const spi0_rxi: u16 = 0x178;
        pub const spi0_txi: u16 = 0x179;
        pub const spi0_idle: u16 = 0x17A;
        pub const spi0_eri: u16 = 0x17B;
        pub const spi0_tei: u16 = 0x17C;
        pub const spi1_rxi: u16 = 0x17D;
        pub const spi1_txi: u16 = 0x17E;
        pub const spi1_idle: u16 = 0x17F;
        pub const spi1_eri: u16 = 0x180;
        pub const spi1_tei: u16 = 0x181;
        pub const xspi_err: u16 = 0x182;
        pub const xspi_cmp: u16 = 0x183;
        pub const can_rxf: u16 = 0x185;
        pub const can_glerr: u16 = 0x186;
        pub const can0_dmareq0: u16 = 0x187;
        pub const can0_dmareq1: u16 = 0x188;
        pub const can1_dmareq0: u16 = 0x18B;
        pub const can1_dmareq1: u16 = 0x18C;
        pub const can0_tx: u16 = 0x18F;
        pub const can0_cherr: u16 = 0x190;
        pub const can0_comfrx: u16 = 0x191;
        pub const can0_cf_dmareq: u16 = 0x192;
        pub const can0_rxmb: u16 = 0x193;
        pub const can1_tx: u16 = 0x194;
        pub const can1_cherr: u16 = 0x195;
        pub const can1_comfrx: u16 = 0x196;
        pub const can1_cf_dmareq: u16 = 0x197;
        pub const can1_rxmb: u16 = 0x198;
        pub const can0_mram_eri: u16 = 0x19B;
        pub const can1_mram_eri: u16 = 0x19C;
        pub const adc0_scan_end: u16 = 0x1AE;
        pub const adc0_scan_end_b: u16 = 0x1AF;
        pub const adc0_window_a: u16 = 0x1B0;
        pub const adc0_window_b: u16 = 0x1B1;
        pub const adc0_compare_match: u16 = 0x1B2;
        pub const adc0_compare_mismatch: u16 = 0x1B3;
        pub const adc1_scan_end: u16 = 0x1B4;
        pub const adc1_scan_end_b: u16 = 0x1B5;
        pub const adc1_window_a: u16 = 0x1B6;
        pub const adc1_window_b: u16 = 0x1B7;
        pub const adc1_compare_match: u16 = 0x1B8;
        pub const adc1_compare_mismatch: u16 = 0x1B9;
        pub const doc_int: u16 = 0x1BA;
        pub const rsip_tadi: u16 = 0x1BC;
        pub const ceu_ceui: u16 = 0x1DA;
        pub const rtc_periodic: u16 = rtc_period;
        pub const can0_rxf: u16 = can_rxf;

        /// External pin interrupt event `ICU_IRQ<n>` (`n` in `0..15`).
        pub fn icuIrq(n: u8) ?u16 {
            if (n >= 16) return null;
            return icu_irq0 + n;
        }

        /// DMAC0 channel interrupt event `DMAC<ch>_INT` (`ch` in `0..7`).
        pub fn dmacInt(ch: u8) ?u16 {
            if (ch >= 8) return null;
            return dmac0_int + ch;
        }
    };

    /// Single-core RA4T1 (`R01UH0999EJ0140` Table 12.4 / FSP `ra4t1/bsp_elc.h`).
    pub const ra4t1 = struct {
        pub const none: u16 = 0x000;
        pub const icu_irq0: u16 = 0x001;
        pub const icu_irq1: u16 = 0x002;
        pub const icu_irq2: u16 = 0x003;
        pub const icu_irq3: u16 = 0x004;
        pub const icu_irq4: u16 = 0x005;
        pub const icu_irq5: u16 = 0x006;
        pub const icu_irq6: u16 = 0x007;
        pub const icu_irq7: u16 = 0x008;
        pub const icu_irq8: u16 = 0x009;
        pub const icu_irq9: u16 = 0x00A;
        pub const icu_irq10: u16 = 0x00B;
        pub const icu_irq11: u16 = 0x00C;
        pub const icu_irq12: u16 = 0x00D;
        pub const icu_irq13: u16 = 0x00E;
        pub const icu_irq14: u16 = 0x00F;
        pub const dmac0_int: u16 = 0x020;
        pub const dmac1_int: u16 = 0x021;
        pub const dmac2_int: u16 = 0x022;
        pub const dmac3_int: u16 = 0x023;
        pub const dmac4_int: u16 = 0x024;
        pub const dmac5_int: u16 = 0x025;
        pub const dmac6_int: u16 = 0x026;
        pub const dmac7_int: u16 = 0x027;
        pub const dtc_complete: u16 = 0x029;
        pub const dma_transerr: u16 = 0x02B;
        pub const icu_snooze_cancel: u16 = 0x02D;
        pub const fcu_fiferr: u16 = 0x030;
        pub const fcu_frdyi: u16 = 0x031;
        pub const lvd_lvd1: u16 = 0x038;
        pub const lvd_lvd2: u16 = 0x039;
        pub const cgc_mosc_stop: u16 = 0x03B;
        pub const lpm_snooze_request: u16 = 0x03C;
        pub const agt0_int: u16 = 0x040;
        pub const agt0_compare_a: u16 = 0x041;
        pub const agt0_compare_b: u16 = 0x042;
        pub const agt1_int: u16 = 0x043;
        pub const agt1_compare_a: u16 = 0x044;
        pub const agt1_compare_b: u16 = 0x045;
        pub const iwdt_underflow: u16 = 0x052;
        pub const wdt_underflow: u16 = 0x053;
        pub const can_rxf: u16 = 0x059;
        pub const can_glerr: u16 = 0x05A;
        pub const can_dmareq0: u16 = 0x05B;
        pub const can_dmareq1: u16 = 0x05C;
        pub const can0_tx: u16 = 0x063;
        pub const can0_cherr: u16 = 0x064;
        pub const can0_comfrx: u16 = 0x065;
        pub const can0_cf_dmareq: u16 = 0x066;
        pub const can0_rxmb: u16 = 0x067;
        pub const acmphs0_int: u16 = 0x08E;
        pub const acmphs1_int: u16 = 0x08F;
        pub const acmphs2_int: u16 = 0x090;
        pub const cac_frequency_error: u16 = 0x09E;
        pub const cac_measurement_end: u16 = 0x09F;
        pub const cac_overflow: u16 = 0x0A0;
        pub const ioport_event_1: u16 = 0x0B1;
        pub const ioport_event_2: u16 = 0x0B2;
        pub const ioport_event_3: u16 = 0x0B3;
        pub const ioport_event_4: u16 = 0x0B4;
        pub const elc_software_event_0: u16 = 0x0B5;
        pub const elc_software_event_1: u16 = 0x0B6;
        pub const poeg0_event: u16 = 0x0B7;
        pub const poeg1_event: u16 = 0x0B8;
        pub const poeg2_event: u16 = 0x0B9;
        pub const poeg3_event: u16 = 0x0BA;
        pub const gpt0_capture_compare_a: u16 = 0x0C0;
        pub const gpt0_capture_compare_b: u16 = 0x0C1;
        pub const gpt0_compare_c: u16 = 0x0C2;
        pub const gpt0_compare_d: u16 = 0x0C3;
        pub const gpt0_compare_e: u16 = 0x0C4;
        pub const gpt0_compare_f: u16 = 0x0C5;
        pub const gpt0_counter_overflow: u16 = 0x0C6;
        pub const gpt0_counter_underflow: u16 = 0x0C7;
        pub const gpt0_pc: u16 = 0x0C8;
        pub const gpt0_ad_trig_a: u16 = 0x0C9;
        pub const gpt0_ad_trig_b: u16 = 0x0CA;
        pub const gpt1_capture_compare_a: u16 = 0x0CB;
        pub const gpt1_capture_compare_b: u16 = 0x0CC;
        pub const gpt1_compare_c: u16 = 0x0CD;
        pub const gpt1_compare_d: u16 = 0x0CE;
        pub const gpt1_compare_e: u16 = 0x0CF;
        pub const gpt1_compare_f: u16 = 0x0D0;
        pub const gpt1_counter_overflow: u16 = 0x0D1;
        pub const gpt1_counter_underflow: u16 = 0x0D2;
        pub const gpt1_pc: u16 = 0x0D3;
        pub const gpt1_ad_trig_a: u16 = 0x0D4;
        pub const gpt1_ad_trig_b: u16 = 0x0D5;
        pub const gpt2_capture_compare_a: u16 = 0x0D6;
        pub const gpt2_capture_compare_b: u16 = 0x0D7;
        pub const gpt2_compare_c: u16 = 0x0D8;
        pub const gpt2_compare_d: u16 = 0x0D9;
        pub const gpt2_compare_e: u16 = 0x0DA;
        pub const gpt2_compare_f: u16 = 0x0DB;
        pub const gpt2_counter_overflow: u16 = 0x0DC;
        pub const gpt2_counter_underflow: u16 = 0x0DD;
        pub const gpt2_ad_trig_a: u16 = 0x0DF;
        pub const gpt2_ad_trig_b: u16 = 0x0E0;
        pub const gpt3_capture_compare_a: u16 = 0x0E1;
        pub const gpt3_capture_compare_b: u16 = 0x0E2;
        pub const gpt3_compare_c: u16 = 0x0E3;
        pub const gpt3_compare_d: u16 = 0x0E4;
        pub const gpt3_compare_e: u16 = 0x0E5;
        pub const gpt3_compare_f: u16 = 0x0E6;
        pub const gpt3_counter_overflow: u16 = 0x0E7;
        pub const gpt3_counter_underflow: u16 = 0x0E8;
        pub const gpt3_ad_trig_a: u16 = 0x0EA;
        pub const gpt3_ad_trig_b: u16 = 0x0EB;
        pub const gpt4_capture_compare_a: u16 = 0x0EC;
        pub const gpt4_capture_compare_b: u16 = 0x0ED;
        pub const gpt4_compare_c: u16 = 0x0EE;
        pub const gpt4_compare_d: u16 = 0x0EF;
        pub const gpt4_compare_e: u16 = 0x0F0;
        pub const gpt4_compare_f: u16 = 0x0F1;
        pub const gpt4_counter_overflow: u16 = 0x0F2;
        pub const gpt4_counter_underflow: u16 = 0x0F3;
        pub const gpt4_pc: u16 = 0x0F4;
        pub const gpt4_ad_trig_a: u16 = 0x0F5;
        pub const gpt4_ad_trig_b: u16 = 0x0F6;
        pub const gpt5_capture_compare_a: u16 = 0x0F7;
        pub const gpt5_capture_compare_b: u16 = 0x0F8;
        pub const gpt5_compare_c: u16 = 0x0F9;
        pub const gpt5_compare_d: u16 = 0x0FA;
        pub const gpt5_compare_e: u16 = 0x0FB;
        pub const gpt5_compare_f: u16 = 0x0FC;
        pub const gpt5_counter_overflow: u16 = 0x0FD;
        pub const gpt5_counter_underflow: u16 = 0x0FE;
        pub const gpt5_pc: u16 = 0x0FF;
        pub const gpt5_ad_trig_a: u16 = 0x100;
        pub const gpt5_ad_trig_b: u16 = 0x101;
        pub const ops_uvw_edge: u16 = 0x15C;
        pub const adc0_scan_end: u16 = 0x160;
        pub const adc0_scan_end_b: u16 = 0x161;
        pub const adc0_window_a: u16 = 0x162;
        pub const adc0_window_b: u16 = 0x163;
        pub const adc0_compare_match: u16 = 0x164;
        pub const adc0_compare_mismatch: u16 = 0x165;
        pub const sci0_rxi: u16 = 0x180;
        pub const sci0_txi: u16 = 0x181;
        pub const sci0_tei: u16 = 0x182;
        pub const sci0_eri: u16 = 0x183;
        pub const sci0_am: u16 = 0x184;
        pub const sci0_rxi_or_eri: u16 = 0x185;
        pub const sci9_rxi: u16 = 0x1B6;
        pub const sci9_txi: u16 = 0x1B7;
        pub const sci9_tei: u16 = 0x1B8;
        pub const sci9_eri: u16 = 0x1B9;
        pub const sci9_am: u16 = 0x1BA;
        pub const spi0_rxi: u16 = 0x1C4;
        pub const spi0_txi: u16 = 0x1C5;
        pub const spi0_idle: u16 = 0x1C6;
        pub const spi0_eri: u16 = 0x1C7;
        pub const spi0_tei: u16 = 0x1C8;
        pub const spi1_rxi: u16 = 0x1C9;
        pub const spi1_txi: u16 = 0x1CA;
        pub const spi1_idle: u16 = 0x1CB;
        pub const spi1_eri: u16 = 0x1CC;
        pub const spi1_tei: u16 = 0x1CD;
        pub const can0_mram_eri: u16 = 0x1D0;
        pub const doc_int: u16 = 0x1DB;
        pub const i3c0_response: u16 = 0x1DC;
        pub const i3c0_command: u16 = 0x1DD;
        pub const i3c0_ibi: u16 = 0x1DE;
        pub const i3c0_rx: u16 = 0x1DF;
        pub const iicb0_rxi: u16 = 0x1DF;
        pub const i3c0_tx: u16 = 0x1E0;
        pub const iicb0_txi: u16 = 0x1E0;
        pub const i3c0_rcv_status: u16 = 0x1E1;
        pub const i3c0_hresp: u16 = 0x1E2;
        pub const i3c0_hcmd: u16 = 0x1E3;
        pub const i3c0_hrx: u16 = 0x1E4;
        pub const i3c0_htx: u16 = 0x1E5;
        pub const i3c0_tend: u16 = 0x1E6;
        pub const iicb0_tei: u16 = 0x1E6;
        pub const i3c0_eei: u16 = 0x1E7;
        pub const iicb0_eri: u16 = 0x1E7;
        pub const i3c0_stev: u16 = 0x1E8;
        pub const i3c0_mrefovf: u16 = 0x1E9;
        pub const i3c0_mrefcpt: u16 = 0x1EA;
        pub const i3c0_amev: u16 = 0x1EB;
        pub const i3c0_wu: u16 = 0x1EC;
        pub const trng_rdreq: u16 = 0x1F3;
        pub const gpt0_overflow: u16 = gpt0_counter_overflow;
        pub const can0_rxf: u16 = can_rxf;

        /// External pin interrupt event `ICU_IRQ<n>` (`n` in `0..14`).
        pub fn icuIrq(n: u8) ?u16 {
            if (n >= 15) return null;
            return icu_irq0 + n;
        }

        /// DMAC0 channel interrupt event `DMAC<ch>_INT` (`ch` in `0..7`).
        pub fn dmacInt(ch: u8) ?u16 {
            if (ch >= 8) return null;
            return dmac0_int + ch;
        }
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

fn verifyEventTable(comptime Table: type, id: device.DeviceId) void {
    const d = forDevice(id);
    const decls = @typeInfo(Table).@"struct".decl_names;
    inline for (decls) |name| {
        const val = @field(Table, name);
        if (@TypeOf(val) == u16 and val != 0) {
            if (!d.isValidEvent(val)) {
                @compileError("ELC event exceeds device IELS width: " ++ name);
            }
        }
    }
}

comptime {
    @setEvalBranchQuota(200_000);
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
    verifyEventTable(events.ra8, .ra8d2);
    verifyEventTable(events.ra8p1, .ra8p1);
    verifyEventTable(events.ra8e1, .ra8e1);
    verifyEventTable(events.ra4t1, .ra4t1);
}
