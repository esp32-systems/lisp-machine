;;; *******************************************************************************************
;;;
;;;     Name :      data.lisp
;;;     Purpose :   Strings, vectors, symbols and hash tables.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

(defun char-code (c) (if (characterp c) (%char-code c) (error "not a character" c)))
(defun code-char (n) (if (and (%fixnump n) (>= n 0) (< n 256)) (%code-char n) (error "no such character" n)))

;;; Vectors, strings and bytes

(defun make-bytes (n) (%service 2 4 n 0))
(defun make-string (n) (%service 2 3 n 32))
(defun make-array (n &key initial-element) (%service 2 2 n initial-element))
(defun vector (&rest l)
  (let ((v (make-array (length l))) (i 0))
    (dolist (x l v) (%set-slot v i x) (setq i (+ i 1)))))

(defun length (x)
  (cond ((listp x) (let ((n 0)) (%while x (setq n (+ n 1)) (setq x (cdr x))) n))
        ((or (vectorp x) (stringp x) (%bytesp x)) (%size x))
        (t (error "it has no length" x))))

(defun %check-index (a i)
  (unless (and (%fixnump i) (>= i 0) (%objectp a) (< i (%size a))) (error "there is no such element" i a)))

(defun aref (a i)
  (%check-index a i)
  (case (%type a)
    (2 (%slot a i))
    (3 (%code-char (%byte a i)))
    (4 (%byte a i))
    (t (error "not an array" a))))
(defun svref (a i) (aref a i))
(defun char (s i) (aref s i))

(defun %aset (a i v)
  (%check-index a i)
  (case (%type a)
    (2 (%set-slot a i v))
    (3 (%set-byte a i (char-code v)) v)
    (4 (if (%fixnump v) (%set-byte a i v) (error "not a byte" v)))
    (t (error "not an array" a))))

(defun string= (a b)
  (let ((n (%size a)) (i 0))
    (and (eq n (%size b))
         (progn (%while (and (< i n) (eq (%byte a i) (%byte b i))) (setq i (+ i 1))) (eq i n)))))

(defun %part (s from to)                                ; of a string
  (let ((new (make-string (- to from))) (i 0))
    (%while (< from to) (%set-byte new i (%byte s from)) (setq i (+ i 1)) (setq from (+ from 1)))
    new))

(defun string-upcase (s)
  (when (symbolp s) (setq s (symbol-name s)))
  (let ((new (make-string (%size s))))
    (dotimes (i (%size s) new)
      (let ((c (%byte s i))) (%set-byte new i (if (and (>= c 97) (<= c 122)) (- c 32) c))))))

(defun %concatenate (&rest things)                      ; as they would be printed
  (let ((strings (mapcar (lambda (x) (if (stringp x) x (%shown x nil))) things)) (n 0))
    (dolist (s strings) (setq n (+ n (%size s))))
    (let ((new (make-string n)) (at 0))
      (dolist (s strings new)
        (dotimes (i (%size s)) (%set-byte new at (%byte s i)) (setq at (+ at 1)))))))

;;; Symbols : value, function, name, property list, package. A keyword's package is T for now

(defun symbol-name (s)
  (cond ((null s) "NIL") ((symbolp s) (%slot s 2)) (t (error "not a symbol" s))))
(defun keywordp (s) (and s (symbolp s) (eq (%slot s 4) t)))
(defvar *nil-properties* nil)
(defun symbol-plist (s) (if s (%slot s 3) *nil-properties*))

(defun get (s key &optional default)
  (let ((l (symbol-plist s)))
    (%while (and l (not (eq (car l) key))) (setq l (cddr l)))
    (if l (cadr l) default)))
(defun %put (s key value)
  (let ((l (symbol-plist s)))
    (%while (and l (not (eq (car l) key))) (setq l (cddr l)))
    (cond (l (rplaca (cdr l) value))
          (s (%set-slot s 3 (cons key (cons value (%slot s 3)))))
          (t (setq *nil-properties* (cons key (cons value *nil-properties*)))))
    value))

(defun macro-function (s) (get s '%macro))
(defun special-variable-p (s) (get s '%special))
(defun %proclaim-special (s) (%put s '%special t) s)
(defun symbol-value (s) (%slot s 0))
(defun boundp (s) (not (%unboundp (%slot s 0))))

(defun %make-symbol (name)
  (let ((s (%service 2 0 5 nil)))
    (%set-slot s 0 (%slot '%nothing 0)) (%set-slot s 1 (%function-of '%nothing)) (%set-slot s 2 name) s))
(defun %function-of (s) (%slot s 1))                    ; %nothing has neither a value nor a function

(defun %function-name (f) (let ((n (%slot f 1))) (if (functionp n) (%slot n 1) n)))

(defvar *gensyms* 0)
(defun gensym (&optional (prefix "G")) (setq *gensyms* (+ *gensyms* 1)) (%make-symbol (%concatenate prefix *gensyms*)))

(defvar *names* nil)                                    ; every symbol, by its name, with a : if it is a keyword
(defvar *package* nil)                                  ; nil until packages.lisp starts them
(defun intern (name &optional (package *package*))
  (if (and package (not (and (> (%size name) 1) (eq (%byte name 0) 58))))
      (%intern-in name (%package package))
      (%base-intern name)))

(defun %base-intern (name)
  (unless *names*
    (setq *names* (make-hash-table :test 'equal))
    (dolist (s *symbols*) (%puthash (if (keywordp s) (%concatenate ":" (symbol-name s)) (symbol-name s)) *names* s))
    (%puthash "NIL" *names* nil))
  (or (gethash name *names*)
      (if (string= name "NIL") nil
          (let ((s (%make-symbol name)))
            (when (and (> (%size name) 1) (eq (%byte name 0) 58))
              (%set-slot s 2 (%part name 1 (%size name))) (%set-slot s 4 t) (%set-slot s 0 s))
            (%puthash name *names* s)))))

;;; Hash tables. A structure (slot 0 is its type) of : is it an equal table, how many are in it, the buckets, and the counts of
;;; collections when it was last put in order, with whether anything in it was new, and so was to move.
;;; Something's place comes from its address, if it isn't a number or a string.

(defun make-hash-table (&key test)
  (let ((h (%service 2 8 7 nil)))
    (%set-slot h 0 'hash-table)
    (%set-slot h 1 (or (eq test 'equal) (eq test (function equal))))
    (%set-slot h 2 0) (%set-slot h 3 (make-array 16)) (%set-slot h 4 (%collections)) (%set-slot h 5 (%full-collections))
    h))
(defun hash-table-count (h) (%slot h 2))

(defun %mix (a b) (logand (+ (* (logand a 1048575) 31) b) 536870911))

(defun %hash (k h)
  (cond ((%fixnump k) (logand k 536870911))
        ((%objectp k)
         (case (%type k)
           (6 (+ (%byte k 0) (* 256 (%byte k 1))))
           (7 (+ (%byte k 2) (* 256 (%byte k 1))))
           (3 (if (%slot h 1) (let ((n 7)) (dotimes (i (%size k) n) (setq n (%mix n (%byte k i))))) (%place k h)))
           (t (%place k h))))
        ((and (consp k) (%slot h 1))
         (let ((n 3)) (%while (consp k) (setq n (%mix n (%hash (car k) h))) (setq k (cdr k))) (%mix n (if k (%hash k h) 1))))
        ((characterp k) (%char-code k))
        (t (%place k h))))
(defun %place (k h)
  (unless (%oldp k) (%set-slot h 6 t))
  (logand (%address k) 536870911))
(defun %bucket (n v) (rem (logxor n (ash n -7)) (%size v)))

(defun %in-order (h size)                               ; everything back in its right place
  (let ((old (%slot h 3)) (new (make-array size)))
    ;; The two counts are read after the last thing that could collect
    (%set-slot h 6 nil) (%set-slot h 4 (%collections)) (%set-slot h 5 (%full-collections))
    (dotimes (i (%size old))
      (let ((l (%slot old i)))
        (%while l
          (let ((next (cdr l)) (b (%bucket (%hash (caar l) h) new)))
            (rplacd l (%slot new b)) (%set-slot new b l) (setq l next)))))
    (%set-slot h 3 new)))

(defun %find-entry (k h)
  (let ((n (%hash k h)))
    (unless (and (eq (%slot h 5) (%full-collections)) (or (not (%slot h 6)) (eq (%slot h 4) (%collections))))
      (%in-order h (%size (%slot h 3)))
      (setq n (%hash k h)))
    (let ((l (%slot (%slot h 3) (%bucket n (%slot h 3)))))
      (if (%slot h 1)
          (%while (and l (not (equal (caar l) k))) (setq l (cdr l)))
          (%while (and l (not (eql (caar l) k))) (setq l (cdr l))))
      (car l))))

(defun gethash (k h &optional default)
  (let ((e (%find-entry k h))) (if e (values (cdr e) t) (values default nil))))
(defun %puthash (k h value)
  (let ((e (%find-entry k h)))
    (if e (rplacd e value)
        (let ((new (cons (cons k value) nil)))
          (when (> (%slot h 2) (* 2 (%size (%slot h 3)))) (%in-order h (* 4 (%size (%slot h 3)))))
          (%find-entry k h)                             ; in order again, if making those collected
          (let* ((v (%slot h 3)) (b (%bucket (%hash k h) v)))
            (rplacd new (%slot v b)) (%set-slot v b new) (%set-slot h 2 (+ (%slot h 2) 1)))))
    value))

;;; Keyword arguments : the compiler calls these

(defun %find-key (l key) (block nil (%while l (when (eq (car l) key) (return l)) (setq l (cddr l))) nil))
(defun %check-keys (l keys)
  (%while l (unless (member (car l) keys) (error "there is no such keyword argument" (car l))) (setq l (cddr l))))
