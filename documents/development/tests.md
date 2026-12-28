# Tests

| Test | How | How long |
| --- | --- | --- |
| The display, at every size | `build/testdisplay -headless -display 1024x768 -frames 70 -screenshot out.ppm`, and look at it | 2 seconds |
| The PC's RISC-V processor, with the 73 published tests | `make -C source/components/riscv/test test` | 4 seconds |
| Lisp, from the bottom up : the language in the bootstrap's Lisp, the compiler's first half, the assembler against GNU's (`SEED=n` for other instructions), compiled code and the runtime, also with the collector run at every chance, forms typed to a running world, and the compiler compiling itself to the same bytes | `make -C source/lisp -j4 test` | 35 seconds |
| Every example in the documents | `make -C source/lisp -j3 documents` | 3 seconds |
| Every definition in the Lisp has a comment, and `language.md` is up to date | `make -C source/lisp comments` | At once |
| Compiled Lisp on the board, with the same world as the PC. | `make -C source/lisp runtime`, `make upload` in `source/tests/testlisp`, then `boardlog.py 10` | A minute and a half |
| Speed, on the board | `make upload` in `source/tests/testspeed`, then `boardlog.py 22`. The results are in `hardware.md` | 20 seconds |
| The control link | `build/lispm -headless -control 6991`, then `control.py --port tcp:localhost:6991 shot` | 5 seconds |
| The blitter, against a slow and simple one | `make -C source/tests/testblitter emulator`, then `build/testblitter -headless`. `make upload` for the board, then `boardlog.py 18` | 5 seconds, or a minute |
| The synthesiser : what it plays is measured | `make -C source/components/sound/test` | 2 seconds |
| The sound functions | `source/tests/testsound/run.py`, or with `/dev/ttyACM0` for the board | 10 seconds, or 40 |
| Settings, the menu, UEXT's serial port, and typing quickly | `source/tests/testsettings/run.py` | 10 seconds |
| The internet functions, with servers of its own on this PC | `source/tests/testinternet/run.py` | 10 seconds |
