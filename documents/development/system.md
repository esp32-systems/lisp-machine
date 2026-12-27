# How the system works

A way in for anybody who is going to change it. `design.md` has the exact layouts and registers.

## From a key to an answer

1. **The keyboard** is read by the main loop, in C. `source/lispm/console.c` shows what is typed, and gives a finished line to Lisp.
2. **The listener** (`source/lisp/runtime/listener.lisp`) reads the line into lists.
3. **`eval`** (`runtime/evaluate.lisp`) gives each list to the compiler, which is in the machine all the time.
4. **The compiler** (`source/lisp/compiler`) makes RISC-V instructions, and the kernel puts them with the other code.
5. **They are run** : on the board by the processor, and on the PC by `source/components/riscv`, which follows the same instructions one at a time. Lisp can't tell which it is on.
6. **The answer** is printed, a character at a time, back to `console.c`.

## The parts

| Part | Where | In | |
| --- | --- | --- | --- |
| The compiler | `source/lisp/compiler` | Lisp | `analyse` understands the program, `generate` and `primitives` make instructions, `assembler` turns them into numbers, `world` writes the file |
| The runtime | `source/lisp/runtime` | Lisp | Numbers, data, text, structures and errors, `eval`, the library, the listener |
| The macros both need | `source/lisp/base` | Lisp | |
| The kernel | `source/components/kernel` | C | Memory and its collector, ways out, big numbers, errors, files, loading and saving worlds. The end of `kernel.c` has a half for the PC, and a half for the board |
| The processor | `source/components/riscv` | C | Only the PC has it |
| The bootstrap | `source/bootstrap/lisp.py` | Python | A small Lisp, which runs the compiler when there is no world yet |
| The program | `source/lispm` | C | Starts everything, and the main loop |
| The hardware | The rest of `source/components` | C | One interface for the PC and the board |

**The rule is that whatever can be Lisp is Lisp.** C is for what must be quick, or touch the hardware, or can't be written in Lisp, such as the collector.

## The world

Everything in Lisp's memory, in one file : the functions, the data and the compiler. It is always at the same addresses, so starting is only a copy. `build/lispm.world` is made from the source, and `(save-world)` writes one from a running machine. Both kinds open on the PC and on the board. The kernel's list of calls and the objects' layout are built into a world, so if you change either, add 1 to `KER_VERSION`, and old worlds will be refused.

## Memory

New objects are made in 128K of the chip's quick internal RAM. When that is full, the few that are still used are copied to PSRAM, and the rest is forgotten. Now and then all of PSRAM's objects are copied from one half to the other, which leaves the rubbish behind. **So any object can move whenever anything is allocated**, which is the first thing to remember in C.

## On the board

Lisp has a task of its own on core 0, as does the main loop, with the display, keyboard and card, which comes first when it has something to do. Core 1 is kept for sound and for drawing windows. Lisp and the main loop pass characters through queues. An error in Lisp, such as `(car 5)`, is caught by the kernel, which goes back to Lisp's own handler.

The kernel has to have one fixed address in PSRAM. `_GetAt()` in `kernel.c` gets it, and says so in the log if it can't.

## Changing it

| To change | Do this |
| --- | --- |
| A function of the library | Edit `runtime/library.lisp`, then `make -C source/lisp library`. You can try it first by typing it at the machine |
| Something that needs C | [The API](../api.md) |
| The compiler | Edit it, then `make -C source/lisp -j4 test`. **`self` is the test that matters** : the compiler has to compile itself to the same bytes |
| The collector | The same. The tests are also run with a collection at every allocation, which finds a pointer that was missed |

`aistatus.md` has the things that catch people out, `tests.md` the tests, and `plans.md` what is next.
