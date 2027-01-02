//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical ELF, linker-script, CPU1, single-core, IPC, bootloader,
//! diagnostic, and RTOS / module-loader inspection symbol names.

/// Primary core reset entry handler symbol in ELF vector table.
pub const reset_handler = "Reset_Handler";
/// Secondary core (CPU1 / Cortex-M33) reset entry handler symbol.
pub const cpu1_reset_handler = "cpu1_reset_handler";
/// Non-Secure TrustZone image reset entry handler symbol.
pub const ns_reset_handler = "ns_reset_handler";

/// Linker-defined top of Secure main stack (dual-core RA8 scripts).
pub const stack_top = "g_ra8_ls_stack_top";
/// Linker-defined reserved main stack size in bytes (dual-core RA8 scripts).
pub const stack_size = "g_ra8_ls_stack_size";
/// Linker-defined end of `.text`/`.rodata` in MRAM.
pub const etext = "g_ra8_ls_etext";
/// Linker-defined start of initialized `.data` in SRAM.
pub const sdata = "g_ra8_ls_sdata";
/// Linker-defined end of initialized `.data` in SRAM.
pub const edata = "g_ra8_ls_edata";
/// Linker-defined load address (LMA) of `.data` in MRAM.
pub const sidata = "g_ra8_ls_sidata";
/// Linker-defined start of zero-initialized `.bss` in SRAM.
pub const sbss = "g_ra8_ls_sbss";
/// Linker-defined end of zero-initialized `.bss` in SRAM.
pub const ebss = "g_ra8_ls_ebss";
/// Linker-defined start of warm-reset-surviving `.noinit` region.
pub const noinit_start = "g_ra8_ls_noinit_start";
/// Linker-defined end of warm-reset-surviving `.noinit` region.
pub const noinit_end = "g_ra8_ls_noinit_end";

/// Linker-defined start of Non-Secure `.ns_bss` section.
pub const ns_bss_start = "g_ra8_ls_ns_bss_start";
/// Linker-defined end of Non-Secure `.ns_bss` section.
pub const ns_bss_end = "g_ra8_ls_ns_bss_end";
/// Linker-defined start of Non-Secure `.data` section in NS SRAM.
pub const ns_data_start = "g_ra8_ls_ns_data_start";
/// Linker-defined end of Non-Secure `.data` section in NS SRAM.
pub const ns_data_end = "g_ra8_ls_ns_data_end";
/// Linker-defined LMA start of Non-Secure `.data` section.
pub const ns_data_load_start = "g_ra8_ls_ns_data_load_start";
/// Linker-defined Non-Secure Root-of-Trust header address.
pub const ns_rot_header = "g_ra8_ls_ns_rot_header";
/// Linker-defined initial Non-Secure main stack pointer (`MSP_NS`).
pub const ns_stack_top = "g_ra8_ls_ns_stack_top";
/// Linker-defined Non-Secure vector-table base (`VTOR_NS`).
pub const ns_run_start = "g_ra8_ls_ns_run_start";
/// Linker-defined start of Secure Gateway veneer section (`.gnu.sgstubs`).
pub const sgstubs_start = "g_ra8_ls_sgstubs_start";
/// Linker-defined end of Secure Gateway veneer section (`.gnu.sgstubs`).
pub const sgstubs_end = "g_ra8_ls_sgstubs_end";

/// Linker-defined start of CPU1 image window in MRAM (`ra8_cpu1_release`).
pub const cpu1_mram_start = "g_ra8_ls_cpu1_mram_start";
/// Linker-defined initial CPU1 main stack pointer.
pub const cpu1_stack_top = "g_ra8_ls_cpu1_stack_top";
/// Linker-defined reserved CPU1 stack size in bytes.
pub const cpu1_stack_size = "g_ra8_ls_cpu1_stack_size";
/// Linker-defined start of CPU1 `.data` in `SRAM_CPU1`.
pub const cpu1_data_start = "g_ra8_ls_cpu1_data_start";
/// Linker-defined end of CPU1 `.data` in `SRAM_CPU1`.
pub const cpu1_data_end = "g_ra8_ls_cpu1_data_end";
/// Linker-defined load address (LMA) of CPU1 `.data` in `MRAM_CPU1`.
pub const cpu1_data_load = "g_ra8_ls_cpu1_data_load";
/// Linker-defined start of CPU1 `.bss` in `SRAM_CPU1`.
pub const cpu1_bss_start = "g_ra8_ls_cpu1_bss_start";
/// Linker-defined end of CPU1 `.bss` in `SRAM_CPU1`.
pub const cpu1_bss_end = "g_ra8_ls_cpu1_bss_end";
/// Linker-defined preamble address of CPU1 `.rtos_module` section.
pub const cpu1_mod_start = "g_ra8_ls_cpu1_mod_start";
/// Deprecated migration alias for `cpu1_mod_start` (removed after downstream cutover).
pub const cpu1_txm_module_start = "g_ra8_ls_cpu1_txm_module_start";

/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) top-of-stack linker symbol.
pub const single_core_estack = "_estack";
/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) `.data` LMA linker symbol.
pub const single_core_sidata = "_sidata";
/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) `.data` VMA start linker symbol.
pub const single_core_sdata = "_sdata";
/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) `.data` VMA end linker symbol.
pub const single_core_edata = "_edata";
/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) `.bss` start linker symbol.
pub const single_core_sbss = "_sbss";
/// Single-core (`FPB-RA8E1` / `FPB-RA4T1`) `.bss` end linker symbol.
pub const single_core_ebss = "_ebss";

/// Shared-SRAM dual-core IPC mailbox base symbol (`ra8-dap-ereader`).
pub const ipc_mailbox_base = "g_ra8_ipc_mailbox_base";
/// Shared-SRAM dual-core IPC mailbox size symbol (`ra8-dap-ereader`).
pub const ipc_mailbox_size = "g_ra8_ipc_mailbox_size";

/// Warm-reset `.noinit` trigger word polled by DFU bootloader.
pub const dfu_trigger = "g_dfu_trigger";
/// Versioned fixed-capacity UI widget inspection channel symbol.
pub const widget_debug_tree = "fw_widget_debug_tree";

/// Native `fw_rtos` active thread control-block pointer symbol.
pub const fw_rtos_current_thread = "g_fw_rtos_current_thread";
/// Native `fw_rtos` circular list head of created thread control blocks.
pub const fw_rtos_created_threads = "g_fw_rtos_created_threads";
/// Native `fw_rtos` count of created threads in the circular list.
pub const fw_rtos_created_count = "g_fw_rtos_created_count";
/// Native `fw_rtos` module-loader linked-list head of loaded modules.
pub const fw_mod_loaded_list = "g_fw_mod_loaded_list";
/// Native `fw_rtos` module-loader last memory-protection fault diagnostic record.
pub const fw_mod_memory_fault_info = "g_fw_mod_memory_fault_info";

/// Deprecated migration alias for `fw_rtos_current_thread` (removed after downstream cutover).
pub const tx_thread_current_ptr = "_tx_thread_current_ptr";
/// Deprecated migration alias for `fw_rtos_created_threads` (removed after downstream cutover).
pub const tx_thread_created_ptr = "_tx_thread_created_ptr";
/// Deprecated migration alias for `fw_rtos_created_count` (removed after downstream cutover).
pub const tx_thread_created_count = "_tx_thread_created_count";
/// Deprecated migration alias for `fw_mod_loaded_list` (removed after downstream cutover).
pub const txm_loaded_list_ptr = "_txm_module_manager_loaded_list_ptr";
/// Deprecated migration alias for `fw_mod_memory_fault_info` (removed after downstream cutover).
pub const txm_memory_fault_info = "_txm_module_manager_memory_fault_info";

/// Complete ordered catalog of all canonical seam symbols.
pub const all = [_][]const u8{
    reset_handler,
    cpu1_reset_handler,
    ns_reset_handler,
    stack_top,
    stack_size,
    etext,
    sdata,
    edata,
    sidata,
    sbss,
    ebss,
    noinit_start,
    noinit_end,
    ns_bss_start,
    ns_bss_end,
    ns_data_start,
    ns_data_end,
    ns_data_load_start,
    ns_rot_header,
    ns_stack_top,
    ns_run_start,
    sgstubs_start,
    sgstubs_end,
    cpu1_mram_start,
    cpu1_stack_top,
    cpu1_stack_size,
    cpu1_data_start,
    cpu1_data_end,
    cpu1_data_load,
    cpu1_bss_start,
    cpu1_bss_end,
    cpu1_mod_start,
    cpu1_txm_module_start,
    single_core_estack,
    single_core_sidata,
    single_core_sdata,
    single_core_edata,
    single_core_sbss,
    single_core_ebss,
    ipc_mailbox_base,
    ipc_mailbox_size,
    dfu_trigger,
    widget_debug_tree,
    fw_rtos_current_thread,
    fw_rtos_created_threads,
    fw_rtos_created_count,
    fw_mod_loaded_list,
    fw_mod_memory_fault_info,
    tx_thread_current_ptr,
    tx_thread_created_ptr,
    tx_thread_created_count,
    txm_loaded_list_ptr,
    txm_memory_fault_info,
};

fn isAsciiAlpha(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z');
}

fn isAsciiDigit(ch: u8) bool {
    return ch >= '0' and ch <= '9';
}

/// True if `sym` is a non-empty 7-bit ASCII C / ELF identifier (`[A-Za-z_][A-Za-z0-9_]*`).
pub fn isValidIdentifier(sym: []const u8) bool {
    if (sym.len == 0) return false;
    if (!(isAsciiAlpha(sym[0]) or sym[0] == '_')) return false;
    for (sym[1..]) |ch| {
        if (!(isAsciiAlpha(ch) or isAsciiDigit(ch) or ch == '_')) return false;
    }
    return true;
}

/// True if `sym` exactly matches one of the canonical exported seam symbols.
pub fn isCanonical(sym: []const u8) bool {
    for (all) |candidate| {
        if (sym.len != candidate.len) continue;
        var same = true;
        for (sym, candidate) |a, b| {
            if (a != b) {
                same = false;
                break;
            }
        }
        if (same) return true;
    }
    return false;
}
