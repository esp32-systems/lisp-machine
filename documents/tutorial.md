# A tutorial

This takes you from the first thing that you type to a program of your own, saved in the machine. It takes about an hour, and needs no Lisp, though it helps to have programmed in something. Every example here is run by a test, so what you see should be the same.

Type what comes after `> `, and press Enter. `usage.md` says how to start the machine.

## 1. Asking questions

The machine reads what you type, works out its value, and prints it.

```lisp
> (+ 1 2)
3
> (* 2 3 4)
24
> "hello"
"hello"
```

**The function comes first, inside the bracket.** `(+ 1 2)` is what other languages write as `1 + 2`. There is no order of precedence to learn, as the brackets say everything.

```lisp
> (* (+ 1 2) (- 10 4))
18
> (max 3 9 4)
9
> (expt 2 100)
1267650600228229401496703205376
```

Whole numbers can be as big as you like. `*` by itself is the last value, so that you can go on from it.

```lisp
> (* 6 7)
42
> (+ * 1)
43
```

If you haven't closed all the brackets, Enter goes to a new line and the machine waits for the rest. Backspace corrects the line that you are on.

## 2. Mistakes

You can't do any harm. The machine says what is wrong, and goes on.

```lisp
> (car 5)
Error : 5 isn't a LIST
> (square 5)
Error : SQUARE isn't a FUNCTION
> (/ 1 0)
Error : division by 0, in REM
```

## 3. Names

`defvar` makes a variable, and `setf` changes one. The stars are only a custom, for those that everything can see.

```lisp
> (defvar *lives* 3)
*LIVES*
> (setf *lives* (- *lives* 1))
2
> *lives*
2
```

Capitals and small letters are the same in names, and the machine prints them as capitals.

`let` makes variables that only last until its closing bracket.

```lisp
> (let ((width 4) (height 5))
    (* width height))
20
```

## 4. Functions

```lisp
> (defun square (n) (* n n))
SQUARE
> (square 12)
144
```

That was compiled to the processor's own instructions as you pressed Enter. **You can define it again at any time**, and everything that uses it uses the new one. That is how Lisp programs are written : with the machine running, a bit at a time.

`if` has a question, what to do if it is true, and what to do if not. In Lisp `nil` is false, and everything else is true.

```lisp
> (defun factorial (n)
    (if (= n 0)
        1
        (* n (factorial (- n 1)))))
FACTORIAL
> (factorial 20)
2432902008176640000
```

For more than two choices there is `cond`.

```lisp
> (defun size (n)
    (cond ((< n 10) 'small)
          ((< n 100) 'middling)
          (t 'large)))
SIZE
> (size 42)
MIDDLING
```

If you choose a name that the machine needs itself, it says so, and nothing is changed.

```lisp
> (defun list (a) a)
Error : the system uses this name, so choose another, or (setq *change-system* t) : LIST
```

If you forget what something does, ask. A string at the start of your own functions does the same for them.

```lisp
> (documentation 'max)
"The largest of some numbers."
> (defun double (x) "Twice a number." (* x 2))
DOUBLE
> (describe 'double)
DOUBLE is a function.
  Twice a number.
```

`(apropos "string")` lists everything with `string` in its name.

## 5. Lists

A list is what Lisp is named after. The `'` stops the machine from taking it as a function to call.

```lisp
> (defvar *shopping* '(eggs milk bread))
*SHOPPING*
> (first *shopping*)
EGGS
> (rest *shopping*)
(MILK BREAD)
> (length *shopping*)
3
> (push 'tea *shopping*)
(TEA EGGS MILK BREAD)
> (reverse *shopping*)
(BREAD MILK EGGS TEA)
```

`first` and `rest` have the older names `car` and `cdr`, which you will see in every book. `list` makes one from values, and `cons` puts one thing on the front.

```lisp
> (list 1 (+ 1 1) "three")
(1 2 "three")
> (cons 0 '(1 2))
(0 1 2)
```

## 6. Doing something to all of them

A function is a value too, written `#'` and its name. `lambda` makes one with no name.

```lisp
> (mapcar #'square '(1 2 3 4))
(1 4 9 16)
> (remove-if #'evenp '(1 2 3 4 5))
(1 3 5)
> (reduce #'+ '(1 2 3 4))
10
> (mapcar (lambda (n) (* n 100)) '(1 2 3))
(100 200 300)
> (sort (list 3 1 2) #'<)
(1 2 3)
```

## 7. Loops

```lisp
> (dotimes (i 3) (print i))
0
1
2
NIL
> (dolist (item '(tea milk)) (print item))
TEA
MILK
NIL
> (loop for i from 1 to 5 collect (square i))
(1 4 9 16 25)
> (loop for i from 1 to 100 sum i)
5050
```

The `NIL` is the loop's own value, which the machine prints as it does any other.

## 8. Text

`format` fills in the blanks : `~a` is anything, `~d` a number, and `~%` a new line. The `t` sends it to the screen. With `nil` there you get a string back.

```lisp
> (format t "~a has ~d lives~%" "The cat" 9)
The cat has 9 lives
NIL
> (format nil "~5d|~,2f" 42 3.14159)
"   42|3.14"
> (string-upcase "quietly")
"QUIETLY"
> (subseq "hello world" 0 5)
"hello"
```

(On the plain text screen, `~` looks like an arrow.)

## 9. Your own kinds of thing

```lisp
> (defstruct animal name legs)
ANIMAL
> (defvar *pet* (make-animal :name "Rex" :legs 4))
*PET*
> (animal-name *pet*)
"Rex"
> (setf (animal-legs *pet*) 3)
3
> (animal-legs *pet*)
3
```

## 10. A program : a telephone book

A hash table finds one thing from another. This keeps numbers by name.

```lisp
> (defvar *book* (make-hash-table :test 'equal))
*BOOK*
> (defun add (name number)
    (setf (gethash name *book*) number)
    name)
ADD
> (defun look-up (name)
    (or (gethash name *book*) "I don't know them"))
LOOK-UP
> (add "Ada" 1815)
"Ada"
> (add "Grace" 1906)
"Grace"
> (look-up "Ada")
1815
> (look-up "Alan")
"I don't know them"
```

Now a list of everybody, in order.

```lisp
> (defun show-book ()
    (let ((names nil))
      (maphash (lambda (name number) (push name names)) *book*)
      (dolist (name (sort names #'string<))
        (format t "~10a ~d~%" name (gethash name *book*)))
      (hash-table-count *book*)))
SHOW-BOOK
> (show-book)
Ada        1815
Grace      1906
2
```

## 11. Dealing with mistakes in a program

`handler-case` tries something, and says what to do if there is an error. `report` is the error's text.

```lisp
> (defun careful-divide (a b)
    (handler-case (/ a b)
      (error (e) (format nil "Sorry : ~a" (report e)))))
CAREFUL-DIVIDE
> (careful-divide 10 2)
5
> (careful-divide 1 0)
"Sorry : division by 0, in REM"
> (error "There are only ~d lives" 9)
Error : There are only 9 lives
```

## 12. Macros : adding to the language

A macro is a function that writes the program for you. It is given what was typed, not its value, and what it returns is what is compiled. `` ` `` is a pattern, and `,` a blank in it to fill in.

```lisp
> (defmacro twice (&rest what)
    `(progn ,@what ,@what))
TWICE
> (twice (format t "Hip hip hooray~%"))
Hip hip hooray
Hip hip hooray
NIL
> (macroexpand-1 '(twice (go-left)))
(PROGN (GO-LEFT) (GO-LEFT))
T
```

(The `T` is a second value, which says that it was a macro. A function can return several.)

`when`, `dolist`, `loop` and `defun` itself are all macros.

## 13. Keeping it

**The simplest way is to save the whole machine**, with everything that you have defined, and all your data in it :

    (save-world)

The next time that it is switched on it starts from there. `usage.md` says how to go back to the original.

A program can also be a file, which you can write on the PC with any editor, and send to the card :

    source/scripts/control.py put book.lisp /software/lisp-machine/book.lisp

`load` reads it, as if you had typed it. Here one is written from Lisp, and loaded.

```lisp
> (write-file "/software/lisp-machine/cube.lisp" "(defun cube (n) (* n n n))")
"/software/lisp-machine/cube.lisp"
> (load "/software/lisp-machine/cube.lisp")
T
> (cube 3)
27
```

Data can go in a file as well. `print` writes something so that `read` can read it again.

```lisp
> (with-open-file (s "/software/lisp-machine/people" :direction :output)
    (print '(("Ada" 1815) ("Grace" 1906)) s))
(("Ada" 1815) ("Grace" 1906))
> (with-open-file (s "/software/lisp-machine/people")
    (cadr (assoc "Grace" (read s) :test #'equal)))
1906
```

Files are the better way for anything that you want to keep for a long time, or to give to somebody else.

## 14. Windows

All of this has been in one window, the listener. The machine has more, and Print Screen shows its menu.

1. Choose "Editor". Type the function below. Tab puts a line where it should start.
2. Press Ctrl E, with the caret in it. That runs it, so `clock-text` is there now.
3. Do the same with the other three forms. The last one opens a window with the time in it.

<!-- -->

    (defun clock-text ()
      (multiple-value-bind (date time) (date-and-time)
        (format nil "~2,'0d:~2,'0d:~2,'0d" (car time) (cadr time) (caddr time))))

    (defstruct (clock (:include window)) (shown ""))

    (defmethod paint ((w clock))
      (clear-window w)
      (draw-text w 20 16 (clock-shown w) :font :big :colour :blue))

    (defmethod window-update ((w clock))
      (let ((now (clock-text)))
        (unless (equal now (clock-shown w))
          (setf (clock-shown w) now)
          (repaint w))))

    (open-window (make-clock :title "Clock" :x 700 :y 60 :width 220 :height 90))

Now, with the clock still going, change `:blue` to `:red` in `paint`, and press Ctrl E there. The clock is red from the next second. **That is what a Lisp machine is for** : nothing is stopped, built or started again.

If you make a mistake, F6 shows what was running, and a click on a name edits it.

`(add-to-menu "Clock" (lambda () (open-window (make-clock :title "Clock" :width 220 :height 90))))` puts it in the menu, and "Save the world" keeps it all.

[Using the machine from a program](api.md) has the rest : pictures, the mouse, tunes and the internet.

## Where next

- [Everything in the language](language.md)
- [What is different from Common Lisp](compatibility.md), before you type in something from a book
- [Books and tutorials](books.md)
- [Using the machine from a program](api.md)
