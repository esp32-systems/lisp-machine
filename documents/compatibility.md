# Compatibility with other Lisps

The language is a part of Common Lisp. What is here has Common Lisp's names, and is meant to behave as it does, so most of what is in a beginner's book works as printed. It isn't complete, and doesn't claim to follow the ANSI standard. This says where the edges are. The examples are run by a test.

## What there is

| | |
| --- | --- |
| Special forms | `quote function lambda if progn setq let let* flet labels macrolet block return-from tagbody go catch throw unwind-protect multiple-value-call multiple-value-prog1 the declare` |
| Functions | Closures, `&optional`, `&rest`, `&key`, with defaults and "supplied" variables, multiple values. A call in the last place is a jump, so a loop can be written as recursion |
| Macros | `defmacro`, with `&rest` and backquote |
| Numbers | Whole numbers of any size, and single floats |
| Data | Lists, vectors, strings, symbols, characters, hash tables (`eq`, `eql`, `equal`), structures with `:include` |
| Control | `loop` (below), `do`, `dolist`, `dotimes`, `case`, `ecase`, `typecase` |
| Errors | `handler-case`, `handler-bind`, `ignore-errors`, `define-condition`, `error`, `signal`, `assert` |
| Text | `format` with `~a ~s ~d ~x ~b ~o ~f ~c ~p ~% ~& ~~ ~{ ~} ~[ ~] ~^`, and widths |

`loop` knows `for` (`from to below by in on across = then being the hash-keys`), `with repeat while until do collect append sum count maximize minimize always thereis when unless else return finally`.

## What isn't there yet

| Missing | Instead, for now |
| --- | --- |
| CLOS : `defclass`, `defgeneric`, `defmethod` | `defstruct` with `:include`, and `typecase` |
| Streams : `with-open-file`, `read-line` from a file | `read-file` and `write-file`, which do whole files (`api.md`) |
| Fractions, double floats, complex numbers | `(/ 1 3)` is a float |
| `sqrt`, `exp`, `log`, `sin` and the rest. `floor` and `truncate` of a float | |
| Arrays of more than one dimension, and fill pointers | A vector of vectors |
| `setf` of `(values ...)`, `symbol-macrolet`, `progv`, `define-compiler-macro` | `multiple-value-setq` |
| Restarts, and the debugger | `handler-case` |
| `documentation`, `time`, `disassemble` | |

CLOS, streams, `documentation` and the debugger are in the plan for version 1.0.

## Packages

`defpackage` (`:use :export :import-from :shadow :nicknames`), `in-package`, `use-package`, `export`, `import`, `shadow`, `find-symbol`, `symbol-package`, `do-symbols`, and `a:b`, `a::b` and `#:c`. The listener shows which you are in, when it isn't `COMMON-LISP-USER`.

```lisp
> (defpackage :shapes (:use :cl) (:export #:area))
#<PACKAGE>
> (in-package :shapes)
#<PACKAGE>
> (progn (defun area (r) (* 3 r r)) (defun secret () 42))
SECRET
> (in-package :cl-user)
#<PACKAGE>
> (shapes:area 2)
12
> (shapes:secret)
Error : SECRET isn't exported by SHAPES
> (shapes::secret)
42
```

`:use :cl` is there if you leave `:use` out. `unintern`, `unexport`, `rename-package` and `delete-package` aren't here.

## What is different

**Fractions become floats**, unless the answer is whole.

```lisp
> (/ 10 5)
2
> (/ 1 4)
0.250000
```

**The error's text comes from `report`.** In Common Lisp you would print the condition with `~a`.

```lisp
> (handler-case (error "No ~a" 'milk) (error (e) (report e)))
"No MILK"
```

**`elt` past the end of a list is `NIL`**, where Common Lisp has an error. Past the end of a vector is an error in both.

```lisp
> (elt '(1 2) 7)
NIL
> (aref (vector 1 2) 9)
Error : there is no such element 9 #(1 2)
```

**A structure prints only as its type.** You can't read it back.

```lisp
> (defstruct point x y)
POINT
> (make-point :x 1 :y 2)
#<POINT>
```

**The system's functions are protected.** `(setq *change-system* t)` lets you define them again, which is how the machine can be changed while it runs. A mistake can stop it, so save first. The compiler's private names are hidden, so yours can be the same.

**Declarations are read and ignored**, as is `declaim`, except for `special`. Everything is always checked, and always compiled : there is no interpreter.

**Characters are 8 bits.** There is no Unicode.

## Bringing in a program

1. Its `defpackage` should work, if all that it uses is here.
2. `load` it from a file. The first thing that is missing is reported by name.
3. Look it up above, or see if it is easily written. A missing function can often be supplied in a line, such as

```lisp
> (defun sqrt (n)
    (let ((x (* n 1.0)))
      (dotimes (i 30 x) (setf x (/ (+ x (/ n x)) 2)))))
SQRT
> (sqrt 16)
4.000000
```

Libraries from Quicklisp won't load, as nearly all of them need CLOS, streams and ASDF.

## Other Lisps

| From | |
| --- | --- |
| **Common Lisp** (SBCL, CCL, LispWorks) | As above. Programs written here, that don't use the functions marked "ours" in `api.md`, should run there |
| **Emacs Lisp** | Close. Most of its `cl-lib` is here without the `cl-` : `cl-loop` is `loop`. Here variables are lexical unless made by `defvar`. There are no buffers |
| **Scheme, Racket** | The ideas are the same, but the names aren't. `define` is `defun` or `defvar`, `#t` and `#f` are `t` and `nil`, `set!` is `setf`, `begin` is `progn`, `null?` is `null`, and a function that is in a variable has to be called with `funcall`. The empty list is false here. There is no `call/cc` |
| **Clojure** | The least like it. Square and curly brackets mean nothing here, and data can be changed |
| **ZetaLisp, Interlisp** (the old Lisp machines) | Not compatible. What they share with Common Lisp works, but not Flavors, nor their windows |
