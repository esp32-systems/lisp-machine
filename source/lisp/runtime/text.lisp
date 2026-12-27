;;; *******************************************************************************************
;;;
;;;     Name :      text.lisp
;;;     Purpose :   Reading, printing and files.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; Where printing goes : a stream (streams.lisp). Inside this file it can also be a list, which the characters' codes are put in, the last
;;; first, and until there are streams it is T, for the screen.
(defvar *standard-output* t)

;;; The screen and the keyboard, as a stream.
(defvar *terminal-io* t)

;;; The function that gives a stream one character, as (function stream code), which streams.lisp sets.
(defvar *stream-put* nil)

;;; Print one character.
;;;
;;;     n  its code
(defun %write-code (n)
  (let ((to *standard-output*))
    (cond ((eq to t) (%service 1 n nil nil))
          ((listp to) (setq *standard-output* (cons n to)))
          (t (funcall *stream-put* to n)))))

;;; The stream that somebody meant.
;;;
;;;     to       a stream, or NIL for *standard-output*, or T for the screen
;;;     Returns  the stream
(defun %out (to) (cond ((null to) *standard-output*) ((eq to t) *terminal-io*) (t to)))

;;; Print to a stream.
;;;
;;;     to    a variable with a stream in it, or NIL for where printing goes already, or T for the screen
;;;     body  what prints
(defmacro %printing (to &rest body)
  `(if ,to (let ((*standard-output* (%out ,to))) ,@body) (progn ,@body)))

;;; Print a string as it is.
;;;
;;;     s  the string
(defun %write-string (s) (dotimes (i (%size s)) (%write-code (%byte s i))))

;;; Print a whole number in decimal.
;;;
;;;     n  the number
(defun %write-integer (n)
  (when (< n 0) (%write-code 45) (setq n (- 0 n)))
  (let ((digits nil))
    (%while (or (> n 0) (null digits))
      (multiple-value-bind (q r) (truncate n 10) (setq digits (cons (+ r 48) digits)) (setq n q)))
    (dolist (d digits) (%write-code d))))

;;; Print a float, in as few digits as will be read back as the same one.
;;;
;;;     f  the float
(defun %write-float (f) (%write-string (%service 24 f nil nil)))

;;; The whole part of a float, taken from its bits. The kernel's division only does whole numbers.
;;;
;;;     f  a float that isn't negative
(defun %float-integer (f)
  (let* ((b (%float-bits f)) (e (- (logand (ash b -23) 255) 150))) (ash (logior (logand b 8388607) 8388608) e)))

;;; The characters that have names, as (code . name).
(defvar *character-names* '((32 . "Space") (10 . "Newline") (9 . "Tab") (13 . "Return") (8 . "Backspace") (127 . "Rubout")
                            (27 . "Escape") (0 . "Null") (12 . "Page")))

;;; Print anything. This is what all printing comes to.
;;;
;;;     x       what to print
;;;     escape  T to print it so that it could be read again, with quotes round strings, or NIL for people
(defun %write (x escape)
  (cond ((integerp x) (%write-integer x))
        ((symbolp x) (cond ((keywordp x) (%write-code 58)) ((and *package* escape x) (%write-package x))) (%write-string (symbol-name x)))
        ((consp x)
         (if (and (eq (car x) 'quote) (consp (cdr x)) (null (cddr x)))
             (progn (%write-code 39) (%write (cadr x) escape))
             (progn (%write-code 40)
                    (%write (car x) escape) (setq x (cdr x))
                    (%while (consp x) (%write-code 32) (%write (car x) escape) (setq x (cdr x)))
                    (when x (%write-string " . ") (%write x escape))
                    (%write-code 41))))
        ((stringp x)
         (when escape (%write-code 34))
         (dotimes (i (%size x))
           (let ((c (%byte x i))) (when (and escape (or (eq c 34) (eq c 92))) (%write-code 92)) (%write-code c)))
         (when escape (%write-code 34)))
        ((characterp x)
         (if escape
             (let ((name (assoc (char-code x) *character-names*)))
               (%write-code 35) (%write-code 92) (if name (%write-string (cdr name)) (%write-code (char-code x))))
             (%write-code (char-code x))))
        ((floatp x) (%write-float x))
        ((vectorp x)
         (%write-string "#(")
         (dotimes (i (%size x)) (when (> i 0) (%write-code 32)) (%write (%slot x i) escape))
         (%write-code 41))
        ((functionp x) (%write-string "#<Function ") (%write (%function-name x) escape) (%write-code 62))
        ((and *write-structure* (%structurep x)) (funcall *write-structure* x))
        ((%structurep x) (%write-string "#<") (%write (%slot x 0) escape) (%write-code 62))
        (t (%write-string "#<Object>"))))

;;; The function that prints a structure, which objects.lisp sets, or NIL.
(defvar *write-structure* nil)

;;; What something looks like when it is printed.
;;;
;;;     x        anything
;;;     escape   as for %write
;;;     Returns  a string
(defun %shown (x escape)
  (let ((codes (let ((*standard-output* nil)) (%write x escape) (nreverse *standard-output*))))
    (let ((s (make-string (length codes))) (i 0))
      (dolist (c codes s) (%set-byte s i c) (setq i (+ i 1))))))

;;; Print something as it would be typed, and then start a new line. Common Lisp's starts the new line first.
;;;
;;;     x        anything
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  x
(defun print (x &optional to) (%printing to (%write x t) (%write-code 10)) x)

;;; Print something for people to read, without quotes.
;;;
;;;     x        anything
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  x
(defun princ (x &optional to) (%printing to (%write x nil)) x)

;;; Start a new line.
;;;
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  NIL
(defun terpri (&optional to) (%printing to (%write-code 10)) nil)

;;; Stop Lisp. The program carries on, and says that it has ended.
;;;
;;;     n  the number to end with, 0 if all is well
(defun %exit (n) (%service 0 n nil nil))

;;; Reading. The text is a string, and *at* is how far it has got

;;; What is being read.
(defvar *text* "")

;;; How far reading has got in it.
(defvar *at* 0)

;;; The next character of the text, without taking it.
;;;
;;;     Returns  its code, or NIL at the end
(defun %peek () (if (< *at* (%size *text*)) (%byte *text* *at*) nil))

;;; Take the next character of the text.
;;;
;;;     Returns  its code, or NIL at the end
(defun %next () (let ((c (%peek))) (setq *at* (+ *at* 1)) c))

;;; Is it a space, or a character that counts as one ?
;;;
;;;     c  a code, or NIL
(defun %blank (c) (and c (<= c 32)))

;;; Does it end a name or a number ?
;;;
;;;     c  a code, or NIL for the end of the text
(defun %ends-token (c) (or (null c) (<= c 32) (member c '(40 41 39 34 96 44 59))))

;;; Go on to the next thing to read, past spaces and comments.
;;;
;;;     Returns  T, or NIL if there is nothing more
(defun %skip ()
  (block nil
    (%while t
      (let ((c (%peek)))
        (cond ((null c) (return nil))
              ((%blank c) (%next))
              ((eq c 59) (%while (not (member (%peek) '(nil 10))) (%next)))
              ((and (eq c 35) (< (+ *at* 1) (%size *text*)) (eq (%byte *text* (+ *at* 1)) 124))
               (let ((depth 0))
                 (%while (progn
                           (let ((a (%next)) (b (%peek)))
                             (cond ((null b) (error 'end-of-text :message "a comment has no end"))
                                   ((and (eq a 35) (eq b 124)) (%next) (setq depth (+ depth 1)))
                                   ((and (eq a 124) (eq b 35)) (%next) (setq depth (- depth 1)))))
                           (> depth 0)))))
              (t (return t)))))))

;;; Take a name or a number.
;;;
;;;     Returns  its characters, as a string
(defun %token () (let ((start *at*)) (%while (not (%ends-token (%peek))) (%next)) (%part *text* start *at*)))

;;; Read a whole number.
;;;
;;;     s        a string that should be nothing else
;;;     base     10, or whatever it is in
;;;     Returns  the number, or NIL if it isn't one
(defun %parse-integer (s base)
  (let ((i 0) (n 0) (minus nil) (size (%size s)))
    (when (and (> size 1) (member (%byte s 0) '(43 45))) (setq minus (eq (%byte s 0) 45)) (setq i 1))
    (block nil
      (when (eq size 0) (return nil))
      (%while (< i size)
        (let* ((c (%byte s i))
               (d (cond ((and (>= c 48) (<= c 57)) (- c 48)) ((and (>= c 65) (<= c 90)) (- c 55))
                        ((and (>= c 97) (<= c 122)) (- c 87)) (t 99))))
          (if (< d base) (setq n (+ (* n base) d)) (return nil)))
        (setq i (+ i 1)))
      (if minus (- 0 n) n))))

;;; Read a number with a point or an exponent, as 1.5 -.5 2e10 or 1.0e-3. With only a point at the end, as 12. , it is a whole number.
;;;
;;;     s        a string that should be nothing else
;;;     Returns  the number, or NIL if it isn't one
(defun %parse-float (s)
  (let ((i 0) (n (%size s)) (before 0) (after 0) (power nil))
    (labels ((digits () (let ((from i)) (%while (and (< i n) (>= (%byte s i) 48) (<= (%byte s i) 57)) (setq i (+ i 1))) (- i from)))
             (sign () (when (and (< i n) (member (%byte s i) '(43 45))) (setq i (+ i 1)))))
      (sign)
      (setq before (digits))
      (when (and (< i n) (eq (%byte s i) 46)) (setq i (+ i 1)) (setq after (digits)))
      (when (and (< i n) (> (+ before after) 0) (member (%byte s i) '(69 101 70 102 68 100)))
        (%set-byte (setq s (%part s 0 n)) i 101)        ; f and d mean the same here
        (setq i (+ i 1)) (sign) (setq power (digits)))
      (cond ((and (eq i n) (> before 0) (eq (%byte s (- n 1)) 46)) (%parse-integer (%part s 0 (- n 1)) 10))
            ((and (eq i n) (or (> after 0) (and power (> before 0))) (not (eq power 0))) (%service 25 s nil nil))
            (t nil)))))

;;; Read some digits from the middle of a string, with no sign.
;;;
;;;     s        the string
;;;     from     the first
;;;     to       the first that isn't wanted
;;;     Returns  the number, or NIL if there is anything else there
(defun %digits (s from to)
  (let ((p (%part s from to))) (if (member (%byte p 0) '(43 45)) nil (%parse-integer p 10))))

;;; Read one thing from the text. An error of the type end-of-text means that it stops in the middle.
;;;
;;;     Returns  what was read, which isn't evaluated
(defun %read ()
  (unless (%skip) (error 'end-of-text :message "there is nothing more to read"))
  (let ((c (%next)))
    (case c
      (40 (%read-list))
      (41 (error "there is one ) too many"))
      (39 (list 'quote (%read)))
      (96 (list 'quasiquote (%read)))
      (44 (if (eq (%peek) 64) (progn (%next) (list 'unquote-splicing (%read))) (list 'unquote (%read))))
      (34 (let ((codes nil))
            (%while (not (eq (%peek) 34))
              (when (eq (%peek) 92) (%next))
              (unless (%peek) (error 'end-of-text :message "a string has no end"))
              (setq codes (cons (%next) codes)))
            (%next)
            (let* ((n (length codes)) (s (make-string n)))
              (dolist (c codes s) (setq n (- n 1)) (%set-byte s n c)))))
      (35 (%read-hash (%next)))
      (t (setq *at* (- *at* 1))
         (let ((s (%token))) (or (%parse-integer s 10) (%parse-float s) (if *package* (%token-symbol (string-upcase s)) (intern (string-upcase s)))))))))

;;; Read the rest of a list, after its (.
;;;
;;;     Returns  the list
(defun %read-list ()
  (let ((l nil))
    (block nil
      (%while t
        (unless (%skip) (error 'end-of-text :message "a ( has no )"))
        (cond ((eq (%peek) 41) (%next) (return (nreverse l)))
              ((and (eq (%peek) 46) (%blank (%byte *text* (+ *at* 1))))
               (%next)
               (let ((r (nreverse l)) (tail (%read)))
                 (%skip) (unless (eq (%next) 41) (error "there is too much after a ."))
                 (rplacd (last r) tail)
                 (return r)))
              (t (setq l (cons (%read) l))))))))

;;; Read something that starts with #.
;;;
;;;     c  the code of the character after it
(defun %read-hash (c)
  (case c
    (39 (list 'function (%read)))
    (40 (apply #'vector (%read-list)))
    (92 (let* ((start *at*) (s (progn (%next) (%token) (%part *text* start *at*))))
          (if (eq (%size s) 1) (code-char (%byte s 0))
              (dolist (n *character-names* (error "there is no such character" s))
                (when (string= (string-upcase (cdr n)) (string-upcase s)) (return (code-char (car n))))))))
    (58 (%make-symbol (string-upcase (%token))))        ; #:name, a symbol that is in no package
    ((120 88) (%parse-integer (%token) 16))
    ((98 66) (%parse-integer (%token) 2))
    ((111 79) (%parse-integer (%token) 8))
    (t (error "# can't have that after it" (code-char c)))))

;;; Read all of a file of Lisp.
;;;
;;;     name     the file
;;;     Returns  a list of the forms in it
(defun %read-file (name)
  (let ((*text* (or (%service 5 name nil nil) (error "there is no such file" name))) (*at* 0) (forms nil))
    (%while (%skip) (setq forms (cons (%read) forms)))
    (nreverse forms)))

;;; Write a file.
;;;
;;;     name   the file
;;;     bytes  an array of bytes, or a string
(defun %write-bytes (name bytes) (or (%service 6 name bytes nil) (error "it can't be written" name)))

;;; Expand a macro once.
;;;
;;;     x        any form
;;;     Returns  the new form, and T if it was a macro
(defun macroexpand-1 (x)
  (if (and (consp x) (symbolp (car x)) (macro-function (car x)))
      (values (apply (macro-function (car x)) (cdr x)) t)
      (values x nil)))

;;; Files, whole. A name that starts with / is on the storage

;;; Read a whole file. Ours, not Common Lisp's.
;;;
;;;     name     the file. If it starts with / it is on the storage
;;;     Returns  its contents, as a string
(defun read-file (name) (or (%service 5 name nil nil) (error "there is no such file" name)))

;;; Write a whole file, in place of any that was there. Ours, not Common Lisp's.
;;;
;;;     name     the file. If it starts with / it is on the storage
;;;     text     a string, or an array of bytes
;;;     Returns  the name
(defun write-file (name text) (if (%service 6 name text nil) name (error "it can't be written" name)))
