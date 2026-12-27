# Using it

**There is no Lisp yet.** It starts, and shows a page that says so.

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
