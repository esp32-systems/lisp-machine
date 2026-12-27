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

(defconstant +code-address+ #x48C00000)
(defconstant +old-address+ #x49000000)

;;; Memory is bytes that grow

(defrecord area address bytes size)
(defvar *code-area* nil)
(defvar *old-area* nil)
(defvar *placed* nil)                                   ; what has been given an address
(defvar *undefined-function* nil)                       ; its address : what symbols without a function have
(defvar *placed-strings* nil)                           ; the same for strings, of which equal ones are shared
(defvar *placed-forms* nil)                             ; not *start-forms* and *symbols*, which are the running world's own
(defvar *placed-symbols* nil)

(defun new-area (address) (make-area address (make-bytes 4096) 0))

(defun reserve (area n)                                 ; the address of n more bytes, which are 0
  (let ((at (area-size area)) (b (area-bytes area)))
    (when (> (+ at n) (length b))
      (let ((new (make-bytes (* 2 (+ at n)))))
        (dotimes (i at) (setf (aref new i) (aref b i)))
        (setf (area-bytes area) new)))
    (setf (area-size area) (+ at n))
    (+ at (area-address area))))

(defun put (area address n count)                       ; the bottom count bytes of n, the least first
  (let ((b (area-bytes area)) (at (- address (area-address area))))
    (dotimes (i count) (setf (aref b (+ at i)) (logand n 255)) (setq n (ash n -8)))))

(defun put-old (address n) (put *old-area* address n 4))

(defconstant +nil-word+ #x48C00000)

(defun place-object (type length slots)                 ; the address of its first slot
  (+ 4 (let ((at (reserve *old-area* (* 8 (ash (+ slots 2) -1)))))
         (put-old at (+ (* length 256) (* type 8) 6))
         at)))

(defun place-slots (type values)                        ; an object, given its words
  (let* ((at (place-object type (length values) (length values))) (p at))
    (dolist (v values) (put-old p v) (incf p 4))
    at))

(defun place-string (s)
  (let* ((n (length s)) (at (place-object 3 n (ash (+ n 3) -2))))
    (dotimes (i n) (put *old-area* (+ at i) (char-code (char s i)) 1))
    at))

(defun place-bignum (n)
  (let ((digits nil) (rest n))
    (while (not (and digits (or (and (= rest 0) (< (car digits) #x80000000)) (and (= rest -1) (>= (car digits) #x80000000)))))
      (push (logand rest #xFFFFFFFF) digits) (setq rest (ash rest -32)))
    (place-slots 6 (nreverse digits))))

(defun place-symbol (s)                                 ; it is known before its parts are placed
  (let ((at (place-object 0 5 5)))
    (setf (gethash s *placed*) at)
    (push s *placed-symbols*)
    (put-old at (if (keywordp s) at 10))
    (put-old (+ at 4) *undefined-function*)
    (put-old (+ at 8) (place-string (symbol-name s)))
    (put-old (+ at 12) +nil-word+)
    (put-old (+ at 16) (if (keywordp s) (place t) +nil-word+))
    at))

(defun place (x)                                        ; the word for anything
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

(defun place-function (fn)
  (let ((entry 0))
    (multiple-value-bind (code size) (assemble (car (fn-code fn)))
      (setq entry (reserve *code-area* (logand (+ size 3) -4)))
      (let ((at entry)) (dolist (c code) (put *code-area* at (car c) (cdr c)) (incf at (cdr c)))))
    (let* ((constants (mapcar #'place (cadr (fn-code fn))))
           (at (place-slots 1 (list* entry (place (or (fn-name fn) 'lambda)) constants))))
      (setf (gethash fn *placed*) at)
      at)))

(defun install (name fn) (put-old (+ (place name) 4) (place-function fn)))

(defun start-form (x)
  (push (place-function (compile-form 'start nil (list x))) *placed-forms*))

(defun compile-top (x)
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

(defun write-word (area n) (put area (reserve area 4) n 4))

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

(defun %write-areas (name areas)
  (let ((n 0) (at 0))
    (dolist (a areas) (incf n (area-size a)))
    (let ((all (make-bytes n)))
      (dolist (a areas)
        (let ((b (area-bytes a))) (dotimes (i (area-size a)) (setf (aref all at) (aref b i)) (incf at))))
      (%write-bytes name all))))
