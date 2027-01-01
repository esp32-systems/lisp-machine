# Using it

**New to it ? Start it, and then follow [the tutorial](tutorial.md).** This page is about starting it, and its options.

It starts with a listener in a window. **Ctrl-F11**, or the right button on the desktop, shows the main menu.

| Command | In | |
| --- | --- | --- |
| `make run` | `source/lispm` | Build it for the PC, and run it. SDL3 and CMake are needed |
| `make compile` | `source/lispm` | Build it for the board. PlatformIO is needed |
| `make upload` | `source/lispm` | Build it, and send it to the board |

## Options, on the PC

| | |
| --- | --- |
| `<file>` | Start this file, from anywhere on the PC. It can be before or after the options |
| `-start <file>` | Start one that is on the storage |
| `-display <mode>` | The display's size : `1024x768`. It is `1280x720` if not given. The PC takes any size. The board can be 1280 x 720 or 1024 x 768 |
| `-storage <dir>` | The directory used as the SD card |
| `-headless`, `-control [port]` | No window, and the link for `control.py` |
| `-frames <n>`, `-screenshot <file>` | Stop after so many frames, and save the picture |
| `-uart` | UEXT's serial port, as TCP port 6511 |

`source/scripts/control.py` copies files, types, moves the mouse and saves the picture : [control.md](control.md). In the Windows and Linux downloads it is beside the emulator, as `control.py`, and needs Python 3.

## Windows

| | |
| --- | --- |
| Pull a title, or the corner at the bottom right | Move a window, or change its size |
| The right button on a title | Close it, put it at the back, or make it as big as the display |
| The right button in a window | Its own menu |
| Ctrl-F11, or the right button on the desktop | The main menu. The arrow keys and Enter work in menus too |
| Alt and Tab | The next window |
| The wheel | Go up and down |

The main menu has a listener, the editor, the files on the storage, what went wrong last, settings, and "Save the world". `add-to-menu` puts your own programs there.

**Settings** are the volume, the keyboard (US or UK), the colours, the time zone, and the display's size, which is used from the next start. They are in `/software/lisp-machine/settings`. If the display can't be seen after changing its size, delete that file.

## The editor

`(edit "/software/lisp-machine/program.lisp")` edits a file, and `(edit 'name)` a function that you wrote. `(edit)` is an empty one.

| | | | |
| --- | --- | --- | --- |
| Ctrl E | Run the form that the caret is in | F5 | Run it all |
| Ctrl S | Save | F6 | What went wrong, and where |
| Ctrl X, C, V | Cut, copy, paste | Ctrl Z, Ctrl Y | Undo, and do it again |
| Ctrl F, F3 | Find, and the next one | Tab | Put the line, or what is selected, where it should start |

A function that is run is changed at once, also in windows that are open and using it.

## The listener

Type Lisp, and Enter. It is compiled and run, and its values are printed. If a bracket is still open it waits for the rest. `*`, `**` and `***` are the last three values. An error is reported, and you can go on.

F6 shows where the last error was, and Ctrl C stops what is running.

`control.py -r type '(+ 1 2)\n'` types it for you, on the PC version started with `-control`.

`(save-world)` saves everything as `/software/lisp-machine/world` on the storage, and the machine starts with that from then on. `-first` starts with the original one. **After a new version is put on the board, the saved world is still the old one**, with the old library. Move `/software/lisp-machine/world` out of the way with `control.py mv` to get the new one. Keep your own programs in files, which `load` will bring into it. A new file is written before the old one goes, so a power cut doesn't lose both.

## The launcher

On a board with the launcher, which keeps several systems in its flash, **Shift-Pause goes to the launcher's menu**, and so does Ctrl-Alt-AltGr with Shift. The machine is stopped at once, as when the board is reset. Without the launcher it does nothing.
