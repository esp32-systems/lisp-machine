# Using the machine from a program

How to get at the machine from Lisp, at Lisp from the PC, and how to add to both. These functions are ours, not Common Lisp's. The examples are run by a test.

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
| `(save-world)`, `(save-world name)` | Save everything. `/software/lisp-machine/world` is what the machine starts with |
| `(documentation 'car)`, `(describe 'car)`, `(apropos "string")` | What the machine knows about itself |

Text on the screen, and what is typed, are Common Lisp's : `print`, `princ`, `format`, `read-line`, `read`, `y-or-n-p`.

### Files

| Function | |
| --- | --- |
| `(with-open-file (s name :direction :output) ...)` | Common Lisp's, for reading or writing a file bit by bit |
| `(probe-file name)`, `(file-size name)` | Is there one, and how many bytes |
| `(delete-file name)`, `(rename-file name new)` | |
| `(directory folder)` | The names in it. Those of folders end with `/` |
| `(make-directory folder)` | |
| `(make-function-stream name :writer f :reader g)` | A stream that is whatever you like |

A name that starts with `/` is on the storage : the board's SD card, or the PC's `-storage` directory. The card is shared with other systems, so keep to `/software/lisp-machine`.

```lisp
> (write-file "/software/lisp-machine/note" "Remember the milk")
"/software/lisp-machine/note"
> (read-file "/software/lisp-machine/note")
"Remember the milk"
> (length (read-file "/software/lisp-machine/note"))
17
> (read-file "/software/lisp-machine/nothing")
Error : there is no such file "/software/lisp-machine/nothing"
> (eval (read-from-string "(+ 1 2)"))
3
> (funcall (compile nil '(lambda (x) (* x 2))) 21)
42
```

A stream of your own only needs a function that is given each character's code :

```lisp
> (defvar *count* 0)
*COUNT*
> (defvar *counter* (make-function-stream "Counter" :writer (lambda (code) (incf *count*))))
*COUNTER*
> (format *counter* "~a and ~a" 1 2)
NIL
> *count*
7
```

Strings are 8 bit, so a file of any kind can be read into one, up to 3.75MB. `(char-code (char s i))` is a byte of it.

## The internet

The board uses its Ethernet, and the PC its own connection. Only the thread that asks waits, so the windows carry on. What goes wrong is a `network-error`, which `handler-case` can catch.

| Function | |
| --- | --- |
| `(fetch address)` | A page, or any file, as a string. The address starts with `http://` or `https://` |
| `(fetch-file address name)` | The same, kept in a file. It returns how many bytes there were |
| `(open-connection host port)` | Connect to another computer. It returns a stream, for `format`, `read-line` and the rest |
| `(network-state)` | `:ready`, `:off`, `:broken`, `:no-cable`, or `:no-address`. Then this machine's address |
| `(get-universal-time)` | Common Lisp's : seconds since 1900 |
| `(date-and-time)` | Lists of the year, month and day, and of the hour, minute and second. Then the day of the week, 0 for Monday |

- A page that has moved is followed. Certificates are checked, with their dates, so `https` on the board waits for the clock, which is set from the internet.
- What is printed to a connection is sent at the end of each line, or by `finish-output`. `close` it, or use `with-open-stream`, which does.
- A page is held in memory while it is fetched.

## Sound

There are 16 voices. Notes are given with the time that they start, so a tune is steady whatever else the machine is doing. The board's jack plays left and right mixed.

| Function | |
| --- | --- |
| `(play-note pitch seconds ...)` | A pitch is a number, 60 for the middle C, or a name such as `c4`, `f#3` or `bb5`. It returns at once |
| `(play-tune notes ...)` | A list of notes : a pitch for one beat, `(pitch beats)`, `NIL` for a rest, and a list of pitches for a chord. It returns when the tune will end, to start another part by |
| `(make-wave name f)` | A sound of your own. `f` is given how far round the wave it is, 0 to 1, and returns -1 to 1 |
| `(load-sound file name)`, `(play-sound name ...)` | A recording : a WAV file of 8 or 16 bits |
| `(beep)`, `(silence)`, `(set-volume 50)` | |
| `(sound-time)` | Seconds, which `:at` is measured by |
| `(pitch 'a4)`, `(frequency 'a4)` | 69, and 440.0 |

`play-note` and `play-tune` take these as well. `play-tune` also has `:tempo`, in beats a minute.

| | |
| --- | --- |
| `:sound` | `:sine`, `:triangle`, `:sawtooth`, `:square`, `:noise`, or one from `make-wave` |
| `:volume`, `:pan` | 0 to 1, and -1 for the left to 1 for the right |
| `:attack`, `:decay`, `:sustain`, `:release` | How it starts and ends : three times in seconds, and `:sustain`, the level it is held at, 0 to 1 |
| `:cutoff` | What is above this many hertz is quieter |
| `:slide` | A pitch to slide to |
| `:at` | When |

    (play-tune '(c4 e4 g4 (c5 2) nil ((c4 e4 g4) 4)) :tempo 140 :sound :square :cutoff 2000)
    (make-wave :organ (lambda (x) (/ (+ (sin (* x 6.2832)) (sin (* x 12.566)) (sin (* x 25.133))) 3)))
    (play-note 'a3 2 :sound :organ)

```lisp
> (mapcar #'pitch '(c4 a4 "f#3" "bb5"))
(60 69 54 82)
> (frequency 'a4)
440.0
```

## Windows, the mouse and the keyboard

A kind of window is a structure that includes `window`, and methods that say what it does. All of them have something that they do if you don't write one.

| Method | When |
| --- | --- |
| `(paint w)` | It has to be drawn. Never draw at any other time but by `(repaint w)`, or in answer to one of these |
| `(key-typed w key)` | A character, or a name such as `:up`, `:f1` or `:page-down`. `*shift*`, `*control*` and `*alt*` are `T` while they are held |
| `(mouse-pressed w x y button)`, `(mouse-dragged w x y)`, `(mouse-released w x y)` | `button` is `:left` or `:right` |
| `(wheel-turned w clicks)` | |
| `(window-menu w)` | What the right button shows : a list of `("text" . function)`, and `NIL` for a line across |
| `(window-update w)` | Again and again, about every 5ms. It is for what moves |
| `(window-resized w)`, `(window-closed w)`, `(window-restarted w)` | |

| Function | |
| --- | --- |
| `(open-window w)`, `(close-window w)`, `(raise-window w)`, `(lower-window w)` | |
| `(shape-window w x y width height)`, `(name-window w title)` | |
| `(inside-width w)`, `(inside-height w)` | How much of it there is to draw in |
| `(clear-window w)`, `(fill-rectangle w x y width height colour)`, `(draw-rectangle ...)`, `(blend-rectangle ...)` | A colour is `#xRRGGBB`, or a name such as `:red` |
| `(draw-line w x y x2 y2 colour)`, `(draw-circle w x y radius colour :filled t)` | |
| `(draw-text w x y "text" :font :sans :colour :black :paper :white)` | It returns where the text ended. The fonts are `:mono`, `:bold`, `:sans`, `:title`, `:big` and `:small` |
| `(draw-picture w x y width height bytes)` | A string of red, green and blue bytes |
| `(show-menu items)`, `(ask "Question" "" f)`, `(notify "text")` | A menu, a line to be typed, and something to be read |
| `(add-to-menu "Text" f)` | Something of yours in the main menu |

So this is a window to draw in with the mouse :

    (defstruct (sketch (:include window)) dots)
    (defmethod paint ((w sketch))
      (clear-window w)
      (dolist (d (sketch-dots w)) (draw-circle w (car d) (cdr d) 4 :blue :filled t)))
    (defmethod mouse-dragged ((w sketch) x y)
      (push (cons x y) (sketch-dots w))
      (draw-circle w x y 4 :blue :filled t))
    (open-window (make-sketch :title "Sketch" :x 300 :y 200))

**A method can be changed while the window is open**, and it does the new thing at once. If one goes wrong it is reported, and the rest carry on.

## Settings

`(setting :volume)` is one, and `(change-setting :volume 50)` changes it. They are kept in `/software/lisp-machine/settings`, and not in the world. Your programs can keep things there too, under names of their own.

| | |
| --- | --- |
| `:volume` | 0 to 100 |
| `:keyboard` | `:us` or `:uk` |
| `:colours` | `:blue`, `:green`, `:grey`, `:red` or `:night` |
| `:zone` | The time zone, such as `"UK"`. `*zones*` has them all. It is for the board, as the PC knows its own |
| `:display` | `"1280x720"` or `"1024x768"`, from the next start |

## The board's UEXT connector

**Everything on it is 3.3V, and more will damage the board.** RS-232 needs a converter. Each part has its pins from when it is first used until the machine is started again.

| Pin | | Pin | |
| --- | --- | --- | --- |
| 1 | 3.3V | 2 | Ground |
| 3 | Serial, out | 4 | Serial, in |
| 5 | I2C clock | 6 | I2C data |
| 7 | SPI in | 8 | SPI out |
| 9 | SPI clock | 10 | SPI select |

| Function | |
| --- | --- |
| `(open-serial 9600)` | A stream, for `format`, `read-line` and the rest. `:bits` and `:parity` (`:none`, `:odd`, `:even`) can follow. On the PC it is TCP port 6511, if the machine was started with `-uart` |
| `(serial-send "text")`, `(serial-receive)` | Bytes as they are. The second doesn't wait |
| `(i2c-devices)` | The addresses that answer |
| `(i2c address bytes count)` | Write a list of bytes, then read so many. A list of them, or `NIL` if nothing answered |
| `(spi bytes :hertz 1000000 :mode 0)` | Send bytes, and return as many. The select is low while it does |
| `(read-pin 7)`, `(read-pin 7 t)`, `(write-pin 8 1)` | A pin by itself. `T` is for one that is to be 1 when nothing is connected |

    (i2c #x50 '(0) 8)           the first 8 bytes of a small EEPROM

It has only been tried with nothing connected.

## Threads

Several things can go on at once. They take turns of about 10ms.

| Function | |
| --- | --- |
| `(start-thread f :name "...")` | Start a function in a thread of its own |
| `(join-thread x)` | Wait for it to end, and return what the function did |
| `(sleep seconds)`, `(thread-yield)`, `(wait-until f)` | Wait |
| `(all-threads)`, `(current-thread)`, `(thread-alive-p x)`, `(destroy-thread x)` | |
| `(make-lock :name "...")`, `(with-lock lock ...)` | One thread at a time |
| `(without-interrupts ...)` | Something short that no other thread may see half done |
| `(milliseconds)`, `(time form)` | |

```lisp
> (defvar *thread* (start-thread (lambda () (loop for i from 1 to 1000 sum i)) :name "Sum"))
*THREAD*
> (join-thread *thread*)
500500
> (defvar *lock* (make-lock))
*LOCK*
> (with-lock *lock* (+ 1 2))
3
```

A thread has its own bindings of special variables, so what `let` does to one isn't seen by the others. An error ends only its own thread. The hash tables can be shared. Anything else that two threads change needs a lock. A saved world has only the listener's thread in it.

**A loop's variable is shared by functions made in the loop**, so give each thread its own : `(let ((i i)) (start-thread (lambda () ... i ...)))`.

## From the PC

`source/scripts/control.py` works the machine from outside, over the board's USB-C cable, or with `-r` the PC version that was started with `-control`.

| Command | |
| --- | --- |
| `load program.lisp` | Send a file to `/software/lisp-machine`, and load it |
| `type '(+ 1 2)\n'` | Type it. `type @file` types what is in a file |
| `put program.lisp /software/lisp-machine/program.lisp` | Send a file |
| `get /software/lisp-machine/world mine.world` | Fetch one. A world from the board opens on the PC, and the other way round |
| `shot picture.png` | Save the picture |

So this sends a program to the board and runs it :

    source/scripts/control.py load game.lisp

[control.md](control.md) has all of them.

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
| 12, 14 | Make a thread, end one |
| 13, 17 | Sleep, wake one |
| 15 | Which thread this is |
| 16 | Milliseconds |
| 18 to 22 | A file's size, delete, rename, make a folder, read a folder |
| 23 | Square root, sine and so on |
| 24, 25 | A float as text, and back |

**`%service` checks very little.** A wrong argument can stop the machine, which the functions around it don't allow. Names that start with `%` are the system's own, and may change.
