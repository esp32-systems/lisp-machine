# Using the machine from a program

How to get at the machine from Lisp, at Lisp from the PC, and how to add to both. **At present that is text, files and memory.** The screen, mouse, sound, the internet and UEXT come with phases 7 and 8 of the plan, and will be described here as each is done.

These functions are ours, not Common Lisp's. The examples are run by a test.

## From Lisp

| Function | |
| --- | --- |
| `(read-file name)` | The whole of a file, as a string. An error if there isn't one |
| `(write-file name text)` | Write a string to a file, in place of any that was there |
| `(load name)` | Read a file of Lisp, and compile and run each form |
| `(read-from-string text)` | The first form in some text, not run |
| `(eval form)` | Compile and run a form |
| `(compile nil '(lambda ...))` | Make a function from a list |
| `(report condition)` | An error, as text |
| `(save-world)`, `(save-world name)` | Save everything. `/lispm/world` is what the machine starts with |
| `(read-line)` | A line that is typed |
| `(write-string text)`, `(write-line text)`, `(princ x)`, `(print x)`, `(format t ...)` | Text on the screen |

A name that starts with `/` is on the storage : the board's SD card, or the PC's `-storage` directory. The card is shared with other systems, so keep to `/lispm`.

```lisp
> (write-file "/lispm/note" "Remember the milk")
"/lispm/note"
> (read-file "/lispm/note")
"Remember the milk"
> (length (read-file "/lispm/note"))
17
> (read-file "/lispm/nothing")
Error : there is no such file "/lispm/nothing"
> (eval (read-from-string "(+ 1 2)"))
3
> (funcall (compile nil '(lambda (x) (* x 2))) 21)
42
```

Strings are 8 bit, so a file of any kind can be read into one, up to 3.75MB. `(char-code (char s i))` is a byte of it.

## From the PC

`source/scripts/control.py` works the machine from outside, over the board's USB-C cable, or with `-r` the PC version that was started with `-control`.

| Command | |
| --- | --- |
| `type '(+ 1 2)\n'` | Type it. `type @file` types what is in a file |
| `put program.lisp /lispm/program.lisp` | Send a file |
| `get /lispm/world mine.world` | Fetch one. A world from the board opens on the PC, and the other way round |
| `shot picture.png` | Save the picture |

So this sends a program to the board and runs it :

    source/scripts/control.py put game.lisp /lispm/game.lisp
    source/scripts/control.py type '(load "/lispm/game.lisp")\n'

## Adding to the machine, in C

Lisp reaches C through **`%service`**, which has a number and three arguments. `(%service 5 name nil nil)` is what is inside `read-file`. To add one :

1. Add a `case` to `_KService()` in `source/components/kernel/src/kernel.c`. The arguments are `a[0]` to `a[2]`, and the answer goes in `x[A0]`.
2. A small whole number `n` is `n << 1 | 1`, and `KER_NIL` is `nil`. `_Error("text",value)` is an error that Lisp can catch.
3. **Anything that allocates can move every object**, so don't keep a C pointer to one across it. Read it again from `x[]`.
4. Write a Lisp function around it, with a proper name, in `source/lisp/runtime/library.lisp`, and a test in `source/lisp/tests/library.txt`.
5. `make -C source/lisp -j4 test`, and add it to the tables here.

| Number | |
| --- | --- |
| 0 | End, with a number |
| 1, 9 | Put a character, get one |
| 2 | Make an object : its type, size, and what to fill it with |
| 3 | Collect everything now |
| 4 | The arithmetic that compiled code doesn't do itself |
| 5, 6 | Read a file, write one |
| 7 | Add compiled code |
| 8 | Say which function errors go to |
| 10 | How big the old objects are, in K |
| 11 | Save the world |

**`%service` checks very little.** A wrong argument can stop the machine, which the functions around it don't allow. Names that start with `%` are the system's own, and may change.
