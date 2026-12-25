# ra8_target_model

Pure-Zig zero-dependency target model shared by `bsikar/ra8-firmware` and
`bsikar/ra8-emulator`.

Publishes:
- `board`: Board memory maps (`ek_ra8d2`, `ra8p1`, etc.)
- `bus`: SoC peripheral, security-attribution, and Armv8-M PPB/SCS bases
- `device`: SoC memory geometry and part capacities
- `seam_symbols`: Canonical ELF, linker, and RTOS seam symbol names
- `sysc`: Derived SYSC register base and offsets

## Usage

Pin in `build.zig.zon` and import with empty dependency options to preserve
Zig `0.17.0` diamond module identity:

```zig
const tm = b.dependency("ra8_target_model", .{}).module("ra8_target_model");
```

## Testing

```bash
zig build test
```
