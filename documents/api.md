# Using the machine from a program

How to get at the machine from Lisp, at Lisp from the PC, and how to add to both. **At present that is text, files, memory and the internet.** The screen, mouse, sound and UEXT will be described here as each is done.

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
| 12, 14 | Make a thread, end one |
| 13, 17 | Sleep, wake one |
| 15 | Which thread this is |
| 16 | Milliseconds |
| 18 to 22 | A file's size, delete, rename, make a folder, read a folder |
| 23 | Square root, sine and so on |
| 24, 25 | A float as text, and back |

**`%service` checks very little.** A wrong argument can stop the machine, which the functions around it don't allow. Names that start with `%` are the system's own, and may change.
