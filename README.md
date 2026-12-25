# ra8_target_model

Pure-Zig zero-dependency Renesas RA target model covering `RA8D2`, `RA8P1`,
`RA8E1`, and `RA4T1`, shared by [bsikar/ra8-firmware](https://github.com/bsikar/ra8-firmware),
[bsikar/ra8-emulator](https://github.com/bsikar/ra8-emulator), and
[bsikar/ra8-ereader](https://github.com/bsikar/ra8-ereader).

## How to Use

Fetch and pin `v0.1.1` in `build.zig.zon` (`.fingerprint = 0xe926d4588da5df3d`, `.dependencies = .{}`):

```bash
zig fetch --save https://github.com/bsikar/ra8-target-model/archive/refs/tags/v0.1.1.tar.gz
```

Wire the module in `build.zig` with empty dependency options so Zig `0.17.0` deduplicates the `ra8_target_model` module cleanly:

```zig
const tm = b.dependency("ra8_target_model", .{}).module("ra8_target_model");
exe.root_module.addImport("ra8_target_model", tm);
```

Minimal `device`, `board`, `bus`, and `sysc` lookup and Non-Secure alias conversion example:

```zig
const std = @import("std");
const tm = @import("ra8_target_model");

pub fn main() !void {
    const dev = tm.device.DeviceId.parseName("ra8d2") orelse return error.UnknownDevice;
    std.debug.assert(dev.coreCount() == 2 and dev.hasM85() and dev.hasM33() and !dev.hasNpu());

    const dual = tm.board.BoardMemmap.fromDeviceId(dev) orelse return error.UnsupportedBoard;
    try dual.validate();
    const e1 = tm.board.SingleCoreBoardMemmap.fromDeviceId(.ra8e1) orelse return error.UnsupportedBoard;
    try e1.validate();

    const ns_sysc = tm.bus.periphToNonSecure(tm.sysc.base) orelse return error.InvalidAddress;
    std.debug.assert(ns_sysc == tm.sysc.ns_base);
    std.debug.assert(tm.sysc.addrForOffset(tm.sysc.offset.sckdivcr) == tm.sysc.sckdivcr);
}
```

## Modules

- `board`: Dual-core (`ek_ra8d2`, `ra8p1` via `BoardMemmap`) and single-core (`fpb_ra8e1`, `fpb_ra4t1` via `SingleCoreBoardMemmap`) memory maps, overflow-safe `Region` helpers, and comptime `validate()`
- `bus`: SoC peripheral, IDAU Non-Secure alias, CPSCU/PSCU/SAMON, Armv8-M PPB/SCS bases, and bounds-checked Secure/Non-Secure alias conversion helpers
- `device`: `DeviceId` (`ra8d2`, `ra8p1`, `ra8e1`, `ra4t1`) raw/name decoding, architecture helpers (`coreCount`, `hasM85`, `hasM33`, `hasNpu`), memory window bases (`mem`), silicon capacities (`capacity`), and `validateGeometry()`
- `seam_symbols`: Canonical ELF, linker, DFU, widget debug, and RTOS / module seam symbol names (`all` catalog and identifier validators)
- `sysc`: Derived `R_SYSTEM` base (`0x4001_E000`), Non-Secure alias base, register offsets/addresses, and window-checked offset/address helpers

## Testing

```bash
zig build test --summary all
```

## Ecosystem

Part of the RA8 Zig stack alongside [bsikar/fw-rpc](https://github.com/bsikar/fw-rpc),
[bsikar/zig-mcp](https://github.com/bsikar/zig-mcp), [bsikar/ra8-firmware](https://github.com/bsikar/ra8-firmware),
[bsikar/ra8-emulator](https://github.com/bsikar/ra8-emulator), and
[bsikar/ra8-ereader](https://github.com/bsikar/ra8-ereader).
