//! SPDX-License-Identifier: MIT
//! Copyright (c) 2026 Brighton Sikarskie
//!
//! Canonical ELF, linker-script, bootloader, diagnostic, and RTOS / TXM
//! inspection symbol names.

/// Primary core reset entry handler symbol in ELF vector table.
pub const reset_handler = "Reset_Handler";

/// Linker-defined top of Secure main stack.
pub const stack_top = "g_ra8_ls_stack_top";
/// Linker-defined reserved main stack size in bytes.
pub const stack_size = "g_ra8_ls_stack_size";
/// Linker-defined start of Non-Secure `.ns_bss` section.
pub const ns_bss_start = "g_ra8_ls_ns_bss_start";
/// Linker-defined end of Non-Secure `.ns_bss` section.
pub const ns_bss_end = "g_ra8_ls_ns_bss_end";
/// Linker-defined initial Non-Secure main stack pointer (`MSP_NS`).
pub const ns_stack_top = "g_ra8_ls_ns_stack_top";
/// Linker-defined Non-Secure vector-table base (`VTOR_NS`).
pub const ns_run_start = "g_ra8_ls_ns_run_start";
/// Linker-defined start of Secure Gateway veneer section (`.gnu.sgstubs`).
pub const sgstubs_start = "g_ra8_ls_sgstubs_start";
/// Linker-defined end of Secure Gateway veneer section (`.gnu.sgstubs`).
pub const sgstubs_end = "g_ra8_ls_sgstubs_end";

/// Warm-reset `.noinit` trigger word polled by DFU bootloader.
pub const dfu_trigger = "g_dfu_trigger";
/// Versioned fixed-capacity UI widget inspection channel symbol.
pub const widget_debug_tree = "fw_widget_debug_tree";

/// ThreadX active thread control-block pointer symbol.
pub const tx_thread_current_ptr = "_tx_thread_current_ptr";
/// ThreadX circular list head of created thread control blocks.
pub const tx_thread_created_ptr = "_tx_thread_created_ptr";
/// ThreadX count of created threads in the circular list.
pub const tx_thread_created_count = "_tx_thread_created_count";
/// ThreadX Modules linked-list head of loaded modules.
pub const txm_loaded_list_ptr = "_txm_module_manager_loaded_list_ptr";
/// ThreadX Modules last memory-protection fault diagnostic record.
pub const txm_memory_fault_info = "_txm_module_manager_memory_fault_info";

/// Complete ordered catalog of all canonical seam symbols.
pub const all = [_][]const u8{
    reset_handler,
    stack_top,
    stack_size,
    ns_bss_start,
    ns_bss_end,
    ns_stack_top,
    ns_run_start,
    sgstubs_start,
    sgstubs_end,
    dfu_trigger,
    widget_debug_tree,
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
