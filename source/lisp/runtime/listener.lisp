;;; *******************************************************************************************
;;;
;;;     Name :      listener.lisp
;;;     Purpose :   The listener, on the plain text screen, and where the machine starts.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defvar * nil)                                          ; the last three values
(defvar ** nil)
(defvar *** nil)

(defun %read-forms (text)                               ; all that is in the text, or MORE if it isn't finished
  (handler-case
      (let ((*text* text) (*at* 0) (forms nil))
        (%while (%skip) (push (%read) forms))
        (nreverse forms))
    (end-of-text () 'more)))

(defun %typed-line () (or (%read-line) (%service 0 0 nil nil))) ; if there will never be any more, that is the end

(defun %read-from-user ()
  (let* ((text (%typed-line)) (forms (%read-forms text)))
    (%while (eq forms 'more)
      (princ "  ")
      (setq text (%concatenate text (code-char 10) (%typed-line)))
      (setq forms (%read-forms text)))
    forms))

(defun listen-to-user ()
  (%while t
    (unless (eq *package* (find-package "CL-USER")) (princ (package-name *package*)))
    (princ "> ")
    (handler-case
        (dolist (form (%read-from-user))
          (let ((values (multiple-value-list (eval form))))
            (dolist (v values) (print v))
            (setq *** **) (setq ** *) (setq * (car values))))
      (error (c) (format t "Error : ~a~%" (report c))))))

(defvar *world-file* "/lispm/world")

(defun save-world (&optional (name *world-file*))       ; and the machine starts with it from then on
  (if (%service 11 name #'main nil) name (error "the world can't be saved as" name)))

;;; Until there are packages, this is what keeps a user's names from being the system's. Compiled code has the symbols in it, and
;;; not their names. So when a private name is taken out of the table, the same name typed later is another symbol.

(defvar *is-sealed* nil)

;;; Names that have neither a function nor a value, but which macros and the compiler look for in what is typed.
(defvar *syntax* '(special otherwise unquote unquote-splicing quasiquote t nil))
(defun %is-syntax (s)
  (or (member s *syntax*) (member (%byte (symbol-name s) 0) '(37 38)))) ; %name and &rest

(defun %seal (private)
  (intern "NIL")                                        ; (This makes the table)
  (dolist (s *symbols*) (when (or (fboundp s) (macro-function s)) (%put s '%system t)))
  (dolist (s private) (remhash (symbol-name s) *names*))
  (dolist (s *symbols*)                                 ; and so are those that are only a variable's name in some function
    (unless (or (keywordp s) (fboundp s) (boundp s) (symbol-plist s) (%is-syntax s)) (remhash (symbol-name s) *names*)))
  (%start-packages)
  (setq *is-sealed* t))

(defun main ()
  (unless *is-sealed* (%seal *private-names*))
  (format t "Lisp machine : ~d symbols, ~dK of objects~%~%" (hash-table-count *names*) (%service 10 nil nil nil))
  (listen-to-user))
