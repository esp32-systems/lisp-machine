# Installing the Lisp machine

It runs on the Olimex ESP32-P4-PC board, or on a Windows or Linux PC. It needs no ROMs, and nothing else. The files are at https://github.com/esp32-systems/lisp-machine/releases/latest.

## Installing it on the board

You need the file `lispm-board.bin`. You copy it to the board over USB with a program called esptool.

1. Go to https://github.com/espressif/esptool/releases and download the file for your computer. Its name includes `windows`, `linux` or `macos`.
2. Unpack it into a folder, and copy `lispm-board.bin` into the folder that contains the esptool program.
3. Plug a USB cable into your PC and the board's USB-C socket.
4. Open a terminal in that folder. On Windows, open the folder in Explorer, type `cmd` in the address bar and press Enter.
5. On Windows, type:

   ```
   esptool.exe write-flash 0 lispm-board.bin
   ```

   On Linux or a Mac, type:

   ```
   ./esptool write-flash 0 lispm-board.bin
   ```

When it has finished, the board restarts and runs the Lisp machine.

If you build it yourself, the file is `source/lispm/build/board/p4/firmware.factory.bin`.

An SD card isn't needed to start it, but your files, your settings and a saved world are kept on one. They go in a folder called `lisp-machine`, which it makes.

### The launcher

The launcher is a separate program that keeps seven emulators on the board. **The Lisp machine doesn't work with it**, as it is too big for one of its slots. `lispm-board.bin` replaces the launcher, if the board has it. To go back to the launcher, put its own file on the board again : https://github.com/esp32-systems/loader/releases/latest

### If it doesn't work

**esptool can't find the board.** Check that the cable is in the USB-C socket, and that it isn't a cable that only charges. If it still fails, tell esptool which port to use, by putting `--port COM3` (or whichever it is) before `write-flash`. On Windows, Device Manager shows this under "Ports".

**Linux says "Permission denied".** Type the command below, then log out and log in again:

```
sudo usermod -aG dialout $USER
```

**The port is busy.** Close any other program that is using the board, such as a serial terminal.

## Installing it on Windows

There is nothing to install: it runs from its own folder.

1. Unpack `lispm-windows.zip` into a folder, such as `C:\lispm`. Keep `lispm.exe`, `lispm.world` and `SDL3.dll` together: it doesn't start without them.
2. Double-click `lispm.exe`.

It can't fetch pages from the internet on Windows. Everything else is the same.

## Installing it on Linux

It is built on Ubuntu 24.04, so it is for that, or something newer.

1. Unpack `lispm-linux.tar.gz`. Keep `lispm`, `lispm.world` and `libSDL3.so.0` together.
2. Type `./lispm` in that folder.

`usage.md` says how to use it, and `tutorial.md` starts from the beginning.
