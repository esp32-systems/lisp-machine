# Using it

**New to it ? Start it, and then follow [the tutorial](tutorial.md).** This page is about starting it, and its options.

It starts with a listener on a plain text screen. There are no windows yet.

| Command | In | |
| --- | --- | --- |
| `make run` | `source/lispm` | Build it for the PC, and run it. SDL3 and CMake are needed |
| `make compile` | `source/lispm` | Build it for the board. PlatformIO is needed |
| `make upload` | `source/lispm` | Build it, and send it to the board |

## Options, on the PC

| | |
| --- | --- |
| `-display <mode>` | The display's size : `1024x768`. It is `1280x720` if not given. The PC takes any size. The board can be 1280 x 720 or 1024 x 768 |
| `-storage <dir>` | The directory used as the SD card |
| `-headless`, `-control [port]` | No window, and the link for `control.py` |
| `-frames <n>`, `-screenshot <file>` | Stop after so many frames, and save the picture |

`source/scripts/control.py -h` lists what it can do : copy files, press keys, move the mouse, and save the picture.

## The listener

Type Lisp, and Enter. It is compiled and run, and its values are printed. If a bracket is still open it waits for the rest. `*`, `**` and `***` are the last three values. An error is reported, and you can go on.

`control.py -r type '(+ 1 2)\n'` types it for you, on the PC version started with `-control`.

`(save-world)` saves everything as `/lispm/world` on the storage, and the machine starts with that from then on. `-first` starts with the original one. **After a new version is put on the board, the saved world is still the old one**, with the old library. Move `/lispm/world` out of the way with `control.py mv` to get the new one. Keep your own programs in files, which `load` will bring into it. A new file is written before the old one goes, so a power cut doesn't lose both.
