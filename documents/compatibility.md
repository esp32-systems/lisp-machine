# Compatibility with other Lisps

The language is a part of Common Lisp. What is here has Common Lisp's names, and is meant to behave as it does, so most of what is in a beginner's book works as printed. It isn't complete, and doesn't claim to follow the ANSI standard. This says where the edges are. The examples are run by a test.

## What there is

| | |
| --- | --- |
| Special forms | `quote function lambda if progn setq let let* flet labels macrolet block return-from symbol-macrolet tagbody go catch throw unwind-protect multiple-value-call multiple-value-prog1 the declare` |
| Functions | Closures, `&optional`, `&rest`, `&key`, with defaults and "supplied" variables, multiple values. A call in the last place is a jump, so a loop can be written as recursion |
| Macros | `defmacro`, with `&rest` and backquote |
| Numbers | Whole numbers of any size, and single floats. `sqrt exp log sin cos tan asin acos atan expt`, and `floor ceiling truncate round` of both kinds |
| Streams | `with-open-file`, `open`, `close`, `read`, `read-line`, `read-char`, `peek-char`, `read-byte`, `write-char`, `write-byte`, `with-output-to-string`, `with-input-from-string`, `*standard-output*` and the rest |
| Asking | `documentation`, `describe`, `apropos` |
| Data | Lists, vectors, strings, symbols, characters, hash tables (`eq`, `eql`, `equal`), structures with `:include` |
| Control | `loop` (below), `do`, `dolist`, `dotimes`, `case`, `ecase`, `typecase` |
| Errors | `handler-case`, `handler-bind`, `ignore-errors`, `define-condition`, `error`, `signal`, `assert` |
| Text | `format` with `~a ~s ~d ~x ~b ~o ~f ~c ~p ~% ~& ~~ ~{ ~} ~[ ~] ~@[ ~] ~^`, and widths |

`loop` knows `for` (`from to below by in on across = then being the hash-keys`), `with repeat while until do collect append sum count maximize minimize always thereis when unless else return finally`.

## What isn't there yet

| Missing | Instead, for now |
| --- | --- |
| In CLOS : metaclasses, `change-class`, `:allocation :class`, other method combinations, `shared-initialize`, `slot-missing` and its like | |
| `:io` for `open`, patterns in `directory`, pathnames | A name is a string |
| Fractions, double floats, complex numbers | `(/ 1 3)` is a float |
| Arrays of more than one dimension, and fill pointers | A vector of vectors |
| `setf` of `(values ...)`, `progv`, `define-compiler-macro` | `multiple-value-setq` |
| Restarts, and the debugger | `handler-case` |
| `disassemble` | |

The debugger is in the plan for version 1.0.

## Packages

`defpackage` (`:use :export :import-from :shadow :nicknames`), `in-package`, `use-package`, `export`, `import`, `shadow`, `find-symbol`, `symbol-package`, `do-symbols`, and `a:b`, `a::b` and `#:c`. The listener shows which you are in, when it isn't `COMMON-LISP-USER`.

```lisp
> (defpackage :shapes (:use :cl) (:export #:area))
#<PACKAGE SHAPES>
> (in-package :shapes)
#<PACKAGE SHAPES>
> (progn (defun area (r) (* 3 r r)) (defun secret () 42))
SECRET
> (in-package :cl-user)
#<PACKAGE COMMON-LISP-USER>
> (shapes:area 2)
12
> (shapes:secret)
Error : SECRET isn't exported by SHAPES
> (shapes::secret)
42
```

`:use :cl` is there if you leave `:use` out. `unintern`, `unexport`, `rename-package` and `delete-package` aren't here.

## Objects

`defclass` (several parents, `:initarg :initform :accessor :reader :writer`), `make-instance`, `slot-value`, `with-slots`, `with-accessors`, `defgeneric`, `defmethod` on any arguments, with `:before :after :around`, `(eql thing)`, `call-next-method` and `next-method-p`, and methods of your own for `initialize-instance` and `print-object`. Methods can be for structures and for the types `integer float number string symbol keyword list cons null vector character function` too.

```lisp
> (defclass shape () ((name :initarg :name :accessor name)))
SHAPE
> (defclass circle (shape) ((radius :initarg :radius :initform 1 :accessor radius)))
CIRCLE
> (defmethod describe-it ((s shape)) (format nil "a shape called ~a" (name s)))
DESCRIBE-IT
> (defmethod describe-it ((c circle)) (format nil "~a, of radius ~d" (call-next-method) (radius c)))
DESCRIBE-IT
> (defvar *c* (make-instance 'circle :name "Sun" :radius 7))
*C*
> (describe-it *c*)
"a shape called Sun, of radius 7"
> (with-slots (radius) *c* (incf radius 3))
10
> (defmethod describe-it ((n integer)) "a number")
DESCRIBE-IT
> (describe-it 5)
"a number"
```

**A class can be defined again while there are instances of it.** They get its new slots, with their first values, and keep the rest.

```lisp
> (defclass shape () ((name :initarg :name :accessor name) (colour :initform 'red :accessor colour)))
SHAPE
> (list (name *c*) (colour *c*) (radius *c*))
("Sun" RED 10)
```

Where a class is reached in two ways, it goes where it was last, which nearly always is the standard's order. `class-of` returns the class's name.

## What is different

**Fractions become floats**, unless the answer is whole.

```lisp
> (/ 10 5)
2
> (/ 1 4)
0.25
```

**The error's text comes from `report`.** In Common Lisp you would print the condition with `~a`.

```lisp
> (handler-case (error "No ~a" 'milk) (error (e) (report e)))
"No MILK"
```

**`print` starts a new line after what it prints**, not before it.

**A file is held whole while it is open.** What is printed to one goes to the storage when it is closed, or by `finish-output`. If a program stops in the middle of `with-open-file`, the file is as it was before.

**Any stream can do characters and bytes**, so `:element-type` is ignored. `directory` takes a folder, and gives the names in it.

**`elt` past the end of a list is `NIL`**, where Common Lisp has an error. Past the end of a vector is an error in both.

```lisp
> (elt '(1 2) 7)
NIL
> (aref (vector 1 2) 9)
Error : there is no such element 9 #(1 2)
```

**The system's functions are protected.** `(setq *change-system* t)` lets you define them again, which is how the machine can be changed while it runs. A mistake can stop it, so save first. The compiler's private names are hidden, so yours can be the same.

**Declarations are read and ignored**, as is `declaim`, except for `special`. Everything is always checked, and always compiled : there is no interpreter.

**Characters are 8 bits.** There is no Unicode.

## Bringing in a program

1. Its `defpackage` should work, if all that it uses is here.
2. `load` it from a file. The first thing that is missing is reported by name.
3. Look it up above, or see if it is easily written. A missing function can often be supplied in a line, such as

```lisp
> (defun hypotenuse (a b) (sqrt (+ (* a a) (* b b))))
HYPOTENUSE
> (hypotenuse 3 4)
5.0
```

Libraries from Quicklisp won't load, as nearly all of them need ASDF, and much that is in the list above.

## Other Lisps

| From | |
| --- | --- |
| **Common Lisp** (SBCL, CCL, LispWorks) | As above. Programs written here, that don't use the functions marked "ours" in `api.md`, should run there |
| **Emacs Lisp** | Close. Most of its `cl-lib` is here without the `cl-` : `cl-loop` is `loop`. Here variables are lexical unless made by `defvar`. There are no buffers |
| **Scheme, Racket** | The ideas are the same, but the names aren't. `define` is `defun` or `defvar`, `#t` and `#f` are `t` and `nil`, `set!` is `setf`, `begin` is `progn`, `null?` is `null`, and a function that is in a variable has to be called with `funcall`. The empty list is false here. There is no `call/cc` |
| **Clojure** | The least like it. Square and curly brackets mean nothing here, and data can be changed |
| **ZetaLisp, Interlisp** (the old Lisp machines) | Not compatible. What they share with Common Lisp works, but not Flavors, nor their windows |
