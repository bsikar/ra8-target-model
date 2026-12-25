# ra8_target_model

Pure-Zig zero-dependency target model shared by `bsikar/ra8-firmware` and
`bsikar/ra8-emulator`.

Publishes:
- `board`: Physical and Non-Secure alias memory maps (`ek_ra8d2`, `ra8p1`), overflow-safe `Region` bounds/alignment/subrange/intersect helpers, and `BoardMemmap.validate()`
- `bus`: SoC peripheral, IDAU Non-Secure alias, CPSCU/PSCU/SAMON, Armv8-M PPB/SCS bases, and bounds-checked Secure/Non-Secure alias conversion helpers
- `device`: `DeviceId` (`ra8d2`, `ra8p1`) safe raw/name decoding, memory window bases (`mem`), silicon bank capacities (`capacity`), and `validateGeometry()`
- `seam_symbols`: Canonical ELF, linker, DFU, widget debug, and ThreadX / TXM seam symbol names with `all` catalog and identifier validators
- `sysc`: Derived `R_SYSTEM` base (`0x4001_E000`), Non-Secure alias base, register offsets, register addresses, and window-checked offset/address helpers

## Usage

Pin in `build.zig.zon` (`.fingerprint = 0xe926d4588da5df3d`, `.dependencies = .{}`)
and import with empty dependency options to preserve Zig `0.17.0` diamond module identity:

```zig
const tm = b.dependency("ra8_target_model", .{}).module("ra8_target_model");
```

## Testing

```bash
zig build test --summary all
```
