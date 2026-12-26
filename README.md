# ra8_target_model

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

## Ecosystem

Part of the RA8 Zig stack alongside [bsikar/fw-rpc](https://github.com/bsikar/fw-rpc),
[bsikar/zig-mcp](https://github.com/bsikar/zig-mcp), [bsikar/ra8-firmware](https://github.com/bsikar/ra8-firmware),
[bsikar/ra8-emulator](https://github.com/bsikar/ra8-emulator), and
[bsikar/ra8-dap-ereader](https://github.com/bsikar/ra8-dap-ereader).
