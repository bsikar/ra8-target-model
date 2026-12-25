# ra8_target_model

Pure-Zig zero-dependency target model shared by `bsikar/ra8-firmware` and
`bsikar/ra8-emulator`.

Publishes:
- `board`: Physical and Non-Secure alias memory maps (`ek_ra8d2`, `ra8p1`) and `Region`
- `bus`: SoC peripheral, IDAU Non-Secure alias, CPSCU/PSCU/SAMON, and Armv8-M PPB/SCS bases
- `device`: `DeviceId` (`ra8d2`, `ra8p1`), memory window bases (`mem`), and silicon bank capacities (`capacity`)
- `seam_symbols`: Canonical ELF, linker, DFU, widget debug, and ThreadX / TXM seam symbol names
- `sysc`: Derived `R_SYSTEM` base (`0x4001_E000`), register offsets, and register addresses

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
