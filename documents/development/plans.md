# Plan : the Lisp machine

## What the owner asked for (27th December 2026)

- A new Lisp machine, designed for the ESP32-P4-PC, running natively, with the twin on the PC, as `/aux/systems/common/reference.md` says.
- A Common Lisp subset, compiled to RISC-V on both, with a full window system.
- **Start clean** : nothing from the CADR project.
- The mouse has a left and a right button only. A standard PC keyboard. Internet access.
- No fixed display size. It starts at 1280 x 720. It is 24 bit : the owner chose 16, but the board can't show it.
- The board may be used, by agreement with the other sessions : `/aux/systems/board.md`.
- It is `/aux/systems/lisp-machine` here, and `esp32-systems/lisp-machine` on GitHub.

## Design

- **Place** : `/aux/systems/lisp-machine`, short name `lispm`, laid out as `reference.md` says.
- **A clean start** : nothing is taken from the CADR project, neither code nor design. Only the shared hardware parts come from outside, from the master copies in `/aux/systems/components`, with the build files and PC runtime from the C128. The rest is written new.
- **Twin** : the P4 runs the compiled code directly. The PC runs the same code in a small RISC-V interpreter, so one world file works on both.
- **C kernel, kept small** : starting up, memory, garbage collector, traps, and the shared framework (display, USB, sound, storage, network). Everything above it is Lisp.
- **Data** : 32 bit tagged words, 31 bit fixnums (`design.md`), bignums, and single floats that use the P4's FPU.
- **Memory** : the world is in the 32MB PSRAM. New objects start in fast internal RAM, and the survivors move out, so most collections are short.
- **Cores** : Lisp has core 0. Core 1 has drawing, sound, USB and the SD card, fed by queues. The P4's pixel hardware does large fills and copies if it measures faster.
- **Lisp threads** : several, taking turns on core 0, so a long calculation doesn't freeze the windows. They switch only at safe points that the compiler puts in.
- **Lisp on core 1** : not in 1.0, but allowed for. Each thread's state is reached through one register, never through globals, and phase 2 measures what both cores get when they use PSRAM together. If it is worth it, the first step is workers on core 1 with a small heap of their own, which are sent work and send back copies.
- **Internet** : the board's Ethernet, and the PC's own connection. Lisp has TCP connections as streams, `http` and `https` with certificates checked, and the time from the network. A request never stops the windows. Listening for connections, such as a listener reached from another computer, is off unless turned on, and needs a password.
- **Sound** : a synthesiser in software on core 1, with 16 voices. Each plays a wave drawn or worked out in Lisp, noise or a recorded sample, with its own envelope, filter, volume and pan. Lisp sends it timed notes, so music stays steady while Lisp is busy or collecting. Lisp can also send its own samples, and play WAV files. It is mixed in stereo, but the board's output is mono.
- **World file** : on the SD card in `/lispm`. `(save-world)` writes a new file, then swaps it in, so a power cut can't lose the old one.
- **Bootstrap** : the compiler is written in Lisp. A Python script runs it once to make the first world, and after that it compiles itself.
- **Keys** : Print Screen is the menu. Scroll Lock breaks into the Lisp debugger, with disassembly in lower case.
- **Display** : colour, 1280 x 720 at 60Hz to start with, which all the other systems use. 1024 x 768 is a setting. No size is built in : Lisp asks the display for its width and height, and windows, fonts and saved worlds adapt when it changes. The size is a setting, and an option on the PC.
- **Display driver** : the shared one is fixed at 1280 x 720, so this project's copy takes its size when it starts. The board's HDMI driver has a 1024 x 768 timing too, but it is untried here.
- **Colour depth** : 24 bit everywhere, which is all that the board can show : the screen, the strips and colour bitmaps, so nothing is converted (the owner, 27th December 2026). Lisp gives colours as red, green and blue, and only the lowest drawing functions know how a pixel is stored. Bitmaps of 1 bit are masks, and of 8 are smooth fonts.
- **Picture memory** : in PSRAM, as in the other systems here. Only what has changed is redrawn : core 1 builds it in strips in internal RAM, and DMA copies them out. The pointer is drawn into the strips too, so it doesn't flicker. Internal RAM (about 570K free) is shared between new objects, the strips and the busiest code, and phase 2 settles how much each gets.
- **Keyboard** : a standard USB PC keyboard, UK or US layout as a setting, with no special Lisp Machine keys. Editing uses the usual keys : arrows, Home, End, Ctrl-C, Ctrl-X, Ctrl-V, Ctrl-Z, Ctrl-S, and Tab to indent or complete.
- **Mouse** : left and right buttons only. Left selects and acts, right opens a menu of what can be done to the thing under the pointer. The middle button is never used.

## Phases

`[x]` done, `[ ]` to do. Each ends with a commit.

### 1. Documents and framework

- [x] The build, the PC's runtime and the shared components, with nothing in them of another machine.
- [x] The display's size and depth are chosen when it starts.
- [x] `testdisplay` on the PC, at 1280 x 720 and 1024 x 768, in 16 and 24 bit. (16 was taken out later.)
- [x] `control.py` : files, keys, mouse, pictures, the network, and what the cores do.
- [x] Both applications build for the board.

### 2. Speed probe

- [x] A test application : hand made RISC-V run from PSRAM and from internal RAM, with calls, allocation, and reads and writes, on one core and then both, with the display on. Fills and copies by the CPU, by DMA and by the pixel hardware.
- [x] Measured on the board.
- [x] 1280 x 720 and 1024 x 768 seen on the owner's monitor, in 24 bit. 16 bit can't be done : `hardware.md`.
- [x] How the internal RAM is divided : 256K is the L2 cache, 128K is for new objects, 64K for the strips being drawn, and the rest is for the system, the stacks and the busiest code.

### 3. The RISC-V interpreter for the PC

- [x] RV32IMAFC. **Done when** the published tests for that pass. They all do.

### 4. The compiler, and the first world

- [x] The object layout, the registers, and how a function is called : `development/design.md`.
- [x] The compiler, in Lisp, and the Python that runs it the first time.
- [x] **Done when** the compiler, compiled by itself, compiles itself to the same bytes. It does, on the PC (27th December 2026).

### 5. The runtime

- [x] The kernel on the board, running the same world as the PC.
- [x] The collector, numbers, strings, multiple values, structures, conditions, and compiling while it runs (`eval`, `defun`, `load`).
- [x] The everyday functions : `format`, `loop`, sorting, sequences, strings, and places worked out only once.
- [x] Streams, files, maths, and documentation strings.
- [x] Packages.
- [x] A simple CLOS.
- [x] Threads on core 0.
- [ ] **Done when** our tests and a chosen part of the ANSI tests pass, also with the collector run at every chance.

### 6. The listener

- [x] A listener on a plain text screen, the reader and the printer, and `control.py type`.
- [x] Saving the world, on the PC.
- [x] The same on the board, on its card. **Done when** a function typed in is there after a restart.

### 7. Windows

- [x] A blitter (`components/blitter`) : one interface, in C, that fills, copies (also over itself, for scrolling), draws text through a mask, blends, and keeps the pointer on top. Core 1 works through its queue. The PC does the same in C, to the same pixels.
- [ ] Make it quicker (phase 9). Core 1 does it all with the CPU : filling or scrolling the whole display takes 46ms, and a page of text 94ms. The pixel hardware fills at 365MB/s, but must be held back or it starves the display, and DMA copies at 106 to 140MB/s.
- [ ] Drawing in strips, fonts, the pointer, listener, editor, inspector and debugger. **Done when** a running window's code can be edited and it changes at once, and one world starts at every size.

### 8. The rest of the machine

- [ ] The menu (Print Screen), settings, sound, internet, UEXT. **Done when** a program fetches an `https` page, and plays a tune in time while a window is dragged.

### Documentation (the owner, 27th December 2026), written as the work goes on

The system is new, so there is nowhere else to look it up. Every example in these is run by a test, so that they stay right.

- [x] `tutorial.md` : how to use it, from the first thing typed to a program of your own that is saved. (Windows and the editor are to be added in phase 7.)
- [x] `language.md` : every function, macro and variable, made from the source.
- [x] A description of each one in it, from the comments in the source, which every definition has to have : `make -C source/lisp comments` checks.
- [x] `documentation`, which gives the same in the machine.
- [x] `compatibility.md` : what is the same as Common Lisp, what is different or missing, and how to bring in code from other Lisps.
- [x] `api.md` : how to get at the machine from Lisp : files, text, and adding to it in C.
- [ ] The screen, keyboard, mouse, sound, internet and UEXT in it, as each is done.
- [x] `books.md` : books and tutorials worth having, and which parts of them work here.
- [x] `development/system.md` : how it works inside : the kernel, the objects, the collector, the compiler, the world, and how to change them.
- [ ] **Done when** each phase's features are in them, and somebody could learn the machine from them alone.

### 9. Finishing

- [ ] Speed, the documents, the audit, GitHub, and a release.

## Not in version 1.0

Full ANSI, the full metaobject protocol, Lisp on core 1, and running the CADR's software.

## Put off till later

- Letters outside the 256 of Latin 1. Strings are 8 bits a character.
- More than four values from `values`, and more than four kept by `unwind-protect`.
- `reduce`, `map` and most sequence functions go by way of a list, so they are slow for long vectors.
- Floats print with six places, whatever they need.
- Fractions. `(/ 1 4)` is 0.25.
- **16 bit on the board.** The owner asked for it, and the hardware wouldn't : `hardware.md`. It is 24 bit instead, everywhere. A board with a version 3 chip might do it.
