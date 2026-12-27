# The board

An Olimex ESP32-P4-PC, and what matters to a Lisp machine. "Read" is from a data sheet or ESP-IDF's source, and "measured" was tried here.

| | | |
| --- | --- | --- |
| Processor | Two RISC-V cores (RV32IMAFC) at 360MHz, as this chip is before revision 3 | Read : `platformio.ini` |
| Internal RAM | 768K, about 570K of it free | Measured by amiga-1200 |
| PSRAM | 32MB, 16 bits wide at 200MHz : 800MB/s at the very most | Read |
| Flash | 16MB, and slow, so the program is copied to PSRAM and runs there | Read |
| Sound | An ES8311, which is mono | Read : `sound.c` |
| Floating point | Single precision only, on each core | Read |

## The display

- It is read from PSRAM 60 times a second, always : 1280 x 720 takes 111MB/s in 16 bit, and 166MB/s in 24.
- The DSI bridge turns 16 bit pixels into 24 as they are sent (ESP-IDF's `in_color_format` and `out_color_format`). **Not tried on the board yet.**
- **The pixel clock is 160 or 240MHz divided by a whole number** (`mipi_dsi_hal_host_dpi_calculate_divider`). Espressif's 1024 x 768 asks for 56MHz, and would get 60, while the HDMI bridge was told 56. So there is one here made for 60MHz : 1264 x 791, which is 60.01Hz. **Not tried yet.**
- The CPU writes it through the cache, so it must be flushed.

## To be measured

Phase 2 of `plans.md` : code from PSRAM against internal RAM, both cores using PSRAM at once, and what it costs to fill and copy.
