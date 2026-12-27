# Plan : the Lisp machine

## What the owner asked for (27th December 2026)

- A new Lisp machine, designed for the ESP32-P4-PC, running natively, with the twin on the PC, as `/aux/systems/common/reference.md` says.
- A Common Lisp subset, compiled to RISC-V on both, with a full window system.
- **Start clean** : nothing from the CADR project.
- The mouse has a left and a right button only. A standard PC keyboard. Internet access.
- No fixed display size or colour depth. It starts at 1280 x 720. The owner chose 16 bit, but the board can only do 24.
- The board may be used, by agreement with the other sessions : `/aux/systems/board.md`.
- It is `/aux/systems/lisp-machine` here, and `esp32-systems/lisp-machine` on GitHub.

## Design

- **Place** : `/aux/systems/lisp-machine`, short name `lispm`, laid out as `reference.md` says.
- **A clean start** : nothing is taken from the CADR project, neither code nor design. Only the shared hardware parts come from outside, from the master copies in `/aux/systems/components`, with the build files and PC runtime from the C128. The rest is written new.
- **Twin** : the P4 runs the compiled code directly. The PC runs the same code in a small RISC-V interpreter, so one world file works on both.
- **C kernel, kept small** : starting up, memory, garbage collector, traps, and the shared framework (display, USB, sound, storage, network). Everything above it is Lisp.
- **Data** : 32 bit tagged words, 30 bit fixnums, bignums, and single floats that use the P4's FPU.
- **Memory** : the world is in the 32MB PSRAM. New objects start in fast internal RAM, and the survivors move out, so most collections are short.
- **Cores** : Lisp has core 0. Core 1 has drawing, sound, USB and the SD card, fed by queues. The P4's pixel hardware does large fills and copies if it measures faster.
- **Lisp threads** : several, taking turns on core 0, so a long calculation doesn't freeze the windows. They switch only at safe points that the compiler puts in.
- **Lisp on core 1** : not in 1.0, but allowed for. Each thread's state is reached through one register, never through globals, and phase 2 measures what both cores get when they use PSRAM together. If it is worth it, the first step is workers on core 1 with a small heap of their own, which are sent work and send back copies.
- **Internet** : the board's Ethernet, and the PC's own connection. Lisp has TCP connections as streams, `http` and `https` with certificates checked, and the time from the network. A request never stops the windows. Listening for connections, such as a listener reached from another computer, is off unless turned on, and needs a password.
- **Sound** : a synthesiser in software on core 1, with 16 voices. Each plays a wave drawn or worked out in Lisp, noise or a recorded sample, with its own envelope, filter, volume and pan. Lisp sends it timed notes, so music stays steady while Lisp is busy or collecting. Lisp can also send its own samples, and play WAV files. It is mixed in stereo, but the board's output is mono.
- **World file** : on the SD card in `/lispm`. `(save-world)` writes a new file, then swaps it in, so a power cut can't lose the old one.
- **Bootstrap** : the compiler is written in Lisp. A Python script runs it once to make the first world, and after that it compiles itself.
- **Keys** : Print Screen is the menu. Scroll Lock breaks into the Lisp debugger, with disassembly in lower case.
- **Display** : colour, 1280 x 720 at 60Hz to start with, which all the other systems use. 1024 x 768 is a setting. No size is built in : Lisp asks the display for its width, height and stride, and windows, fonts and saved worlds adapt when it changes. The size is a setting, and an option on the PC.
- **Display driver** : the shared one is fixed at 1280 x 720, so this project's copy takes its size when it starts. The board's HDMI driver has a 1024 x 768 timing too, but it is untried here.
- **Colour depth** : not built in either. 24 bit (2.8MB a picture), which is all that the board can show. The PC can do 16 as well, which keeps us honest. Lisp always gives colours as red, green and blue, 8 bits each, and only the lowest drawing functions know how a pixel is stored. Each bitmap has its own depth : 1 bit for masks, 8 for smooth fonts and palette pictures, and 16 or 24. They are converted when drawn, so saved worlds and pictures work at any depth.
- **Picture memory** : in PSRAM, as in the other systems here. Only what has changed is redrawn : core 1 builds it in strips in internal RAM, and DMA copies them out. The pointer is drawn into the strips too, so it doesn't flicker. Internal RAM (about 570K free) is shared between new objects, the strips and the busiest code, and phase 2 settles how much each gets.
- **Keyboard** : a standard USB PC keyboard, UK or US layout as a setting, with no special Lisp Machine keys. Editing uses the usual keys : arrows, Home, End, Ctrl-C, Ctrl-X, Ctrl-V, Ctrl-Z, Ctrl-S, and Tab to indent or complete.
- **Mouse** : left and right buttons only. Left selects and acts, right opens a menu of what can be done to the thing under the pointer. The middle button is never used.

## Phases

`[x]` done, `[ ]` to do. Each ends with a commit.

### 1. Documents and framework

- [x] The build, the PC's runtime and the shared components, with nothing in them of another machine.
- [x] The display's size and depth are chosen when it starts.
- [x] `testdisplay` on the PC, at 1280 x 720 and 1024 x 768, in 16 and 24 bit.
- [x] `control.py` : files, keys, mouse, pictures, the network, and what the cores do.
- [x] Both applications build for the board.

### 2. Speed probe

- [x] A test application : hand made RISC-V run from PSRAM and from internal RAM, with calls, allocation, and reads and writes, on one core and then both, with the display on. Fills and copies by the CPU, by DMA and by the pixel hardware.
- [x] Measured on the board.
- [x] 1280 x 720 and 1024 x 768 seen on the owner's monitor, in 24 bit. 16 bit can't be done : `hardware.md`.
- [ ] How the internal RAM is divided, decided from that.

### 3. The RISC-V interpreter for the PC

- [ ] RV32IMAFC, as much of it as the compiler uses. **Done when** the published tests for that pass.

### 4. The compiler, and the first world

- [ ] The object layout, the registers, and how a function is called : `development/design.md`.
- [ ] The compiler, in Lisp, and the Python that runs it the first time.
- [ ] **Done when** the compiler, compiled by itself, compiles itself to the same bytes.

### 5. The runtime

- [ ] The collector, numbers, strings, packages, conditions, multiple values, a simple CLOS, threads on core 0.
- [ ] **Done when** our tests and a chosen part of the ANSI tests pass, also with the collector run at every chance.

### 6. The listener

- [ ] Reader, printer, files, `control.py`'s typing, and saving the world. **Done when** a function typed in is there after a restart.

### 7. Windows

- [ ] Drawing in strips, fonts, the pointer, listener, editor, inspector and debugger. **Done when** a running window's code can be edited and it changes at once, and one world starts at every size and depth.

### 8. The rest of the machine

- [ ] The menu (Print Screen), settings, sound, internet, UEXT. **Done when** a program fetches an `https` page, and plays a tune in time while a window is dragged.

### 9. Finishing

- [ ] Speed, the documents, the audit, GitHub, and a release.

## Not in version 1.0

Full ANSI, the full metaobject protocol, Lisp on core 1, and running the CADR's software.

## Put off till later

- **16 bit on the board.** The owner asked for it, and the hardware wouldn't : `hardware.md`. It is 24 bit instead, and 16 can still be chosen on the PC. A board with a version 3 chip might do it.
