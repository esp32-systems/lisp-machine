# The board

An Olimex ESP32-P4-PC, and what matters to a Lisp machine. "Read" is from a data sheet or ESP-IDF's source, and "measured" was tried here.

| | | |
| --- | --- | --- |
| Processor | Two RISC-V cores (RV32IMAFC) at 360MHz, as this chip is before revision 3 | Read : `platformio.ini` |
| Internal RAM | 768K, of which 256K is the L2 cache, and about 360K is free | Measured |
| PSRAM | 32MB, 16 bits wide at 200MHz : 800MB/s at the very most | Read |
| Flash | 16MB, and slow, so the program is copied to PSRAM and runs there | Read |
| Sound | An ES8311, which is mono | Read : `sound.c` |
| Floating point | Single precision only, on each core | Read |

## The display

- It is read from PSRAM 60 times a second, always : 1280 x 720 takes 166MB/s, and 1024 x 768 142.
- **It has to be 24 bit** (27th December 2026). This chip is version 1.3, and only later ones can turn 16 bit pixels into the 24 that the HDMI bridge wants : it stops after one frame. Sent as 16 bit all the way it runs at 60Hz, but the owner's monitor is blank. What can be read about the bridge (an LT8912B) mentions 18 and 24 bit only.
- **The pixel clock is 160 or 240MHz divided by a whole number** (`mipi_dsi_hal_host_dpi_calculate_divider`). Espressif's 1024 x 768 asks for 56MHz, and would get 60, while the HDMI bridge was told 56. So there is one here made for 60MHz : 1264 x 791, which is 60.01Hz. The owner has seen it, and 1280 x 720.
- **Don't write it through the cache.** That is slow, and writing a whole picture back can now and then give the other core something wrong : it crashed Smalltalk-80 (27th December 2026). The DMA (AXI GDMA) can copy any rectangle, wherever it starts : `blitter/src/move.c`.

- **Filling with the pixel hardware at full speed starves the display** ("underrun happens"). It recovers by itself. Nothing else that was tried did it.

## Measured

`source/tests/testspeed`, on the board, 27th December 2026, with 1280 x 720 in 24 bit showing, and an L2 cache of 128K. Nanoseconds for one, at 360MHz (2.8ns a clock). The third column is while the other core does the same.

| | One core | Both |
| --- | --- | --- |
| Add two fixnums, checking types and overflow, and go round | 28 | 28 |
| Call a function through its cell, and return, in Fibonacci | 78 | 78 |
| Make a cons in 64K of internal RAM | 22 | 25 |
| Make a cons in 2MB of PSRAM | 166 | 359 |
| Next cons of a list : 32K, in the caches | 14 | 14 |
| 128K of internal RAM, in order, and anywhere | 17, 29 | 19, 46 |
| 2MB of PSRAM, in order | 103 | 172 |
| 2MB of PSRAM, anywhere | 718 | 1247 |
| Read 32 bytes of PSRAM in order, and write | 395, 654 | 683, 1473 |

| Code in PSRAM, never the same place twice | An instruction |
| --- | --- |
| 8K, 32K, 128K | 3.5, 6.0, 7.3 |
| 512K | 85 |

| Drawing | MB/s |
| --- | --- |
| The CPU fills, copies from internal RAM, copies from PSRAM | 47, 59, 36 |
| DMA copies from internal RAM, from PSRAM | 140, 106 |
| The pixel hardware fills, copies from PSRAM | 365, 49 |

With an L2 cache of 256K, which is what is used now :

| | 128K | 256K |
| --- | --- | --- |
| Internal RAM free | 491K | 363K |
| 256K of PSRAM, in order | 102 | 18 |
| 256K of PSRAM, anywhere | 418 | 36 |
| The same, on both cores (512K in all) | 1009 | 734 |
| Make a cons in 2MB of PSRAM | 166 | 132 |
| Write 32 bytes of PSRAM | 654 | 451 |
| An instruction of 512K of code | 85 | 70 |

The blitter (`source/tests/testblitter`), with 1280 x 720 showing, in milliseconds. The first is how it was, when the CPU wrote the frame buffer through the cache. Then it was changed to make strips in internal RAM, and have DMA copy them.

| | Through the cache | Strips and DMA |
| --- | --- | --- |
| Fill the display | 46 | 15 |
| Scroll it | 46 | 24 |
| A page of text | 94 | 46 |

What it means :

- **Code can be made and run in PSRAM**, at the same speed as in internal RAM while it is in the caches. Two settings in `sdkconfig.defaults` allow it.
- **New objects go in internal RAM.** A cons is seven times quicker there.
- **The collector should put a list's conses next to each other**, as going down one is seven times quicker then.
- **Small code matters more than clever code**, so compressed instructions are used.
- **Core 1 draws strips in internal RAM, and DMA copies them.** A whole picture takes 20ms, so only what has changed is drawn.
- **Lisp on core 1 as well would gain little when it uses PSRAM**, as each core then goes at about half the speed. It would double what fits in the caches.
- **Internal RAM runs out quietly.** With the network, sound and USB going there is about 30K left. What needs it then fails : a write to the card, or `https`. `CONFIG_SPIRAM_MALLOC_ALWAYSINTERNAL` keeps small things out of it, the card has a buffer of its own, and the network's stack is in PSRAM.
