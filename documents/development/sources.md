# Where things came from

| What | From | Licence |
| --- | --- | --- |
| `source/environment`, `source/runtime`, `source/scripts`, `control`, the top `Makefile` | The owner's commodore-128, commit 120e6df, with what was the C128's taken out | The owner's own |
| `common`, `display`, `usb`, `hid`, `keyboard`, `sound`, `storage`, `network` | `/aux/systems/components`, the master copies, 27th December 2026 | The owner's own, but for those below |
| `display/src/lt8912b.c` and its header | Espressif Systems, by way of those | Apache 2.0 : `display/LICENSE.lt8912b` |
| `blitter/src/fontdata.c` | DejaVu fonts, made into masks by `makefont.py` | Bitstream Vera's : `blitter/LICENSE.dejavu` |
| `common/src/font.c` | The Neo6502 firmware | MIT |
| `storage/src/usbkey.c` | Veselin Sladkov and Paul Robson | As the Neo6502's |

The C128 project is GPL, because of its VIC-II, 6502 and keyboard. None of those is here.

The RISC-V processor (`riscv`) was written here, from the published manual. It is tested with https://github.com/riscv-software-src/riscv-tests (BSD), which is downloaded and isn't kept here.

## Changed from the master copies

- `display.c`, `draw.c`, `display_module.h` and the runtime's `render.c` : the size is chosen when it starts. The rows copied by DMA, which the emulators use, are gone.
