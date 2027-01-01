# What changed

## 1st January 2027 : version 1.2

- **Ctrl-F11 opens the menu**, and closes it. It was Print Screen, which Windows and Linux use for a picture of the screen. Print Screen is now an ordinary key.
- **The Windows and Linux downloads have `control.py`**, which works the emulator from a script or the command line. It needs Python 3. `control.md` has its commands.
- `install.md` explains the launcher, and that the Lisp machine is too big for it.
- A world that was saved with an older version still has Print Screen for the menu. `usage.md` says how to get the new one.
- **The display's size and the saved world are found again.** They are kept in `/lisp-machine`, and were still looked for in `/lispm`.
- **On the SD card, everything is in `/lisp-machine`.** It was `/lispm`. Move yours, or it won't find them.

## 28th December 2026 : version 1.1

- **Shift-Pause goes to the launcher's menu**, and so does Ctrl-Alt-AltGr with Shift, on a board that has the launcher.

## 1.0

The first version, 28th December 2026. Its owner tried it on the board and passed it. What was done on the way :

- 27th December 2026 : the framework, and a display of any size. It is 24 bit.
- 27th December 2026 : a RISC-V processor in software, for the PC.
- 27th December 2026 : the compiler, the kernel and enough of a runtime for the compiler to compile itself, on the PC.
- 27th December 2026 : `eval`, `defun` and `load` in a running world, `defstruct`, and errors that can be caught.
- 27th December 2026 : the everyday functions, such as `format`, `loop` and `sort`.
- 27th December 2026 : `lispm` starts Lisp, with a listener.
- 27th December 2026 : `(save-world)`.
- 27th December 2026 : Lisp runs on the board, with the listener, and saves its world on the card. A world saved on the board opens on the PC.
- 27th December 2026 : a tutorial, the list of the language, compatibility, the API, books, and how the system works. The system's names are protected, and asking for an impossible array is an error that can be caught.
- 27th December 2026 : packages.
- 27th December 2026 : the blitter, with six fonts.
- 27th December 2026 : streams, files and folders, `sqrt` and the rest, floats printed as short as they can be, `documentation`, `describe` and `apropos`.
- 27th December 2026 : threads, locks, `sleep` and `time`.
- 27th December 2026 : objects, `symbol-macrolet`, and structures print with their slots.
- 27th December 2026 : every definition in the Lisp has a comment, and `language.md` is made from them.
- 27th December 2026 : the editor, the inspector, the window for what went wrong, and the one for files. The blitter draws in strips that DMA copies, which is two or three times quicker, and the pointer doesn't flicker.
- 28th December 2026 : the internet : pages, `https` with its certificates checked, connections, and the time. The world can be saved with the windows running, as there is internal RAM to spare again.
- 28th December 2026 : sound : a synthesiser of 16 voices, tunes, waves and recordings.
- 28th December 2026 : settings, with a UK keyboard, and UEXT : serial, I2C, SPI and pins.
- 28th December 2026 : `control.py` is the common one, and types characters, not keys, so it is quick, and right for any keyboard. That showed that one event in 21 was lost when many came together. It was put right.
- 28th December 2026 : it compiles for Windows, and the downloads have the first world with them.
