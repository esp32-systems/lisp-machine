# The display

`source/components/display`, and `source/runtime/source/render.c` on the PC.

- **The size is chosen before it starts**, with `DSPSetMode()` or `DSPSetModeText("1024x768")`. After that `DSP_WIDTH`, `DSP_HEIGHT` and `DSP_STRIDE` say what it is.
- **It is always 24 bit.** Colours are `$RRGGBB`, and a pixel is three bytes : blue, green and red.
- **`DSPFlush()` after drawing**, or the board doesn't show it.
- `draw.c` is slow and simple, for before Lisp has started.
