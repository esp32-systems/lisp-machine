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

;;; A package. uses is a list of packages, exports the names that others can use, and table its own symbols by
;;; name, each in a list of one, as a symbol can be NIL. They are slots 1 to 5. setf doesn't know them while the
;;; first world is made.
(defstruct package name nicknames uses exports table)

;;; Every package.
(defvar *packages* nil)

;;; COMMON-LISP, whose table is *names*.
(defvar *lisp-package* nil)

;;; The name that somebody means.
;;;
;;;     x  a string, or a symbol, for its name
(defun %text-of (x) (if (stringp x) x (symbol-name x)))

;;; Find a package.
;;;
;;;     x        its name or nickname, as a string or a symbol, or a package
;;;     Returns  the package, or NIL
(defun find-package (x)
  (if (package-p x) x
      (let ((name (%text-of x)))
        (dolist (p *packages* nil)
          (when (or (string= name (package-name p)) (member name (package-nicknames p) :test #'string=)) (return p))))))

;;; Find a package, or give an error.
;;;
;;;     x  as for find-package
(defun %package (x) (or (find-package x) (error "there is no package called ~a" x)))

;;; Every package, in a new list.
(defun list-all-packages () (copy-list *packages*))

;;; The package that a symbol belongs to.
;;;
;;;     s  the symbol
(defun symbol-package (s)
  (let ((p (if s (%slot s 4) nil)))
    (cond ((eq p t) (find-package "KEYWORD")) ((null p) *lisp-package*) (t p))))

;;; Look for a name among a package's own symbols.
;;;
;;;     name     a string
;;;     p        the package
;;;     Returns  a list of the symbol, or NIL. A list, as the symbol could be NIL
(defun %own (name p)
  (if (eq p *lisp-package*)
      (cond ((string= name "NIL") (list nil)) ((gethash name *names*) (list (gethash name *names*))) (t nil))
      (gethash name (package-table p))))

;;; Look for a name among the symbols that others can use.
;;;
;;;     name     a string
;;;     p        the package
;;;     Returns  a list of the symbol, or NIL
(defun %exported (name p)
  (let ((own (%own name p)))
    (if (and own (or (eq p *lisp-package*) (gethash name (package-exports p)))) own nil)))

;;; Look for a name as code in a package sees it : its own symbols, and then those exported by what it uses.
;;;
;;;     name     a string
;;;     p        the package
;;;     Returns  a list of the symbol, or NIL
(defun %visible (name p)
  (or (%own name p) (dolist (u (package-uses p) nil) (let ((s (%exported name u))) (when s (return s))))))

;;; Look for a name without making it.
;;;
;;;     name     a string
;;;     package  where to look, the present package if not given
;;;     Returns  the symbol, and :internal, :external or :inherited, or NIL twice if there isn't one
(defun find-symbol (name &optional (package *package*))
  (let* ((p (%package package)) (own (%own name p)) (s (or own (%visible name p))))
    (cond ((null s) (values nil nil))
          (own (values (car s) (if (%exported name p) :external :internal)))
          (t (values (car s) :inherited)))))

;;; Make a new symbol in a package.
;;;
;;;     name     a string
;;;     p        the package
;;;     Returns  the symbol
(defun %add-symbol (name p)
  (let ((s (%make-symbol name)))
    (if (eq p *lisp-package*) (setf (gethash name *names*) s)
        (progn (%set-slot s 4 p) (setf (gethash name (package-table p)) (list s))))
    s))

;;; Find the symbol that a name means in a package, or make it there.
;;;
;;;     name  a string
;;;     p     the package
(defun %intern-in (name p) (let ((s (%visible name p))) (if s (car s) (%add-symbol name p))))

;;; Turn what defpackage is given into names.
;;;
;;;     x        a string or symbol, or a list of them
;;;     Returns  a list of strings
(defun %names-of (x) (if (listp x) (mapcar #'%text-of x) (list (%text-of x))))

;;; Let other packages use some symbols.
;;;
;;;     symbols  a symbol or a string, or a list of them
;;;     package  whose they are, the present one if not given
;;;     Returns  T
(defun export (symbols &optional (package *package*))
  (let ((p (%package package)))
    (dolist (s (if (listp symbols) symbols (list symbols)) t)
      (let ((name (%text-of s)))
        (unless (eq p *lisp-package*)
          (unless (%own name p) (setf (gethash name (package-table p)) (list (%intern-in name p))))
          (setf (gethash name (package-exports p)) t))))))

;;; Make symbols of other packages a package's own. It is an error if it has another of the same name.
;;;
;;;     symbols  a symbol, or a list of them
;;;     package  where to, the present one if not given
;;;     Returns  T
(defun import (symbols &optional (package *package*))
  (let ((p (%package package)))
    (dolist (s (if (listp symbols) symbols (list symbols)) t)
      (let ((there (%visible (symbol-name s) p)))
        (when (and there (not (eq (car there) s))) (error "~a already has another symbol called ~a" (package-name p) (symbol-name s)))
        (setf (gethash (symbol-name s) (package-table p)) (list s))))))

;;; Give a package symbols of its own, in place of those of the same name in the packages that it uses.
;;;
;;;     names    a string or symbol, or a list of them
;;;     package  which, the present one if not given
;;;     Returns  T
(defun shadow (names &optional (package *package*))
  (let ((p (%package package)))
    (dolist (name (%names-of names) t) (unless (%own name p) (%add-symbol name p)))))

;;; See all that other packages export. It is an error if there would then be two symbols of one name.
;;;
;;;     packages  a package or its name, or a list of them
;;;     package   which is to see them, the present one if not given
;;;     Returns   T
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

;;; Make a package that uses nothing. Common Lisp's make-package is taken here by the structure's own function.
;;;
;;;     name       its name, a string
;;;     nicknames  other names for it
(defun make-package* (name nicknames)
  (let ((p (make-package :name name :nicknames nicknames :exports (make-hash-table :test 'equal) :table (make-hash-table :test 'equal))))
    (push p *packages*)
    p))

;;; What defpackage does when it is run. Shadowing comes before using, so that the two don't clash.
;;;
;;;     name     its name. If there is one already it is changed
;;;     options  as defpackage has them
;;;     Returns  the package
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

;;; Define a package.
;;;
;;;     name     its name
;;;     options  (:use package ...), which is COMMON-LISP if it is left out, (:export name ...), (:shadow name
;;;              ...), (:nicknames name ...) and (:import-from package name ...)
;;;     Returns  the package
(defmacro defpackage (name &rest options) `(%define-package ',name ',options))

;;; Change to another package. What is read from then on is in it.
;;;
;;;     name     its name
;;;     Returns  the package
(defmacro in-package (name) `(setq *package* (%package ',name)))

;;; Call a function with each of a package's own symbols.
;;;
;;;     f        the function
;;;     package  which
(defun do-package* (f package)
  (let ((p (%package package)))
    (if (eq p *lisp-package*) (maphash (lambda (n s) (funcall f s)) *names*)
        (maphash (lambda (n s) (funcall f (car s))) (package-table p)))))

;;; Do the body for each of a package's own symbols. Common Lisp's does those that it uses, too.
;;;
;;;     what  (variable package), with the present package if it is left out
;;;     body  what to do
(defmacro do-symbols (what &rest body) `(do-package* (lambda (,(car what)) ,@body) ,(or (cadr what) '*package*)))

;;; Reading a:b and a::b, and printing them only when they are needed

;;; Where the first : is.
;;;
;;;     s        a string
;;;     Returns  its place, from 0, or NIL
(defun %colon (s) (dotimes (i (%size s) nil) (when (eq (%byte s i) 58) (return i))))

;;; The symbol that somebody typed, which can be name, :name, package:name or package::name.
;;;
;;;     s  what was typed, in capitals
(defun %token-symbol (s)
  (let ((colon (%colon s)))
    (if (or (null colon) (eq colon 0)) (intern s)
        (let* ((p (%package (%part s 0 colon))) (inside (and (< (+ colon 1) (%size s)) (eq (%byte s (+ colon 1)) 58)))
               (name (%part s (+ colon (if inside 2 1)) (%size s))))
          (cond ((eq p (find-package "KEYWORD")) (intern (%concatenate ":" name)))
                (inside (%intern-in name p))
                (t (car (or (%exported name p) (error "~a isn't exported by ~a" name (package-name p))))))))))

;;; Print what has to go in front of a symbol's name so that reading it here gives the same symbol : nothing, a
;;; package, or #: if it is in none.
;;;
;;;     s  the symbol
(defun %write-package (s)
  (unless (eq (car (or (%visible (symbol-name s) *package*) '(%nothing))) s)
    (let ((p (symbol-package s)))
      (if (and (null (%slot s 4)) (not (eq (gethash (symbol-name s) *names*) s)))
          (%write-string "#:")                          ; it isn't in any
          (progn (%write-string (package-name p)) (%write-string (if (%exported (symbol-name s) p) ":" "::")))))))

;;; Make COMMON-LISP, KEYWORD and COMMON-LISP-USER, and go to the last.
(defun %start-packages ()
  (setq *lisp-package* (make-package* "COMMON-LISP" '("CL" "LISP")))
  (make-package* "KEYWORD" nil)
  (let ((user (make-package* "COMMON-LISP-USER" '("CL-USER" "USER")))) (use-package *lisp-package* user) (setq *package* user)))
