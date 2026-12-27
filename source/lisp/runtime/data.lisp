;;; *******************************************************************************************
;;;
;;;     Name :      data.lisp
;;;     Purpose :   Strings, vectors, symbols and hash tables.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; A character's number.
;;;
;;;     c        the character
;;;     Returns  0 to 255
(defun char-code (c) (if (characterp c) (%char-code c) (error "not a character" c)))

;;; The character with a number.
;;;
;;;     n  0 to 255
(defun code-char (n) (if (and (%fixnump n) (>= n 0) (< n 256)) (%code-char n) (error "no such character" n)))

;;; Vectors, strings and bytes

;;; Make an array of bytes. Ours, not Common Lisp's.
;;;
;;;     n  how many. They start as 0
(defun make-bytes (n) (%service 2 4 n 0))

;;; Make a string of spaces.
;;;
;;;     n  how many
(defun make-string (n) (%service 2 3 n 32))

;;; Make a vector. There are no arrays of more dimensions yet.
;;;
;;;     n                how many elements
;;;     initial-element  what they all start as, NIL if not given
(defun make-array (n &key initial-element) (%service 2 2 n initial-element))

;;; Make a vector from its elements.
;;;
;;;     l  the elements
(defun vector (&rest l)
  (let ((v (make-array (length l))) (i 0))
    (dolist (x l v) (%set-slot v i x) (setq i (+ i 1)))))

;;; How many elements there are.
;;;
;;;     x  a list, vector, string or bytes
(defun length (x)
  (cond ((listp x) (let ((n 0)) (%while x (setq n (+ n 1)) (setq x (cdr x))) n))
        ((or (vectorp x) (stringp x) (%bytesp x)) (%size x))
        (t (error "it has no length" x))))

;;; Give an error if there is no such element.
;;;
;;;     a  a vector, string or bytes
;;;     i  the element's number
(defun %check-index (a i)
  (unless (and (%fixnump i) (>= i 0) (%objectp a) (< i (%size a))) (error "there is no such element" i a)))

;;; One element of a vector, string or bytes.
;;;
;;;     a  the vector, string or bytes
;;;     i  which, from 0
(defun aref (a i)
  (%check-index a i)
  (case (%type a)
    (2 (%slot a i))
    (3 (%code-char (%byte a i)))
    (4 (%byte a i))
    (t (error "not an array" a))))

;;; One element of a vector. Here it is the same as aref.
;;;
;;;     a  the vector
;;;     i  which, from 0
(defun svref (a i) (aref a i))

;;; One character of a string.
;;;
;;;     s  the string
;;;     i  which, from 0
(defun char (s i) (aref s i))

;;; What setf does for aref, svref and char.
;;;
;;;     a        a vector, string or bytes
;;;     i        which element, from 0
;;;     v        what to put there. It must be a character for a string, and a number for bytes
;;;     Returns  v
(defun %aset (a i v)
  (%check-index a i)
  (case (%type a)
    (2 (%set-slot a i v))
    (3 (%set-byte a i (char-code v)) v)
    (4 (if (%fixnump v) (%set-byte a i v) (error "not a byte" v)))
    (t (error "not an array" a))))

;;; Are two strings the same, capitals and all ?
;;;
;;;     a  a string
;;;     b  another
(defun string= (a b)
  (let ((n (%size a)) (i 0))
    (and (eq n (%size b))
         (progn (%while (and (< i n) (eq (%byte a i) (%byte b i))) (setq i (+ i 1))) (eq i n)))))

;;; Copy part of a string, with no checks.
;;;
;;;     s     the string
;;;     from  where to start, from 0
;;;     to    the first character that isn't wanted
(defun %part (s from to)
  (let ((new (make-string (- to from))) (i 0))
    (%while (< from to) (%set-byte new i (%byte s from)) (setq i (+ i 1)) (setq from (+ from 1)))
    new))

;;; A copy of a string in capitals.
;;;
;;;     s  a string, or a symbol, for its name
(defun string-upcase (s)
  (when (symbolp s) (setq s (symbol-name s)))
  (let ((new (make-string (%size s))))
    (dotimes (i (%size s) new)
      (let ((c (%byte s i))) (%set-byte new i (if (and (>= c 97) (<= c 122)) (- c 32) c))))))

;;; Join things together as text.
;;;
;;;     things   strings, and anything else, which is as princ would print it
;;;     Returns  a new string
(defun %concatenate (&rest things)
  (let ((strings (mapcar (lambda (x) (if (stringp x) x (%shown x nil))) things)) (n 0))
    (dolist (s strings) (setq n (+ n (%size s))))
    (let ((new (make-string n)) (at 0))
      (dolist (s strings new)
        (dotimes (i (%size s)) (%set-byte new at (%byte s i)) (setq at (+ at 1)))))))

;;; Symbols : value, function, name, property list, package. A keyword's package is T for now

;;; A symbol's name.
;;;
;;;     s        the symbol
;;;     Returns  a string, without the : of a keyword
(defun symbol-name (s)
  (cond ((null s) "NIL") ((symbolp s) (%slot s 2)) (t (error "not a symbol" s))))

;;; Is it a keyword, such as :test ?
;;;
;;;     s  anything
(defun keywordp (s) (and s (symbolp s) (eq (%slot s 4) t)))

;;; NIL's property list. It is a cons, and so has no slot for one.
(defvar *nil-properties* nil)

;;; All of a symbol's properties, as (key value key value ...).
;;;
;;;     s  the symbol
(defun symbol-plist (s) (if s (%slot s 3) *nil-properties*))

;;; A property of a symbol. setf can change it.
;;;
;;;     s        the symbol
;;;     key      which property. It is compared with eq
;;;     default  what to return if there isn't one, NIL if not given
(defun get (s key &optional default)
  (let ((l (symbol-plist s)))
    (%while (and l (not (eq (car l) key))) (setq l (cddr l)))
    (if l (cadr l) default)))

;;; What setf does for get.
;;;
;;;     s        the symbol
;;;     key      which property
;;;     value    its new value
;;;     Returns  value
(defun %put (s key value)
  (let ((l (symbol-plist s)))
    (%while (and l (not (eq (car l) key))) (setq l (cddr l)))
    (cond (l (rplaca (cdr l) value))
          (s (%set-slot s 3 (cons key (cons value (%slot s 3)))))
          (t (setq *nil-properties* (cons key (cons value *nil-properties*)))))
    value))

;;; The function that expands a macro, or NIL if the symbol isn't one. It takes the macro's arguments, not the
;;; whole form.
;;;
;;;     s  the symbol
(defun macro-function (s) (get s '%macro))

;;; Has defvar or something like it made this a special variable ?
;;;
;;;     s  the symbol
(defun special-variable-p (s) (get s '%special))

;;; Make a symbol a special variable everywhere, from now on.
;;;
;;;     s        the symbol
;;;     Returns  the symbol
(defun %proclaim-special (s) (%put s '%special t) s)

;;; The value of a special variable, by its symbol. There are no checks : see boundp.
;;;
;;;     s  the symbol
(defun symbol-value (s) (%slot s 0))

;;; Has a special variable got a value ?
;;;
;;;     s  the symbol
(defun boundp (s) (not (%unboundp (%slot s 0))))

;;; Make a new symbol that is in no package. Its value and function are copied from %nothing, which never has
;;; either.
;;;
;;;     name  its name
(defun %make-symbol (name)
  (let ((s (%service 2 0 5 nil)))
    (%set-slot s 0 (%slot '%nothing 0)) (%set-slot s 1 (%function-of '%nothing)) (%set-slot s 2 name) s))

;;; What is in a symbol's function slot, whether or not it is a real one.
;;;
;;;     s  the symbol
(defun %function-of (s) (%slot s 1))

;;; A function's name. A closure has the function that it was made from in that slot, and so the name is there.
;;;
;;;     f  the function
(defun %function-name (f) (let ((n (%slot f 1))) (if (functionp n) (%slot n 1) n)))

;;; How many gensym has made.
(defvar *gensyms* 0)

;;; Make a symbol that can't be the same as any other, for a macro's own variables.
;;;
;;;     prefix  what its name starts with. A number follows
(defun gensym (&optional (prefix "G")) (setq *gensyms* (+ *gensyms* 1)) (%make-symbol (%concatenate prefix *gensyms*)))

;;; Every symbol of COMMON-LISP and every keyword, by its name, with a : in front if it is a keyword. The first
;;; intern makes it.
(defvar *names* nil)

;;; The package that names are looked for in. It is NIL until packages.lisp has started them.
(defvar *package* nil)

;;; Find the symbol with a name, or make it.
;;;
;;;     name     its name, in capitals if it is to be what somebody types. One that starts with : gives a keyword
;;;     package  the package to look in, the present one if not given
(defun intern (name &optional (package *package*))
  (if (and package (not (and (> (%size name) 1) (eq (%byte name 0) 58))))
      (%intern-in name (%package package))
      (%base-intern name)))

;;; What intern does for COMMON-LISP, for keywords, and before there are packages.
;;;
;;;     name  the name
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

;;; Make a table that finds things quickly.
;;;
;;;     test  how its keys are compared. 'equal is for strings and lists, and anything else is taken as eql
(defun make-hash-table (&key test)
  (let ((h (%service 2 8 7 nil)))
    (%set-slot h 0 'hash-table)
    (%set-slot h 1 (or (eq test 'equal) (eq test (function equal))))
    (%set-slot h 2 0) (%set-slot h 3 (make-array 16)) (%set-slot h 4 (%collections)) (%set-slot h 5 (%full-collections))
    h))

;;; How many things are in a hash table.
;;;
;;;     h  the table
(defun hash-table-count (h) (%slot h 2))

;;; Mix a number into a hash, keeping it a fixnum.
;;;
;;;     a  the hash so far
;;;     b  the number
(defun %mix (a b) (logand (+ (* (logand a 1048575) 31) b) 536870911))

;;; Work out something's hash. Numbers and characters use their value, and strings and lists do if the table is an
;;; equal one. Anything else uses its address.
;;;
;;;     k  the key
;;;     h  the table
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

;;; Use something's address as its hash. If it is new it will soon move, so the table is marked, to be put in
;;; order after the next collection.
;;;
;;;     k  the key
;;;     h  the table
(defun %place (k h)
  (unless (%oldp k) (%set-slot h 6 t))
  (logand (%address k) 536870911))

;;; Which bucket a hash goes in.
;;;
;;;     n  the hash
;;;     v  the vector of buckets
(defun %bucket (n v) (rem (logxor n (ash n -7)) (%size v)))

;;; Put everything in a table into its right bucket, as addresses have changed, or it is to have more of them. The
;;; entries are moved, not copied, so nothing is allocated while that is done.
;;;
;;;     h     the table
;;;     size  how many buckets it is to have
(defun %in-order (h size)
  (let ((old (%slot h 3)) (new (make-array size)))
    ;; The two counts are read after the last thing that could collect
    (%set-slot h 6 nil) (%set-slot h 4 (%collections)) (%set-slot h 5 (%full-collections))
    (dotimes (i (%size old))
      (let ((l (%slot old i)))
        (%while l
          (let ((next (cdr l)) (b (%bucket (%hash (caar l) h) new)))
            (rplacd l (%slot new b)) (%set-slot new b l) (setq l next)))))
    (%set-slot h 3 new)))

;;; Find an entry in a table, which is put in order first if there has been a collection that could have moved its
;;; keys.
;;;
;;;     k        the key
;;;     h        the table
;;;     Returns  the entry, (key . value), or NIL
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

;;; Look something up in a hash table. setf puts it there.
;;;
;;;     k        the key
;;;     h        the table
;;;     default  what to return if it isn't there, NIL if not given
;;;     Returns  its value, and T if it was there
(defun gethash (k h &optional default)
  (let* ((held (%hold 1)) (e (%find-entry k h)))
    (%hold held)
    (if e (values (cdr e) t) (values default nil))))

;;; What setf does for gethash. The table grows when it has twice as many entries as buckets.
;;;
;;;     k        the key
;;;     h        the table
;;;     value    what to keep
;;;     Returns  value
(defun %puthash (k h value)
  (let* ((held (%hold 1)) (e (%find-entry k h)))
    (if e (rplacd e value)
        (let ((new (cons (cons k value) nil)))
          (when (> (%slot h 2) (* 2 (%size (%slot h 3)))) (%in-order h (* 4 (%size (%slot h 3)))))
          (%find-entry k h)                             ; in order again, if making those collected
          (let* ((v (%slot h 3)) (b (%bucket (%hash k h) v)))
            (rplacd new (%slot v b)) (%set-slot v b new) (%set-slot h 2 (+ (%slot h 2) 1)))))
    (%hold held)
    value))

;;; Keyword arguments : the compiler calls these

;;; Find a keyword argument. Compiled functions with &key call it.
;;;
;;;     l        the arguments
;;;     key      the keyword
;;;     Returns  the arguments from the keyword on, or NIL
(defun %find-key (l key) (block nil (%while l (when (eq (car l) key) (return l)) (setq l (cddr l))) nil))

;;; Give an error if there is a keyword argument that the function doesn't have. Compiled functions with &key call
;;; it.
;;;
;;;     l     the arguments
;;;     keys  the keywords that it has
(defun %check-keys (l keys)
  (%while l (unless (member (car l) keys) (error "there is no such keyword argument" (car l))) (setq l (cddr l))))
