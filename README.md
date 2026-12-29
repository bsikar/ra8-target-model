# ra8_target_model

[![CI](https://img.shields.io/github/actions/workflow/status/bsikar/ra8-target-model/ci.yml?branch=main&label=CI)](https://github.com/bsikar/ra8-target-model/actions/workflows/ci.yml)
![Zig 0.17.0](https://img.shields.io/badge/Zig-0.17.0-f7a41d)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Pure-Zig zero-dependency Renesas RA target model covering `RA8D2`, `RA8P1`,
`RA8E1`, and `RA4T1`, shared by [bsikar/ra8-firmware](https://github.com/bsikar/ra8-firmware),
[bsikar/ra8-emulator](https://github.com/bsikar/ra8-emulator), and
[bsikar/ra8-dap-ereader](https://github.com/bsikar/ra8-dap-ereader).

## How to Use

Fetch and pin `v0.1.2` in `build.zig.zon`:

```bash
zig fetch --save https://github.com/bsikar/ra8-target-model/archive/refs/tags/v0.1.2.tar.gz
```

Wire the module in `build.zig` with empty dependency options so Zig `0.17.0` deduplicates the `ra8_target_model` module cleanly:

```zig
const tm = b.dependency("ra8_target_model", .{}).module("ra8_target_model");
exe.root_module.addImport("ra8_target_model", tm);
```

Minimal `device`, `board`, and `sysc` lookup example:

```zig
const std = @import("std");
const tm = @import("ra8_target_model");

pub fn main() !void {
    const dev = tm.device.DeviceId.parseName("ra8d2") orelse return error.UnknownDevice;
    std.debug.assert(dev.coreCount() == 2 and dev.hasM85() and dev.hasM33() and !dev.hasNpu());

    const dual = tm.board.BoardMemmap.fromDeviceId(dev) orelse return error.UnsupportedBoard;
    try dual.validate();
    const t1 = tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra4t1) orelse return error.UnsupportedBoard;
    try t1.validate();

    std.debug.assert(tm.sysc.prcrFor(.ra8d2) == 0x4001_E3FA);
    std.debug.assert(tm.sysc.prcrFor(.ra4t1) == 0x4001_E3FE);
}
```

## Modules

- `board`: Dual-core (`ek_ra8d2`, `ra8p1` via `BoardMemmap`) and single-core (`fpb_ra8e1`, `fpb_ra4t1` via `SingleCoreBoardMemmap`) memory maps, `Region` bounds/overlap helpers, and comptime `validate()`
- `bus`: SoC peripheral, IDAU Non-Secure alias, CPSCU/PSCU/SAMON, and Armv8-M PPB/SCS base constants
- `device`: `DeviceId` (`ra8d2`, `ra8p1`, `ra8e1`, `ra4t1`) raw/name decoding, architecture helpers (`coreCount`, `hasM85`, `hasM33`, `hasNpu`), and dual-core RA8 memory window bases (`mem`) and silicon capacities (`capacity`)
- `seam_symbols`: Canonical ELF, linker, DFU, widget debug, and RTOS / module seam symbol names (`all` catalog and identifier validators)
- `sysc`: Derived `R_SYSTEM` base (`0x4001_E000`), Non-Secure alias base, RA8 and `ra4t1` register offsets/addresses, and device-aware `prcrOffsetFor` / `prcrFor`

## Testing

```bash
zig build test --summary all
```

## RA8 Ecosystem

| Repository | Description |
| :--- | :--- |
| [`bsikar/ra8-firmware`](https://github.com/bsikar/ra8-firmware) | Pure-Zig bare-metal firmware for Renesas RA MCUs (`EK-RA8D2`, `FPB-RA8E1`, `FPB-RA4T1`, `RA8P1`): register-level HAL, first-party RTOS/USB/TCP-IP/BLE/TLS stacks, EIL & HIL |
| [`bsikar/ra8-emulator`](https://github.com/bsikar/ra8-emulator) | Cortex-M85/M55/M33 emulator & time-travel debugger in Zig (Ethos-U55 NPU, GDB/DAP, WebSocket RPC, MCP) |
| [`bsikar/ra8-hardware`](https://github.com/bsikar/ra8-hardware) | Rev 1.1 RA8P1 6" E-Ink e-reader, audiophile DAP & 12 MP camera open-hardware design (23 KiCad sheets, 16-layer PCB, `ngspice` sims, CNC enclosure) |
| [`bsikar/ra8-dap-ereader`](https://github.com/bsikar/ra8-dap-ereader) | Dual-core RA8P1 e-reader & audiophile DAP product firmware, board BSP, first-party `fw_os` apps, and 25-IC `ra8-emulator` virtual twin |
| [`bsikar/ra8-ci`](https://github.com/bsikar/ra8-ci) | Self-hosted multi-tier GitHub Actions scale-set plane (Azure, GCP Spot, Proxmox, Hyper-V), shared Zig cache, telemetry dashboard & leased HIL bench |
| [`bsikar/ra8-vscode`](https://github.com/bsikar/ra8-vscode) | Lean VS Code companion extension for `ra8-emulator` (DAP debugger, live GLCDC/e-paper board panel, target UART) |
| [`bsikar/ra8-target-model`](https://github.com/bsikar/ra8-target-model) | Pure-Zig zero-dependency Renesas RA (RA8/RA4) target memory map, bus, device & seam symbol model |
| [`bsikar/fw-rpc`](https://github.com/bsikar/fw-rpc) | Freestanding zero-heap Zig RPC core shared by `ra8-firmware`, `ra8-emulator`, and `ra8-dap-ereader` |
| [`bsikar/zig-mcp`](https://github.com/bsikar/zig-mcp) | Zero-dependency pure-Zig Model Context Protocol (MCP 2025-11-25) server SDK (stdio & Streamable HTTP/SSE) |
| [`bsikar/fw-pdf`](https://github.com/bsikar/fw-pdf) | Standalone freestanding zero-heap Zig PDF 1.7/2.0 & DjVu rendering engine |
| [`bsikar/fw-translate`](https://github.com/bsikar/fw-translate) | Standalone freestanding zero-heap Zig offline manga/comic translation runtime (Cortex-M85 / Ethos-U55) & model/eval tools |

## License

MIT. See [`LICENSE`](LICENSE).
