# ra8_target_model

[![CI](https://img.shields.io/github/actions/workflow/status/bsikar/ra8-target-model/ci.yml?branch=main&label=CI)](https://github.com/bsikar/ra8-target-model/actions/workflows/ci.yml)
![Zig 0.17.0](https://img.shields.io/badge/Zig-0.17.0-f7a41d)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Zero-dependency Zig Renesas RA target model (`RA8D2`, `RA8P1`, `RA8E1`, `RA4T1`), shared by [bsikar/ra8-firmware](https://github.com/bsikar/ra8-firmware), [bsikar/ra8-emulator](https://github.com/bsikar/ra8-emulator), [bsikar/ra8-dap-ereader](https://github.com/bsikar/ra8-dap-ereader), and [bsikar/ra8-espresso-controller](https://github.com/bsikar/ra8-espresso-controller).

## Usage

```bash
zig fetch --save https://github.com/bsikar/ra8-target-model/archive/refs/tags/v0.1.5.tar.gz
```

```zig
// build.zig
exe.root_module.addImport("ra8_target_model", b.dependency("ra8_target_model", .{}).module("ra8_target_model"));
```

```zig
const std = @import("std");
const tm = @import("ra8_target_model");

pub fn main() !void {
    const dev = tm.device.DeviceId.parseName("ra8d2") orelse return error.UnknownDevice;
    std.debug.assert(dev.coreCount() == 2 and dev.hasM85() and dev.hasM33() and !dev.hasNpu());
    try tm.board.BoardMemmap.fromProfile(.ek_ra8d2_dualcore).validateForDevice(.ra8d2);
    std.debug.assert(tm.bus.forDevice(.ra4t1).pscu_base == 0x400E_0000);
    std.debug.assert(tm.sysc.forDevice(.ra8e1).prcr_ns.? == 0x5001_E3FE);
    std.debug.assert(tm.periph.hasSciChannel(.ra8e1, 9) and tm.irq.consoleSciEvents(.ra8d2).rxi == 0x2FC);
    std.debug.assert(tm.pinmux.forDevice(.ra8d2).pwprAddr() == 0x4040_0D0C);
}
```

## Modules

- `board`: Dual-core (`ek_ra8d2`, `ek_ra8d2_dualcore`, `ra8d2_dualcore_no_sdram`, `ra8p1`, `ra8p1_dap_ereader`) and single-core (`fpb_ra8e1`, `fpb_ra4t1`) memory maps and comptime TrustZone/bounds validators.
- `bus`: Top-level RA8/RA4 peripheral, IDAU, PSCU, ICU, and PPB base addresses via `forDevice(id)`.
- `device`: `DeviceId` (`ra8d2`, `ra8p1`, `ra8e1`, `ra4t1`) parsing, core/NPU capabilities, clock ceilings, SRAM banks, and capacities.
- `irq`: Per-device ICU/NVIC geometry, `IELSR` masks, console SCI events, and complete verified ELC/ICU event tables.
- `periph`: Peripheral instance counts (`countsFor`), sparse SCI channel tables, MSTP-gated register families, and always-on system blocks (`forDevice`).
- `pinmux`: `R_PORT`, `R_PFS` (`PmnPFS` bit layout & 3-step routing), `R_PMISC` (`PWPR`/`PWPRS`/`PMSAR`), `Pin`, and canonical 5-bit `PSEL` encodings (`forDevice`).
- `seam_symbols`: Canonical ELF, linker, IPC mailbox, DFU, and RTOS seam symbol names and validators.
- `sysc`: Device-aware `R_SYSTEM` clock-tree, PLL1/PLL2, domain clock dividers, LPM, LVD, reset, and `PRCR` helpers (`forDevice`).

## Build & Test

```bash
zig fmt --check build.zig build.zig.zon src
zig build test --summary all
zig build check-freestanding --summary all
```

Part of the [RA8 ecosystem](https://github.com/search?q=user%3Absikar+topic%3Ara8&type=repositories).

## License

MIT. See [`LICENSE`](LICENSE).
