;;; *******************************************************************************************
;;;
;;;     Name :      listener.lisp
;;;     Purpose :   The listener, on the plain text screen, and where the machine starts.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; The last value that the listener printed.
(defvar * nil)

;;; The one before it.
(defvar ** nil)

;;; The one before that.
(defvar *** nil)

;;; Read all that is in some text.
;;;
;;;     text     what has been typed
;;;     Returns  a list of (form . its text), or MORE if the last isn't finished
(defun %read-forms (text)
  (handler-case
      (let ((*text* text) (*at* 0) (forms nil))
        (%while (%skip) (let* ((from *at*) (form (%read))) (push (cons form (%part text from (min *at* (%size text)))) forms)))
        (nreverse forms))
    (end-of-text () 'more)))

;;; Read a line, and end Lisp if there will never be another.
;;;
;;;     Returns  the line
(defun %typed-line () (or (read-line *terminal-io* nil) (%service 0 0 nil nil)))

;;; Read lines until the brackets balance.
;;;
;;;     Returns  a list of the forms
(defun %read-from-user ()
  (let* ((text (%typed-line)) (forms (%read-forms text)))
    (%while (eq forms 'more)
      (princ "  ")
      (setq text (%concatenate text (code-char 10) (%typed-line)))
      (setq forms (%read-forms text)))
    forms))

;;; The listener : read, evaluate, print, and go round again. An error is reported, and nothing more on that line
;;; is done. In front of the prompt is the package, if it isn't the usual one.
(defun listen-to-user ()
  (%while t
    (fresh-line)
    (unless (eq *package* (find-package "CL-USER")) (princ (package-name *package*)))
    (princ "> ")
    (handler-case
        (dolist (x (%read-from-user))
          (let ((values (%noting-errors (multiple-value-list (eval (car x))))))
            (%keep-source (car x) (cdr x))
            (fresh-line)
            (dolist (v values) (print v))
            (setq *** **) (setq ** *) (setq * (car values))))
      (error (c) (format t "Error : ~a~%" (report c))))))

;;; Where the machine starts from, and save-world saves to.
(defvar *world-file* "/lisp-machine/world")

;;; Save everything. The machine starts with it from then on. Ours, not Common Lisp's.
;;;
;;;     name     the file, if it is to be another
;;;     Returns  the name
(defun save-world (&optional (name *world-file*))
  (if (%service 11 name #'main nil) name (error "the world can't be saved as" name)))

;;; Until there are packages, this is what keeps a user's names from being the system's. Compiled code has the symbols in it, and
;;; not their names. So when a private name is taken out of the table, the same name typed later is another symbol.

;;; T when %seal has been done, as it only is once in a world's life.
(defvar *is-sealed* nil)

;;; Names that have neither a function nor a value, but which macros and the compiler look for in what is typed.
;;;
;;; Names that have neither a function nor a value, but which macros and the compiler look for in what is typed,
;;; so everybody must get the same one.
(defvar *syntax* '(special otherwise call-next-method next-method-p unquote unquote-splicing quasiquote t nil))

;;; Is it one of those, or a name that starts with % or & ?
;;;
;;;     s  a symbol
(defun %is-syntax (s)
  (or (member s *syntax*) (member (%byte (symbol-name s) 0) '(37 38)))) ; %name and &rest

;;; Keep a user's names from being the system's. Compiled code has the symbols in it, and not their names. So when
;;; a private name is taken out of the table, the same name typed later is another symbol. Those that are only a
;;; variable's name in some function go too. What has a function is marked, so that defun won't change it by
;;; accident.
;;;
;;;     private  the compiler's names, from privatenames.py
(defun %seal (private)
  (intern "NIL")                                        ; (This makes the table)
  (dolist (s *symbols*) (when (or (fboundp s) (macro-function s)) (%put s '%system t)))
  (dolist (s private) (remhash (symbol-name s) *names*))
  (dolist (s *symbols*)                                 ; and so are those that are only a variable's name in some function
    (unless (or (keywordp s) (fboundp s) (boundp s) (symbol-plist s) (%is-syntax s)) (remhash (symbol-name s) *names*)))
  (%start-packages)
  (setq *is-sealed* t))

;;; Where a world starts, whether it is a new one or was saved.
(defun main ()
  (setq *threads* nil)                                  ; those of a saved world aren't running now
  (unless *is-sealed* (%seal *private-names*))
  (format t "Lisp machine : ~d symbols, ~dK of objects~%~%" (hash-table-count *names*) (%service 10 nil nil nil))
  (if (%find-display) (progn (%start-settings) (%start-windows) (unless *windows* (open-listener)) (%service 13 -1 nil nil)) (listen-to-user)))
