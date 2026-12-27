;;; *******************************************************************************************
;;;
;;;     Name :      evaluate.lisp
;;;     Purpose :   Compiling while the machine is running : eval, compile, load, and the defining forms.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; The compiler gives a fn. Its code goes with the rest, and a function is made that has its constants.

(defun %install (fn)
  (multiple-value-bind (code size) (assemble (car (fn-code fn)))
    (let ((bytes (make-bytes size)) (at 0))
      (dolist (c code)
        (let ((n (car c)))
          (dotimes (i (cdr c)) (%set-byte bytes at (logand n 255)) (setq n (ash n -8)) (setq at (+ at 1)))))
      (let* ((constants (mapcar (lambda (x) (if (%is-fn x) (%install x) x)) (cadr (fn-code fn))))
             (f (%service 2 1 (+ 2 (length constants)) nil)) (i 2))
        (%set-slot f 0 (%service 7 bytes nil nil))
        (%set-slot f 1 (or (fn-name fn) 'lambda))
        (dolist (x constants f) (%set-slot f i x) (setq i (+ i 1)))))))

(defun %is-fn (x) (and (vectorp x) (= (%size x) 10)))   ; as world.lisp has it

(defun compile (name &optional definition)              ; a lambda, to a function
  (let ((f (%install (compile-form name (cadr definition) (cddr definition)))))
    (when name (%set-slot name 1 f))
    f))

(defun eval (x)
  (cond ((and (consp x) (eq (car x) 'progn))
         (let ((l (cdr x))) (%while (cdr l) (eval (car l)) (setq l (cdr l))) (eval (car l))))
        ((and (consp x) (symbolp (car x)) (not (get (car x) 'analyser)) (macro-function (car x))
              (member (car x) '(defstruct define-condition)))
         (eval (macroexpand-1 x)))
        (t (funcall (%install (compile-form 'eval nil (list x)))))))

(defun load (name)                                      ; a form at a time, as in-package changes how the next is read
  (let ((*package* *package*) (*text* (read-file name)) (*at* 0))
    (%while (%skip) (eval (%read)))
    t))

(define-analyser %named-lambda (x scope) (list 'lambda (analyse-function (cadr x) (caddr x) (cdddr x) scope)))

(defvar *change-system* nil)                            ; T if the system's own functions can be defined again
(defun %may-define (name)
  (when (and (get name '%system) (not *change-system*))
    (error "the system uses this name, so choose another, or (setq *change-system* t) :" name)))

(defun %define (name f) (%may-define name) (%set-slot name 1 f) name)
(defun %define-macro (name f) (%may-define name) (%put name '%macro f) name)
(defmacro defun (name parameters &rest body)
  `(%define ',name (%named-lambda ,name ,parameters (block ,name ,@body))))
(defmacro defmacro (name parameters &rest body)
  `(%define-macro ',name (%named-lambda ,name ,parameters (block ,name ,@body))))
(defmacro defvar (name &optional (value nil given))
  `(progn (%proclaim-special ',name) ,(if given `(unless (boundp ',name) (setq ,name ,value)) nil) ',name))
(defmacro defparameter (name value) `(progn (%proclaim-special ',name) (setq ,name ,value) ',name))
(defmacro defconstant (name value) `(progn (%proclaim-special ',name) (setq ,name ,value) ',name))

;;; A listener for tests, on the PC's standard input : a line is a form

(defun %read-line ()
  (let ((codes nil) (c (%service 9 nil nil nil)))
    (%while (and (>= c 0) (/= c 10)) (setq codes (cons c codes)) (setq c (%service 9 nil nil nil)))
    (if (and (null codes) (< c 0)) nil
        (let* ((n (length codes)) (s (make-string n))) (dolist (c codes s) (setq n (- n 1)) (%set-byte s n c))))))

(defun %listen ()
  (let ((line (%read-line)))
    (%while line
      (setq *text* line) (setq *at* 0)
      (handler-case (%while (%skip) (print (eval (%read))))
        (error (c) (princ "Error : ") (princ (report c)) (terpri)))
      (setq line (%read-line)))))
