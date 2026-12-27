# Tests

| Test | How | How long |
| --- | --- | --- |
| The display, at every size | `build/testdisplay -headless -display 1024x768 -frames 70 -screenshot out.ppm`, and look at it | 2 seconds |
| The PC's RISC-V processor, with the 73 published tests | `make -C source/components/riscv/test test` | 4 seconds |
| The language, in the bootstrap's Lisp | `python3 -B source/bootstrap/lisp.py source/lisp/base/macros.lisp source/lisp/tests/base.lisp` | Under a second |
| The assembler, against GNU's | `python3 -B source/lisp/tests/assembler.py <seed>`, and again with `branches` after the seed | 3 seconds each |
| Speed, on the board | `make upload` in `source/tests/testspeed`, then `boardlog.py 22`. The results are in `hardware.md` | 20 seconds |
| The control link | `build/lispm -headless -control 6991`, then `control.py --port tcp:localhost:6991 shot` | 5 seconds |
