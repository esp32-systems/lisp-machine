;;; *******************************************************************************************
;;;
;;;     Name :      packages.lisp
;;;     Purpose :   Packages : the same name can be a different symbol in each.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;; A symbol's slot 4 is its package : nil is COMMON-LISP, whose names are in *names*, and T is a keyword. Everything in COMMON-LISP
;;; is exported. Until *package* is set, which main does, there is only that one.

(defstruct package name nicknames uses exports table)     ; slots 1 to 5. setf doesn't know them while the first world is made

(defvar *packages* nil)
(defvar *lisp-package* nil)

(defun %text-of (x) (if (stringp x) x (symbol-name x)))

(defun find-package (x)
  (if (package-p x) x
      (let ((name (%text-of x)))
        (dolist (p *packages* nil)
          (when (or (string= name (package-name p)) (member name (package-nicknames p) :test #'string=)) (return p))))))
(defun %package (x) (or (find-package x) (error "there is no package called ~a" x)))
(defun list-all-packages () (copy-list *packages*))

(defun symbol-package (s)
  (let ((p (if s (%slot s 4) nil)))
    (cond ((eq p t) (find-package "KEYWORD")) ((null p) *lisp-package*) (t p))))

(defun %own (name p)                                    ; a list of the symbol that is the package's own, or nil
  (if (eq p *lisp-package*)
      (cond ((string= name "NIL") (list nil)) ((gethash name *names*) (list (gethash name *names*))) (t nil))
      (gethash name (package-table p))))

(defun %exported (name p)
  (let ((own (%own name p)))
    (if (and own (or (eq p *lisp-package*) (gethash name (package-exports p)))) own nil)))

(defun %visible (name p)
  (or (%own name p) (dolist (u (package-uses p) nil) (let ((s (%exported name u))) (when s (return s))))))

(defun find-symbol (name &optional (package *package*))
  (let* ((p (%package package)) (own (%own name p)) (s (or own (%visible name p))))
    (cond ((null s) (values nil nil))
          (own (values (car s) (if (%exported name p) :external :internal)))
          (t (values (car s) :inherited)))))

(defun %add-symbol (name p)
  (let ((s (%make-symbol name)))
    (if (eq p *lisp-package*) (setf (gethash name *names*) s)
        (progn (%set-slot s 4 p) (setf (gethash name (package-table p)) (list s))))
    s))

(defun %intern-in (name p) (let ((s (%visible name p))) (if s (car s) (%add-symbol name p))))

(defun %names-of (x) (if (listp x) (mapcar #'%text-of x) (list (%text-of x))))

(defun export (symbols &optional (package *package*))
  (let ((p (%package package)))
    (dolist (s (if (listp symbols) symbols (list symbols)) t)
      (let ((name (%text-of s)))
        (unless (eq p *lisp-package*)
          (unless (%own name p) (setf (gethash name (package-table p)) (list (%intern-in name p))))
          (setf (gethash name (package-exports p)) t))))))

(defun import (symbols &optional (package *package*))
  (let ((p (%package package)))
    (dolist (s (if (listp symbols) symbols (list symbols)) t)
      (let ((there (%visible (symbol-name s) p)))
        (when (and there (not (eq (car there) s))) (error "~a already has another symbol called ~a" (package-name p) (symbol-name s)))
        (setf (gethash (symbol-name s) (package-table p)) (list s))))))

(defun shadow (names &optional (package *package*))
  (let ((p (%package package)))
    (dolist (name (%names-of names) t) (unless (%own name p) (%add-symbol name p)))))

(defun use-package (packages &optional (package *package*))
  (let ((p (%package package)))
    (dolist (u (if (listp packages) packages (list packages)) t)
      (let ((u (%package u)))
        (unless (or (eq u p) (eq u *lisp-package*))
          (maphash (lambda (name yes)
                     (let ((there (%visible name p)))
                       (when (and there (not (%own name p)) (not (eq (car there) (car (%own name u)))))
                         (error "~a would have two symbols called ~a" (package-name p) name))))
                   (package-exports u)))
        (unless (or (eq u p) (member u (package-uses p))) (%set-slot p 3 (cons u (package-uses p))))))))

(defun make-package* (name nicknames)
  (let ((p (make-package :name name :nicknames nicknames :exports (make-hash-table :test 'equal) :table (make-hash-table :test 'equal))))
    (push p *packages*)
    p))

(defun %define-package (name options)
  (let ((p (or (find-package name) (make-package* (%text-of name) nil))))
    (labels ((each (key f) (dolist (o options) (when (eq (car o) key) (funcall f (cdr o))))))
      (each :nicknames (lambda (l) (%set-slot p 2 (%names-of l))))
      (each :shadow (lambda (l) (shadow l p)))
      (if (assoc :use options) (each :use (lambda (l) (use-package l p))) (use-package '("COMMON-LISP") p))
      (each :import-from (lambda (l)
                           (let ((from (%package (car l))))
                             (dolist (n (%names-of (cdr l)))
                               (import (list (car (or (%visible n from) (error "there is no ~a in ~a" n (package-name from))))) p)))))
      (each :export (lambda (l) (export (%names-of l) p))))
    p))

(defmacro defpackage (name &rest options) `(%define-package ',name ',options))
(defmacro in-package (name) `(setq *package* (%package ',name)))

(defun do-package* (f package)
  (let ((p (%package package)))
    (if (eq p *lisp-package*) (maphash (lambda (n s) (funcall f s)) *names*)
        (maphash (lambda (n s) (funcall f (car s))) (package-table p)))))
(defmacro do-symbols (what &rest body) `(do-package* (lambda (,(car what)) ,@body) ,(or (cadr what) '*package*)))

;;; Reading a:b and a::b, and printing them only when they are needed

(defun %colon (s) (dotimes (i (%size s) nil) (when (eq (%byte s i) 58) (return i))))

(defun %token-symbol (s)
  (let ((colon (%colon s)))
    (if (or (null colon) (eq colon 0)) (intern s)
        (let* ((p (%package (%part s 0 colon))) (inside (and (< (+ colon 1) (%size s)) (eq (%byte s (+ colon 1)) 58)))
               (name (%part s (+ colon (if inside 2 1)) (%size s))))
          (cond ((eq p (find-package "KEYWORD")) (intern (%concatenate ":" name)))
                (inside (%intern-in name p))
                (t (car (or (%exported name p) (error "~a isn't exported by ~a" name (package-name p))))))))))

(defun %write-package (s)                               ; what goes in front of a symbol's name
  (unless (eq (car (or (%visible (symbol-name s) *package*) '(%nothing))) s)
    (let ((p (symbol-package s)))
      (if (and (null (%slot s 4)) (not (eq (gethash (symbol-name s) *names*) s)))
          (%write-string "#:")                          ; it isn't in any
          (progn (%write-string (package-name p)) (%write-string (if (%exported (symbol-name s) p) ":" "::")))))))

(defun %start-packages ()
  (setq *lisp-package* (make-package* "COMMON-LISP" '("CL" "LISP")))
  (make-package* "KEYWORD" nil)
  (let ((user (make-package* "COMMON-LISP-USER" '("CL-USER" "USER")))) (use-package *lisp-package* user) (setq *package* user)))
