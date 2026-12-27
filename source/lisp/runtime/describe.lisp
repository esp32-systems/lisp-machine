;;; *******************************************************************************************
;;;
;;;     Name :      describe.lisp
;;;     Purpose :   What the machine can say about itself : documentation, describe and apropos.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     The system's own text is made from the comments in its source, by languagedoc.py. It is kept under %documentation in each
;;;     symbol's properties, as (how it is called . the text).

;;; What a function, macro or variable is for.
;;;
;;;     x        its name, or a function
;;;     kind     is ignored, as a name has one text here
;;;     Returns  a string, or NIL if nobody wrote one
(defun documentation (x &optional kind) (cdr (get (if (functionp x) (%function-name x) x) '%documentation)))

;;; Give something its documentation, for setf.
;;;
;;;     x     its name
;;;     text  a string
;;;     more  what setf passes if a kind was given, in which case text is that, and this starts with the string
(defun %set-documentation (x text &rest more) (%document x (if more (car more) text)) (if more (car more) text))
(defsetf documentation %set-documentation)

;;; Is there a class or structure of this name ?
;;;
;;;     x  a symbol
(defun %is-type-name (x) (or (get x '%slots) (get x '%precedence) (get x '%parent)))

;;; Print what is known about something : for a symbol, what it names, and for anything else, its type and what is in it.
;;;
;;;     x   anything
;;;     to  a stream, if it isn't to go to *standard-output*
(defun describe (x &optional to)
  (%printing to
    (cond ((and x (symbolp x))
           (let ((d (get x '%documentation)))
             (cond ((macro-function x) (format t "~s is a macro.~%" x))
                   ((fboundp x) (format t "~s is a function.~%" x)))
             (when (and (boundp x) (not (keywordp x))) (format t "~s is a variable. Its value is ~s~%" x (symbol-value x)))
             (when (%is-type-name x) (format t "~s is a type~@[, and its slots are ~{~a~^ ~}~].~%" x (mapcar #'car (get x '%slots))))
             (when (car d) (format t "  ~a~%" (car d)))
             (when (cdr d) (format t "  ~a~%" (cdr d)))
             (unless (or d (fboundp x) (macro-function x) (boundp x) (%is-type-name x)) (format t "~s is a symbol, and names nothing.~%" x))))
          (t (format t "~s is of the type ~a.~%" x (type-of x))
             (when (get (type-of x) '%slots)
               (let ((i 0)) (dolist (s (get (type-of x) '%slots)) (setq i (+ i 1)) (format t "  ~a : ~s~%" (car s) (%slot x i))))))))
  (values))

;;; Every name with some text in it. Those that start with % are the system's own, and aren't given.
;;;
;;;     text     a string, or a symbol
;;;     Returns  a list, in order
(defun apropos-list (text)
  (let ((text (string-upcase (string text))) (l nil))
    (maphash (lambda (name s) (when (and (search text name) (not (eq (char name 0) #\%)) (or (fboundp s) (macro-function s) (boundp s) (%is-type-name s))) (push s l))) *names*)
    (sort l (lambda (a b) (string< (symbol-name a) (symbol-name b))))))

;;; Print every name with some text in it, and how each is called.
;;;
;;;     text  a string, or a symbol
(defun apropos (text)
  (dolist (s (apropos-list text)) (format t "~a~%" (or (car (get s '%documentation)) s)))
  (values))
