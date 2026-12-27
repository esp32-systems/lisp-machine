;;; *******************************************************************************************
;;;
;;;     Name :      evaluate.lisp
;;;     Purpose :   Compiling while the machine is running : eval, compile, load, and the defining forms.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; The compiler gives a fn. Its code goes with the rest, and a function is made that has its constants.

;;; Put a compiled function in memory.
;;;
;;;     fn       what the compiler made. Functions among its constants are installed first
;;;     Returns  the function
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

;;; Is it one of the compiler's fn records, rather than an ordinary constant ? world.lisp tells them in the same
;;; way.
;;;
;;;     x  anything
(defun %is-fn (x) (and (vectorp x) (= (%size x) 10)))

;;; Compile a function.
;;;
;;;     name        the symbol to give it to, or NIL
;;;     definition  (lambda (parameters) form ...)
;;;     Returns     the function
(defun compile (name &optional definition)
  (let ((f (%install (compile-form name (cadr definition) (cddr definition)))))
    (when name (%set-slot name 1 f))
    f))

;;; Compile and run a form. A progn's forms are done one at a time, as the first may define a macro that the next
;;; uses.
;;;
;;;     x        the form
;;;     Returns  its values
(defun eval (x)
  (cond ((and (consp x) (eq (car x) 'progn))
         (let ((l (cdr x))) (%while (cdr l) (eval (car l)) (setq l (cdr l))) (eval (car l))))
        ((and (consp x) (symbolp (car x)) (not (get (car x) 'analyser)) (macro-function (car x))
              (member (car x) '(defstruct define-condition defclass defgeneric defmethod)))
         (eval (macroexpand-1 x)))
        (t (funcall (%install (compile-form 'eval nil (list x)))))))

;;; Keep the text of a definition, for the editor. A name can have several, as its methods are apart. Under %source in its properties
;;; there is a list of ((definer . qualifiers and parameters) . text).
;;;
;;;     form  what was read
;;;     text  what it was read from
(defun %keep-source (form text)
  (when (and (consp form) (consp (cdr form)) (symbolp (car form)))
    (let ((definer (symbol-name (car form))) (name (cadr form)))
      (when (and (> (length definer) 3) (string= (%part definer 0 3) "DEF"))
        (when (consp name) (setq name (if (eq (car name) 'setf) (cadr name) (car name))))
        (when (and name (symbolp name))
          (let* ((key (if (eq (car form) 'defmethod) (%shown (list (cadr form) (caddr form) (if (listp (caddr form)) nil (cadddr form))) t) definer))
                 (l (get name '%source)) (was (dolist (x l nil) (when (string= (car x) key) (return x)))))
            (if was (rplacd was text) (%put name '%source (cons (cons key text) l)))))))))

;;; Read everything in some text, and run it.
;;;
;;;     text     the text
;;;     Returns  the value of the last form
(defun %load-text (text)
  (let ((*text* text) (*at* 0) (value nil))
    (%while (%skip)
      (let* ((from *at*) (form (%read)))
        (setq value (eval form))
        (%keep-source form (%part *text* from (min *at* (%size *text*))))))
    value))

;;; Read a file of Lisp, and run its forms. They are read one at a time, as in-package changes how the next is
;;; read. The package is put back afterwards.
;;;
;;;     name     the file
;;;     Returns  T
(defun load (name)
  (let ((*package* *package*)) (%load-text (read-file name)) t))

;;; How the compiler sees (%named-lambda name parameters form ...) : a lambda that knows its name.
(define-analyser %named-lambda (x scope) (list 'lambda (analyse-function (cadr x) (caddr x) (cdddr x) scope)))

;;; T if the system's own functions can be defined again.
(defvar *change-system* nil)

;;; Give an error if a name is the system's, unless *change-system* is T.
;;;
;;;     name  the symbol
(defun %may-define (name)
  (when (and (get name '%system) (not *change-system*))
    (error "the system uses this name, so choose another, or (setq *change-system* t) :" name)))

;;; What defun does when it is run.
;;;
;;;     name     the symbol
;;;     f        its function
;;;     Returns  the name
(defun %define (name f) (%may-define name) (%set-slot name 1 f) name)

;;; What defmacro does when it is run.
;;;
;;;     name     the symbol
;;;     f        the function that expands it
;;;     Returns  the name
(defun %define-macro (name f) (%may-define name) (%put name '%macro f) name)

;;; Keep a function's or variable's text for documentation.
;;;
;;;     name     its name
;;;     text     the text
(defun %document (name text) (%put name '%documentation (cons nil text)) name)

;;; The text that a function's body starts with, as code to keep it. If it is the whole body then it is what is returned, and not that.
;;;
;;;     name     the function's name
;;;     body     its forms
;;;     Returns  a list, of nothing or a form
(defun %document-body (name body) (if (and (stringp (car body)) (cdr body)) `((%document ',name ,(car body))) nil))

;;; Define a function. A string at the start of the body is its documentation.
;;;
;;;     name        its name, or (setf name) for a function that setf calls, with the new value first
;;;     parameters  can have &optional, &rest and &key
;;;     body        what it does
;;;     Returns     the name
(defmacro defun (name parameters &rest body)
  (if (consp name)                                      ; (setf something)
      `(progn (defun ,(%setf-symbol (cadr name)) ,parameters (block ,(cadr name) ,@body)) ',name)
      `(progn ,@(%document-body name body) (%define ',name (%named-lambda ,name ,parameters (block ,name ,@body))))))

;;; Define a macro : a function that is given what was typed, and returns what to compile instead.
;;;
;;;     name        its name
;;;     parameters  as for a function. They can also be lists, which are taken apart
;;;     body        returns the new form
;;;     Returns     the name
(defmacro defmacro (name parameters &rest body)
  `(progn ,@(%document-body name body) (%define-macro ',name (%named-lambda ,name ,parameters (block ,name ,@body)))))

;;; Define a special variable. If it has a value already it keeps it.
;;;
;;;     name     its name, which by custom has a star at each end
;;;     value    its first value
;;;     text     its documentation
;;;     Returns  the name
(defmacro defvar (name &optional (value nil given) text)
  `(progn (%proclaim-special ',name) ,(if given `(unless (boundp ',name) (setq ,name ,value)) nil) ,@(if text `((%document ',name ,text)) nil) ',name))

;;; Define a special variable, and give it this value even if it has one.
;;;
;;;     name     its name
;;;     value    its value
;;;     text     its documentation
;;;     Returns  the name
(defmacro defparameter (name value &optional text)
  `(progn (%proclaim-special ',name) (setq ,name ,value) ,@(if text `((%document ',name ,text)) nil) ',name))

;;; Define something that shouldn't change. Here nothing stops it.
;;;
;;;     name     its name
;;;     value    its value
;;;     text     its documentation
;;;     Returns  the name
(defmacro defconstant (name value &optional text) `(defparameter ,name ,value ,@(if text (list text) nil)))

;;; A listener for tests, on the PC's standard input : a line is a form

;;; Read a line, waiting for each character.
;;;
;;;     Returns  the line without its end, or NIL if there will never be any more
(defun %read-line ()
  (let ((codes nil) (c (%service 9 nil nil nil)))
    (%while (and (>= c 0) (/= c 10)) (setq codes (cons c codes)) (setq c (%service 9 nil nil nil)))
    (if (and (null codes) (< c 0)) nil
        (let* ((n (length codes)) (s (make-string n))) (dolist (c codes s) (setq n (- n 1)) (%set-byte s n c))))))

;;; The tests' listener. It has no prompt. Each line has whole forms, and ends when the input does.
(defun %listen ()
  (let ((line (%read-line)))
    (%while line
      (setq *text* line) (setq *at* 0)
      (handler-case (%while (%skip) (print (eval (%read))))
        (error (c) (princ "Error : ") (princ (report c)) (terpri)))
      (setq line (%read-line)))))
