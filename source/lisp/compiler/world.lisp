;;; *******************************************************************************************
;;;
;;;     Name :      world.lisp
;;;     Purpose :   Compiles files into a world : code and objects at the addresses where they will be.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     (make-world '("a.lisp" ...) "world") does all of it. A function that is defined goes straight in
;;;     its symbol. Every other form becomes a function without a name, and they are called in order when
;;;     the world first starts, and then MAIN is.

;;; Where code goes. The kernel has the same number, as KER_CODE.
(defconstant +code-address+ #x48C00000)

;;; Where objects go. The kernel has the same number, as KER_OLD.
(defconstant +old-address+ #x49000000)

;;; Memory is bytes that grow

;;; Memory that is being filled : its address in the machine, its bytes, which are replaced by more when they run
;;; out, and how many are used.
(defrecord area address bytes size)

;;; The code.
(defvar *code-area* nil)

;;; The objects.
(defvar *old-area* nil)

;;; What has been given an address, by the thing itself.
(defvar *placed* nil)

;;; The address of the function that a symbol without one has.
(defvar *undefined-function* nil)

;;; The same as *placed* for strings, by what is in them, so equal ones are shared.
(defvar *placed-strings* nil)

;;; The functions to call when the world starts, the last first. Not *start-forms*, which is the running world's
;;; own.
(defvar *placed-forms* nil)

;;; Every symbol in the world. Not *symbols*, which is the running world's own.
(defvar *placed-symbols* nil)

;;; Make an empty area.
;;;
;;;     address  where it will be in the machine
(defun new-area (address) (make-area address (make-bytes 4096) 0))

;;; Take the next bytes of an area. They are 0.
;;;
;;;     area     the area
;;;     n        how many
;;;     Returns  the address of the first
(defun reserve (area n)
  (let ((at (area-size area)) (b (area-bytes area)))
    (when (> (+ at n) (length b))
      (let ((new (make-bytes (* 2 (+ at n)))))
        (dotimes (i at) (setf (aref new i) (aref b i)))
        (setf (area-bytes area) new)))
    (setf (area-size area) (+ at n))
    (+ at (area-address area))))

;;; Write a number, the lowest byte first.
;;;
;;;     area     the area
;;;     address  where to
;;;     n        the number
;;;     count    how many bytes of it
(defun put (area address n count)
  (let ((b (area-bytes area)) (at (- address (area-address area))))
    (dotimes (i count) (setf (aref b (+ at i)) (logand n 255)) (setq n (ash n -8)))))

;;; Write a word among the objects.
;;;
;;;     address  where to
;;;     n        the word
(defun put-old (address n) (put *old-area* address n 4))

;;; NIL, as a word. It is a cons at the start of the code.
(defconstant +nil-word+ #x48C00000)

;;; Make room for an object, and write its header.
;;;
;;;     type     its type's number
;;;     length   what its header says its length is
;;;     slots    how many words it has
;;;     Returns  the address of its first slot
(defun place-object (type length slots)
  (+ 4 (let ((at (reserve *old-area* (* 8 (ash (+ slots 2) -1)))))
         (put-old at (+ (* length 256) (* type 8) 6))
         at)))

;;; Make an object from its words.
;;;
;;;     type     its type's number
;;;     values   the words
;;;     Returns  its address
(defun place-slots (type values)
  (let* ((at (place-object type (length values) (length values))) (p at))
    (dolist (v values) (put-old p v) (incf p 4))
    at))

;;; Make a string.
;;;
;;;     s        the string
;;;     Returns  its address
(defun place-string (s)
  (let* ((n (length s)) (at (place-object 3 n (ash (+ n 3) -2))))
    (dotimes (i n) (put *old-area* (+ at i) (char-code (char s i)) 1))
    at))

;;; Make a bignum : 32 bit digits, the lowest first, and as many as show its sign.
;;;
;;;     n        the number
;;;     Returns  its address
(defun place-bignum (n)
  (let ((digits nil) (rest n))
    (while (not (and digits (or (and (= rest 0) (< (car digits) #x80000000)) (and (= rest -1) (>= (car digits) #x80000000)))))
      (push (logand rest #xFFFFFFFF) digits) (setq rest (ash rest -32)))
    (place-slots 6 (nreverse digits))))

;;; Make a symbol. Its address is recorded before its parts are placed, as they may lead back to it.
;;;
;;;     s        the symbol
;;;     Returns  its address
(defun place-symbol (s)
  (let ((at (place-object 0 5 5)))
    (setf (gethash s *placed*) at)
    (push s *placed-symbols*)
    (put-old at (if (keywordp s) at 10))
    (put-old (+ at 4) *undefined-function*)
    (put-old (+ at 8) (place-string (symbol-name s)))
    (put-old (+ at 12) +nil-word+)
    (put-old (+ at 16) (if (keywordp s) (place t) +nil-word+))
    at))

;;; Give anything its place in the world, if it hasn't one.
;;;
;;;     x        a constant of any kind
;;;     Returns  the word for it
(defun place (x)
  (cond ((null x) +nil-word+)
        ((immediate x))
        ((gethash x *placed*))
        ((symbolp x) (place-symbol x))
        ((stringp x) (or (gethash x *placed-strings*) (setf (gethash x *placed-strings*) (place-string x))))
        ((integerp x) (place-bignum x))
        ((floatp x) (place-slots 7 (list (%float-bits x))))
        ((consp x)
         (let ((at (reserve *old-area* 8)))
           (setf (gethash x *placed*) at)
           (put-old at (place (car x))) (put-old (+ at 4) (place (cdr x)))
           at))
        ((and (vectorp x) (= (length x) 10)) (place-function x))
        (t (error "that can't be a constant" x))))

;;; Assemble a function, and place its code and its constants.
;;;
;;;     fn       the compiler's record, with its code made
;;;     Returns  the function's address
(defun place-function (fn)
  (let ((entry 0))
    (multiple-value-bind (code size) (assemble (car (fn-code fn)))
      (setq entry (reserve *code-area* (logand (+ size 3) -4)))
      (let ((at entry)) (dolist (c code) (put *code-area* at (car c) (cdr c)) (incf at (cdr c)))))
    (let* ((constants (mapcar #'place (cadr (fn-code fn))))
           (at (place-slots 1 (list* entry (place (or (fn-name fn) 'lambda)) constants))))
      (setf (gethash fn *placed*) at)
      at)))

;;; Give a symbol its function.
;;;
;;;     name  the symbol
;;;     fn    the compiler's record
(defun install (name fn) (put-old (+ (place name) 4) (place-function fn)))

;;; Compile a form that is to be run when the world first starts.
;;;
;;;     x  the form
(defun start-form (x)
  (push (place-function (compile-form 'start nil (list x))) *placed-forms*))

;;; Compile one form of a file. A defun goes straight into its symbol. A defmacro is also defined here, in the
;;; compiler that is running, for the forms after it. Most others are run when the world starts.
;;;
;;;     x  the form
(defun compile-top (x)
  (when (and (consp x) (eq (car x) 'defsetf)) (eval x)) ; the forms after it can use setf on that
  (setq x (if (and (consp x) (symbolp (car x)) (macro-function (car x)) 
                   (not (member (car x) '(defun defmacro defvar defparameter defconstant))))
              (macroexpand-1 x) x))
  (cond ((atom x) nil)
        ((eq (car x) 'progn) (mapc #'compile-top (cdr x)))
        ((eq (car x) 'defun)
         (install (cadr x) (compile-form (cadr x) (caddr x) `((block ,(cadr x) ,@(cdddr x))))))
        ((eq (car x) 'defmacro)
         (unless (macro-function (cadr x)) (eval x))    ; the forms after it are going to use it
         (start-form `(%put ',(cadr x) '%macro (lambda ,(caddr x) (block ,(cadr x) ,@(cdddr x))))))
        ((member (car x) '(defvar defparameter defconstant))
         (%proclaim-special (cadr x))
         (start-form `(progn (%proclaim-special ',(cadr x))
                             ,(if (cddr x) `(setq ,(cadr x) ,(caddr x)) nil))))
        (t (start-form x))))

;;; Add a word to the end of an area.
;;;
;;;     area  the area
;;;     n     the word
(defun write-word (area n) (put area (reserve area 4) n 4))

;;; Make a world from its source, and write the file. It is NIL, the function for symbols without one, everything
;;; in the files, %start-all, which runs the start forms and then main, and the list of all symbols.
;;;
;;;     files    the names of the files, in order
;;;     name     the file to write
;;;     Returns  a list of how big it is, for whoever is watching
(defun make-world (files name)
  (setq *code-area* (new-area +code-address+)) (setq *old-area* (new-area +old-address+))
  (setq *placed* (make-hash-table)) (setq *placed-strings* (make-hash-table :test 'equal))
  (setq *placed-forms* nil) (setq *placed-symbols* nil)
  (reserve *code-area* 8)                               ; NIL
  (put *code-area* +code-address+ +nil-word+ 4) (put *code-area* (+ +code-address+ 4) +nil-word+ 4)
  ;; A symbol without a function has this one, which finds the symbol in t2
  (let ((fn (make-fn 'undefined nil nil nil nil nil nil nil nil
                     (list `((addi a0 t2 0) (addi s0 t0 0) (lw a1 8 s0) (lw t1 ,(+ +thread-kernel+ (* 4 (get 'type-error 'kernel))) s1)
                             (jalr ra 0 t1)) nil))))
    (let* ((at (place-object 1 3 3)) (entry (reserve *code-area* 0)))
      (setq *undefined-function* at)
      (multiple-value-bind (code size) (assemble (car (fn-code fn)))
        (setq entry (reserve *code-area* (logand (+ size 3) -4)))
        (let ((p entry)) (dolist (c code) (put *code-area* p (car c) (cdr c)) (incf p (cdr c)))))
      (put-old at entry) (put-old (+ at 4) (place 'undefined)) (put-old (+ at 8) (place 'function))))
  (put-old (place t) (place t))
  (dolist (f files) (dolist (x (%read-file f)) (compile-top x)))
  (install '%start-all
           (compile-form '%start-all nil '((let ((l *start-forms*)) (while l (funcall (car l)) (setq l (cdr l)))) (main))))
  (let ((list +nil-word+) (header (new-area 0)) (start (place-function (compile-form 'start nil '((%start-all))))))
    (dolist (f *placed-forms*)                           ; which are in order, the last first
      (let ((at (reserve *old-area* 8))) (put-old at f) (put-old (+ at 4) list) (setq list at)))
    (put-old (place '*start-forms*) list)
    (setq list +nil-word+)
    (place '*symbols*)
    (dolist (s *placed-symbols*)
      (let ((at (reserve *old-area* 8))) (put-old at (gethash s *placed*)) (put-old (+ at 4) list) (setq list at)))
    (put-old (place '*symbols*) list)
    (dotimes (i 8) (put header (reserve header 1) (char-code (char "LISPWRLD" i)) 1))
    (dolist (n (list 2 (area-size *code-area*) (area-size *old-area*) start list 0 1)) (write-word header n))
    (%write-areas name (list header *code-area* *old-area*))
    (list 'code (area-size *code-area*) 'objects (area-size *old-area*) 'symbols (length *placed-symbols*))))

;;; Write areas to a file, one after another.
;;;
;;;     name   the file
;;;     areas  the areas
(defun %write-areas (name areas)
  (let ((n 0) (at 0))
    (dolist (a areas) (incf n (area-size a)))
    (let ((all (make-bytes n)))
      (dolist (a areas)
        (let ((b (area-bytes a))) (dotimes (i (area-size a)) (setf (aref all at) (aref b i)) (incf at))))
      (%write-bytes name all))))
