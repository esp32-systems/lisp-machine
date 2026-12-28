# GitHub, and putting it on the board

It is at https://github.com/esp32-systems/lisp-machine. `.github/workflows/build.yml` has GitHub build three things, each time `main` is pushed (unless only `development` or `components` documents changed) :

| | |
| --- | --- |
| `lispm-linux` | The program, its first world, and SDL3. Built on Ubuntu 24.04, so for that or newer |
| `lispm-windows` | The same. It is built on Linux, then started on Windows |
| `lispm-board` | One file for the board, `lispm-board.bin`, which has the world in it |

They are at the bottom of the run's page, under "Actions", and are kept for 90 days.

## A release

**First check that it basically works, on the PC and on the board** (the owner, 25th December 2026), with the commit that is to be released. Run the tests in `tests.md`. Then :

```
git tag v1.0
git push origin v1.0
```

That builds them again, and makes a release with all three, the documents and the licence. **Then test the release's own files** : download them, run the Linux and Windows programs, and put the `.bin` on the board. Write in the release what was checked.

## The board

| | |
| --- | --- |
| `python3 source/scripts/flash.py` | Fetch GitHub's latest, and put it on the board. It needs `gh`, signed in |
| `python3 source/scripts/flash.py lispm-board.bin` | A file |
| `make upload`, in `source/lispm` | Build it here, and send it |

The SD card isn't touched, so **a world that was saved there is still the one that starts**, with the old library : `../usage.md`.
