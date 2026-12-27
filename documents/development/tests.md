# Tests

| Test | How | How long |
| --- | --- | --- |
| The display, at every size and depth | `build/testdisplay -headless -display 1024x768x16 -frames 70 -screenshot out.ppm`, and look at it. 16 and 24 bit differ only in the text that says which it is | 2 seconds |
| Speed, on the board | `make upload` in `source/tests/testspeed`, then `boardlog.py 22`. The results are in `hardware.md` | 20 seconds |
| The control link | `build/lispm -headless -control 6991`, then `control.py --port tcp:localhost:6991 shot` | 5 seconds |
