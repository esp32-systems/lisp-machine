# The display

`source/components/display`, and `source/runtime/source/render.c` on the PC.

- **The size and depth are chosen before it starts**, with `DSPSetMode()` or `DSPSetModeText("1024x768x24")`. After that `DSP_WIDTH`, `DSP_HEIGHT`, `DSP_BITS` and `DSP_STRIDE` say what they are.
- **Colours are always `$RRGGBB`.** `DSPToPixel()` and `DSPToColour()` change them to and from what is in the frame buffer.
- **`DSPFlush()` after drawing**, or the board doesn't show it.
- `draw.c` is slow and simple, for before Lisp has started.
