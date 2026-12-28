# Where it has got to

For whoever picks this up. Read it first, then `plans.md`.

**A Lisp machine of our own, for the Olimex ESP32-P4-PC and the PC. It has windows, an editor, an inspector, the internet, sound, settings and UEXT. Its owner has tried it on the board and passed it. Version 1.0 is the first release.** The board's speed is measured (`hardware.md`), and the design follows from that. The PC's RISC-V processor passes the published tests. The object layout and the registers are decided (`design.md`). Phase 4 is done : the compiler (`source/lisp/compiler`), first run by the bootstrap's Lisp (`source/bootstrap/lisp.py`), compiles itself to the same bytes, on the PC. The runtime it needs is in `source/lisp/runtime` and `source/components/kernel`. A running world compiles what it is given (`runtime/evaluate.lisp`), and catches errors, including the kernel's (`runtime/structures.lisp`). `lispm` starts a world (`build/lispm.world`, made by its Makefile) with a listener on a plain text screen (`source/lispm/console.c`). It runs on the board too, and `(save-world)` keeps everything on the card. The documents for users are written, and `make -C source/lisp documents` runs their examples.

## The rules

- `/aux/systems/common/reference.md` is how everything is done here.
- **Nothing comes from the CADR project**, neither code nor design (the owner).
- **The board is shared.** The owner has said that it may be used, by agreement with the other sessions. `/aux/systems/board.md` has whose turn it is. Never upload over somebody.
- It is at https://github.com/esp32-systems/lisp-machine : `github.md`. **On a PC the program needs `lispm.world` next to it**, so every download has to have it.

## Things that would catch you out

- **The compiler compiles its own names.** A symbol that it treats specially when it meets it as a constant, or a variable with the same name as one of the running world's, goes wrong only when it compiles itself. `make -C source/lisp self` finds it.
- **A macro has to be loaded into the compiler as well as compiled into the world.** `compile-top` does it for new ones.
- **Build one application for the board at a time.** They share `sdkconfig.p4`, and two at once spoil each other.
- **The board's display is 24 bit only**, and the pixel hardware mustn't fill the picture at full speed : `hardware.md`.
- **`DSP_WIDTH` and the others aren't constants.** They are what was chosen when it started. Nothing may take the size for granted, nor keep an array of that size.
- **On the PC the window exists before the application starts**, so `DSPInitialise()` changes its size.
- A new display size is a line in `sizes[]` in `display.c`. Its clock must be one that the chip can make : `hardware.md`.
- ESP-IDF's build needs the repository to have a commit.
- `testdisplay` has no options on the board. `make compile MODE=1024x768`.
- **The board's allocator rounds big sizes up**, to 256K or 512K, so `_GetAt()` in `kernel.c` fills up with powers of two to reach its address.
- **The compiler's names are hidden from the reader** (`%seal` in `listener.lisp`), and the system's functions can't be defined again unless `*change-system*` is `T`.
- **There are only about 50K of internal RAM free on the board.** `IN_PSRAM` is for what is big and not wanted quickly. A driver that can't get any fails, sometimes without saying so.
- **`defvar` in two files with the same name silently shares it.** Look before choosing a name.
- After adding a function to the library, run `source/scripts/languagedoc.py`.
- **Every definition in the Lisp has a comment above it, as in the C** (the owner). `languagedoc.py` puts those of the public ones in `language.md`.
- `setf` doesn't know a structure's slots while the first world is made, so files that go in it use `%set-slot`.
