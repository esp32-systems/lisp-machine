;;; *******************************************************************************************
;;;
;;;     Name :      library.lisp
;;;     Purpose :   The rest of the everyday functions : sequences, strings, loop, format and others.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************
;;;
;;;     The compiler doesn't use anything here, so the bootstrap doesn't need it.

;;; What it was given.
;;;
;;;     x  anything
(defun identity (x) x)

;;; Make a function that says the opposite.
;;;
;;;     f  the function
(defun complement (f) (lambda (&rest l) (not (apply f l))))

;;; Make a function that always returns the same thing, whatever it is given.
;;;
;;;     x  what it returns
(defun constantly (x) (lambda (&rest l) x))

;;; Is a whole number even ?
;;;
;;;     n  the number
(defun evenp (n) (= (logand n 1) 0))

;;; Is a whole number odd ?
;;;
;;;     n  the number
(defun oddp (n) (not (evenp n)))

;;; Is it more than 0 ?
;;;
;;;     n  a number
(defun plusp (n) (> n 0))

;;; Is it less than 0 ?
;;;
;;;     n  a number
(defun minusp (n) (< n 0))

;;; A number without its sign.
;;;
;;;     n  the number
(defun abs (n) (if (< n 0) (- n) n))

;;; Its sign : 1, 0 or -1.
;;;
;;;     n  a number
(defun signum (n) (cond ((> n 0) 1) ((< n 0) -1) (t 0)))

;;; The largest whole number that divides both.
;;;
;;;     a  a whole number
;;;     b  another
(defun gcd (&optional (a 0) (b 0)) (%while (not (= b 0)) (let ((r (rem a b))) (setq a b) (setq b r))) (abs a))

;;; The smallest whole number that both divide.
;;;
;;;     a  a whole number
;;;     b  another
(defun lcm (a b) (if (or (= a 0) (= b 0)) 0 (abs (* (truncate a (gcd a b)) b))))

;;; A number to a power.
;;;
;;;     base  the number
;;;     n     the power. If it is negative the answer is 1 divided by the positive one
(defun expt (base n)
  (cond ((floatp n) (%service 23 9 base n))
        ((< n 0) (/ 1 (expt base (- n))))
        (t (let ((r 1)) (%while (> n 0) (when (oddp n) (setq r (* r base))) (setq n (ash n -1)) (when (> n 0) (setq base (* base base)))) r))))

;;; The whole part of a square root, by Newton's method.
;;;
;;;     n  a whole number that isn't negative
(defun isqrt (n)
  (if (< n 2) n
      (let* ((x (ash 1 (ash (+ (integer-length n) 1) -1))) (y (ash (+ x (truncate n x)) -1)))
        (%while (< y x) (setq x y) (setq y (ash (+ x (truncate n x)) -1)))
        x)))

;;; Divide, and round up.
;;;
;;;     a        a number
;;;     b        what to divide it by, 1 if not given
;;;     Returns  how many times it goes, and what is left over, which isn't positive if b is
(defun ceiling (a &optional (b 1)) (let ((q (- (floor (- a) b)))) (values q (- a (* q b)))))

;;; The nearest whole number. Halves go to the even one.
;;;
;;;     a        a number
;;;     b        what to divide it by, 1 if not given
;;;     Returns  the whole number, and what is left over
(defun round (a &optional (b 1))
  (multiple-value-bind (q r) (floor a b)
    (let ((twice (* 2 (abs r))) (whole (abs b)))
      (if (or (> twice whole) (and (= twice whole) (oddp q))) (values (+ q 1) (- r b)) (values q r)))))

;;; A number as a float. They have 24 bits, which is about 7 digits.
;;;
;;;     x     the number
;;;     like  is ignored, as there is only one kind
(defun float (x &optional like) (%service 4 0 x 0.0))

;;; The ratio of a circle's circumference to its diameter.
(defvar pi 3.1415927)

;;; A square root, as a float.
;;;
;;;     x  a number that isn't negative
(defun sqrt (x) (when (< x 0) (error "there are no complex numbers, for the square root of" x)) (%service 23 0 x nil))

;;; e to a power.
;;;
;;;     x  the power
(defun exp (x) (%service 23 1 x nil))

;;; A logarithm.
;;;
;;;     x     a number more than 0
;;;     base  its base, which is e if not given
(defun log (x &optional base)
  (when (<= x 0) (error "there is no logarithm of" x))
  (if base (/ (log x) (log base)) (%service 23 2 x nil)))

;;; The sine of an angle.
;;;
;;;     x  the angle, in radians
(defun sin (x) (%service 23 3 x nil))

;;; The cosine of an angle.
;;;
;;;     x  the angle, in radians
(defun cos (x) (%service 23 4 x nil))

;;; The tangent of an angle.
;;;
;;;     x  the angle, in radians
(defun tan (x) (%service 23 5 x nil))

;;; The angle that has this sine.
;;;
;;;     x  -1 to 1
(defun asin (x) (when (> (abs x) 1) (error "no angle has the sine" x)) (%service 23 6 x nil))

;;; The angle that has this cosine.
;;;
;;;     x  -1 to 1
(defun acos (x) (when (> (abs x) 1) (error "no angle has the cosine" x)) (%service 23 7 x nil))

;;; The angle that has this tangent, or the angle of the point (x,y).
;;;
;;;     y  the tangent, or how far up the point is
;;;     x  how far along it is, if it is given
(defun atan (y &optional (x 1)) (%service 23 8 y x))

;;; Is it a number ?
;;;
;;;     x  anything
(defun numberp (x) (or (integerp x) (floatp x)))

;;; Is one bit of a number 1 ?
;;;
;;;     i  which bit, 0 for the lowest
;;;     n  a whole number
(defun logbitp (i n) (oddp (ash n (- i))))

;;; Have two numbers any 1 bits in common ?
;;;
;;;     a  a whole number
;;;     b  another
(defun logtest (a b) (not (= (logand a b) 0)))

;;; Where random has got to. Set it to have the same numbers again.
(defvar *seed* 20261227)

;;; A number that can't be guessed easily, though it is no good for secrets.
;;;
;;;     n        a whole number
;;;     Returns  a whole number from 0 to one less than n
(defun random (n)
  (let ((bits 0) (size (+ (integer-length n) 16)))
    (%while (> size 0)
      (setq *seed* (logand (+ (* *seed* 1103515245) 12345) 2147483647))
      (setq bits (+ (ash bits 15) (ash *seed* -16))) (setq size (- size 15)))
    (mod bits n)))

;;; Lists

;;; A list without its last elements.
;;;
;;;     l  the list, which isn't changed
;;;     n  how many to leave out, 1 if not given
(defun butlast (l &optional (n 1))
  (let ((r nil) (k (- (length l) n))) (%while (> k 0) (push (pop l) r) (setq k (- k 1))) (nreverse r)))

;;; Copy a list. What is in it is shared.
;;;
;;;     l  the list
(defun copy-list (l) (append l nil))

;;; Copy a list, and the lists in it.
;;;
;;;     x  the list
(defun copy-tree (x) (if (consp x) (cons (copy-tree (car x)) (copy-tree (cdr x))) x))

;;; Make a list of the same thing.
;;;
;;;     n                how long
;;;     initial-element  what is in it, NIL if not given
(defun make-list (n &key initial-element) (let ((l nil)) (dotimes (i n l) (push initial-element l))))

;;; Join lists together by changing them, without copying.
;;;
;;;     lists  the lists, all but the last of which are changed
(defun nconc (&rest lists)
  (let ((r nil))
    (dolist (l (reverse lists) r) (cond ((null l) nil) ((null r) (setq r l)) (t (rplacd (last l) r) (setq r l))))))

;;; Put a pair on the front of a list of pairs, for assoc.
;;;
;;;     k  its key
;;;     v  its value
;;;     l  the list
(defun acons (k v l) (cons (cons k v) l))

;;; Make a list of pairs, for assoc, from a list of keys and one of values.
;;;
;;;     ks  the keys
;;;     vs  the values
;;;     l   a list of pairs for them to go in front of
(defun pairlis (ks vs &optional l) (append (mapcar #'cons ks vs) l))

;;; Find something in a list of the form (key value key value ...).
;;;
;;;     l        the list
;;;     key      what to look for, with eq
;;;     default  what to return if it isn't there, NIL if not given
(defun getf (l key &optional default) (let ((x (%find-key l key))) (if x (cadr x) default)))

;;; Put something on the front of a list if it isn't in it.
;;;
;;;     x     the thing
;;;     l     the list
;;;     test  how to compare, eql if not given
(defun adjoin (x l &key (test #'eql)) (if (member x l :test test) l (cons x l)))

;;; What is in either list.
;;;
;;;     a     a list without repeats
;;;     b     another
;;;     test  how to compare, eql if not given
(defun union (a b &key (test #'eql)) (dolist (x a b) (unless (member x b :test test) (push x b))))

;;; What is in both lists.
;;;
;;;     a     a list
;;;     b     another
;;;     test  how to compare, eql if not given
(defun intersection (a b &key (test #'eql)) (remove-if-not (lambda (x) (member x b :test test)) a))

;;; What is in the first list, and not in the second.
;;;
;;;     a     a list
;;;     b     another
;;;     test  how to compare, eql if not given
(defun set-difference (a b &key (test #'eql)) (remove-if (lambda (x) (member x b :test test)) a))

;;; Change something for another, everywhere in a list and the lists in it.
;;;
;;;     new  what to put
;;;     old  what to take out
;;;     x    the list, which isn't changed
(defun subst (new old x) (cond ((eql x old) new) ((consp x) (cons (subst new old (car x)) (subst new old (cdr x)))) (t x)))

;;; Call a function with a list, then with its rest, and so on until it is empty.
;;;
;;;     f        the function
;;;     l        the list
;;;     Returns  a list of what it returned
(defun maplist (f l) (let ((r nil)) (%while l (push (funcall f l) r) (setq l (cdr l))) (nreverse r)))

;;; The fifth element of a list, or NIL if there isn't one.
;;;
;;;     l  the list
(defun fifth (l) (nth 4 l))

;;; Look for the first element for which something is true.
;;;
;;;     f        the function to ask
;;;     l        the list
;;;     Returns  the rest of the list, starting with it, or NIL
(defun member-if (f l) (%while (and l (not (funcall f (car l)))) (setq l (cdr l))) l)

;;; Find the first pair whose car something is true of.
;;;
;;;     f        the function to ask
;;;     l        a list of pairs
;;;     Returns  the pair, or NIL
(defun assoc-if (f l) (dolist (p l nil) (when (and p (funcall f (car p))) (return p))))

;;; Find a pair by its cdr.
;;;
;;;     x        what to look for
;;;     l        a list of pairs
;;;     test     how to compare, eql if not given
;;;     Returns  the pair, or NIL
(defun rassoc (x l &key (test #'eql)) (dolist (p l nil) (when (and p (funcall test x (cdr p))) (return p))))

(defsetf nth %set-nth)

;;; What setf does for nth.
;;;
;;;     n        which, from 0
;;;     l        the list
;;;     v        the new element
;;;     Returns  v
(defun %set-nth (n l v) (rplaca (nthcdr n l) v) v)

(defsetf symbol-value %set-symbol-value)

;;; Change a special variable, by its symbol.
;;;
;;;     s        the symbol
;;;     v        its new value
;;;     Returns  v
(defun set (s v) (%set-slot s 0 v))

;;; What setf does for symbol-value.
;;;
;;;     s        the symbol
;;;     v        its new value
;;;     Returns  v
(defun %set-symbol-value (s v) (set s v))

(defsetf symbol-function %set-symbol-function)

;;; What setf does for symbol-function.
;;;
;;;     s        the symbol
;;;     f        its new function
;;;     Returns  f
(defun %set-symbol-function (s f) (%set-slot s 1 f))

;;; Has a symbol got a function ?
;;;
;;;     s  the symbol
(defun fboundp (s) (not (eq (%function-of s) (%function-of '%nothing))))

;;; A symbol's function. setf can change it.
;;;
;;;     s  the symbol. It is an error if it has none
(defun symbol-function (s) (if (fboundp s) (%function-of s) (error "it has no function :" s)))

(defsetf first %set-car)

(defsetf second %set-cadr)

(defsetf rest %set-cdr)

(defsetf char %aset)

(defsetf elt %set-elt)

;;; Sequences : lists, vectors and strings. Most turn whatever it is into a list, and the answer back.

;;; The elements of a sequence, as a list.
;;;
;;;     s  a list, which is returned as it is, or a vector or string
(defun %as-list (s)
  (cond ((listp s) s)
        (t (let ((l nil) (i (length s))) (%while (> i 0) (setq i (- i 1)) (push (aref s i) l)) l))))

;;; Turn a list into the same kind of sequence as another.
;;;
;;;     l  the list
;;;     s  a list, vector or string
(defun %as-type-of (l s)
  (cond ((listp s) l) ((stringp s) (%string-of l)) (t (apply #'vector l))))

;;; Make a string from a list of characters.
;;;
;;;     l  the list
(defun %string-of (l) (let ((s (make-string (length l))) (i 0)) (dolist (c l s) (%aset s i c) (setq i (+ i 1)))))

;;; Turn something into another type.
;;;
;;;     x     a sequence or a number
;;;     type  list, vector or string for a sequence, or float for a number
(defun coerce (x type)
  (case type
    (list (%as-list x))
    (vector (if (vectorp x) x (apply #'vector (%as-list x))))
    (string (if (stringp x) x (%string-of (%as-list x))))
    (float (if (floatp x) x (+ x 0.0)))
    (t (error "coerce doesn't know the type" type))))

;;; One element of any sequence. setf can change it.
;;;
;;;     s  a list, vector or string
;;;     i  which, from 0
(defun elt (s i) (if (listp s) (nth i s) (aref s i)))

;;; What setf does for elt.
;;;
;;;     s        a list, vector or string
;;;     i        which, from 0
;;;     v        the new element
;;;     Returns  v
(defun %set-elt (s i v) (if (listp s) (%set-nth i s v) (%aset s i v)))

;;; Copy part of a sequence.
;;;
;;;     s     a list, vector or string
;;;     from  where to start, from 0
;;;     to    the first element that isn't wanted. It goes to the end if not given
(defun subseq (s from &optional to)
  (cond ((listp s) (let ((l (nthcdr from s))) (if to (butlast l (- (length l) (- to from))) (copy-list l))))
        ((stringp s)
         (let ((end (or to (%size s))))
           (if (and (<= 0 from) (<= from end) (<= end (%size s))) (%part s from end) (error "subseq : out of range" from end))))
        (t (let* ((n (- (or to (length s)) from)) (v (make-array n))) (dotimes (i n v) (%aset v i (aref s (+ from i))))))))

;;; Copy a sequence. What is in it is shared.
;;;
;;;     s  a list, vector or string
(defun copy-seq (s) (subseq s 0))

;;; Make two functions that look for something : <name>, which compares, and <name>-if, which asks a function.
;;;
;;;     name     the first's name
;;;     found    what to return. x is the element, and i its number
;;;     nothing  what to return if it isn't there
(defmacro %define-search (name found &optional nothing)
  `(progn
     (defun ,(%name name '-if) (f s &key (key #'identity) (start 0))
       (let ((i 0)) (dolist (x (%as-list s) ,nothing) (when (and (>= i start) (funcall f (funcall key x))) (return ,found)) (setq i (+ i 1)))))
     (defun ,name (item s &key (test #'eql) (key #'identity) (start 0))
       (,(%name name '-if) (lambda (x) (funcall test item x)) s :key key :start start))))

;;; Look for something in a sequence, and return it, or NIL. find-if asks a function instead.
(%define-search find x)

;;; Look for something in a sequence, and return its number, from 0, or NIL. position-if asks a function instead.
(%define-search position i)

;;; How many elements something is true of.
;;;
;;;     f    the function to ask
;;;     s    a list, vector or string
;;;     key  what to ask it about, which is the element itself if not given
(defun count-if (f s &key (key #'identity)) (let ((n 0)) (dolist (x (%as-list s) n) (when (funcall f (funcall key x)) (incf n)))))

;;; How many times something is in a sequence.
;;;
;;;     item  the thing
;;;     s     a list, vector or string
;;;     test  how to compare, eql if not given
;;;     key   what to compare, which is the element itself if not given
(defun count (item s &key (test #'eql) (key #'identity)) (count-if (lambda (x) (funcall test item x)) s :key key))

;;; A sequence without the elements that something is true of.
;;;
;;;     f    the function to ask
;;;     s    a list, vector or string, which isn't changed
;;;     key  what to ask it about, which is the element itself if not given
(defun remove-if (f s &key (key #'identity))
  (let ((r nil)) (dolist (x (%as-list s)) (unless (funcall f (funcall key x)) (push x r))) (%as-type-of (nreverse r) s)))

;;; Only the elements that something is true of.
;;;
;;;     f    the function to ask
;;;     s    a list, vector or string, which isn't changed
;;;     key  what to ask it about, which is the element itself if not given
(defun remove-if-not (f s &key (key #'identity)) (remove-if (complement f) s :key key))

;;; A sequence without one thing, however often it is there.
;;;
;;;     item  the thing
;;;     s     a list, vector or string, which isn't changed
;;;     test  how to compare, eql if not given
;;;     key   what to compare, which is the element itself if not given
(defun remove (item s &key (test #'eql) (key #'identity)) (remove-if (lambda (x) (funcall test item x)) s :key key))

;;; The same as remove here. In Common Lisp it may spoil the sequence, so use only what it returns.
;;;
;;;     item  the thing
;;;     s     a list, vector or string
;;;     test  how to compare, eql if not given
;;;     key   what to compare, which is the element itself if not given
(defun delete (item s &key (test #'eql) (key #'identity)) (remove item s :test test :key key))

;;; Change something for another, everywhere in a sequence.
;;;
;;;     new  what to put
;;;     old  what to take out
;;;     s    a list, vector or string, which isn't changed
(defun substitute (new old s) (%as-type-of (mapcar (lambda (x) (if (eql x old) new x)) (%as-list s)) s))

;;; A sequence with each thing in it only once, where it was last.
;;;
;;;     s     a list, vector or string, which isn't changed
;;;     test  how to compare, eql if not given
(defun remove-duplicates (s &key (test #'eql))
  (let ((r nil)) (dolist (x (reverse (%as-list s))) (unless (member x r :test test) (push x r))) (%as-type-of r s)))

;;; A sequence in the opposite order.
;;;
;;;     s  a list, vector or string, which isn't changed
(defun reverse (s)
  (let ((r nil)) (dolist (x (%as-list s)) (push x r)) (if (listp s) r (%as-type-of r s))))

;;; Combine all the elements into one, two at a time : (reduce #'+ '(1 2 3)) is (+ (+ 1 2) 3).
;;;
;;;     f              a function of two arguments
;;;     s              a list, vector or string
;;;     initial-value  what to start with. If it isn't given, that is the first element
;;;     key            what to combine, which is the elements themselves if not given
;;;     from-end       T to start at the other end
(defun reduce (f s &key (initial-value nil given) (key #'identity) from-end)
  (let ((l (mapcar key (%as-list s))))
    (when from-end (setq l (reverse l)))
    (cond (given nil) ((null l) (setq initial-value (funcall f))) (t (setq initial-value (pop l))))
    (dolist (x l initial-value)
      (setq initial-value (if from-end (funcall f x initial-value) (funcall f initial-value x))))))

;;; As mapcar, for any sequences.
;;;
;;;     type  what to return : list, vector or string, or NIL if it isn't wanted
;;;     f     the function
;;;     s     a sequence
;;;     more  other sequences, one for each further argument that f takes
(defun map (type f s &rest more)
  (let ((l (apply #'mapcar f (%as-list s) (mapcar #'%as-list more)))) (if type (coerce l type) nil)))

;;; Is something true of any element ? It stops at the first.
;;;
;;;     f        the function to ask
;;;     s        a sequence
;;;     more     other sequences, one for each further argument that f takes
;;;     Returns  what the function returned, or NIL
(defun some (f s &rest more)
  (if more (some #'identity (apply #'map 'list f s more)) (dolist (x (%as-list s) nil) (let ((v (funcall f x))) (when v (return v))))))

;;; Is something true of every element ? It stops at the first that it isn't true of.
;;;
;;;     f        the function to ask
;;;     s        a sequence
;;;     more     other sequences, one for each further argument that f takes
;;;     Returns  T or NIL. Common Lisp's returns the last value
(defun every (f s &rest more)
  (if more (every #'identity (apply #'map 'list f s more)) (dolist (x (%as-list s) t) (unless (funcall f x) (return nil)))))

;;; Is something true of no element ?
;;;
;;;     f  the function to ask
;;;     s  one sequence or more
(defun notany (f &rest s) (not (apply #'some f s)))

;;; Is there an element that something isn't true of ?
;;;
;;;     f  the function to ask
;;;     s  one sequence or more
(defun notevery (f &rest s) (not (apply #'every f s)))

;;; Put the same thing in every element.
;;;
;;;     v        a vector or string, which is changed
;;;     x        what to put
;;;     Returns  v
(defun fill (v x) (dotimes (i (length v) v) (%aset v i x)))

;;; Join sequences together.
;;;
;;;     type  what to return : list, vector or string
;;;     l     the sequences
(defun concatenate (type &rest l) (coerce (apply #'append (mapcar #'%as-list l)) type))

;;; Put a sequence in order, by merging, so equal things stay in the order that they were in.
;;;
;;;     s        a list, vector or string. Here it isn't changed, but in Common Lisp it may be spoiled
;;;     before   a function of two elements : does the first go before the second ?
;;;     key      what to compare, which is the elements themselves if not given
;;;     Returns  the sequence in order
(defun sort (s before &key (key #'identity))
  (labels ((merge-lists (a b)
             (let* ((head (list nil)) (end head))
               (%while (and a b)
                 (if (funcall before (funcall key (car b)) (funcall key (car a)))
                     (progn (rplacd end b) (setq end b) (setq b (cdr b)))
                     (progn (rplacd end a) (setq end a) (setq a (cdr a)))))
               (rplacd end (or a b))
               (cdr head)))
           (in-order (l n)                              ; the first n of l, which is cut up
             (if (= n 1) (progn (rplacd l nil) l)
                 (let* ((half (ash n -1)) (other (nthcdr half l)))
                   (setq other (in-order other (- n half)))
                   (merge-lists (in-order l half) other)))))
    (let ((l (copy-list (%as-list s)))) (if l (%as-type-of (in-order l (length l)) s) s))))

;;; The same as sort, which is stable here.
;;;
;;;     s       a list, vector or string
;;;     before  does the first go before the second ?
;;;     key     what to compare, which is the elements themselves if not given
(defun stable-sort (s before &key (key #'identity)) (sort s before :key key))

;;; Are they the same shape, and equal but for capitals ? 1 and 1.0 are, and it looks inside vectors.
;;;
;;;     a  anything
;;;     b  anything
(defun equalp (a b)
  (cond ((and (consp a) (consp b)) (and (equalp (car a) (car b)) (equalp (cdr a) (cdr b))))
        ((and (numberp a) (numberp b)) (= a b))
        ((and (stringp a) (stringp b)) (string-equal a b))
        ((and (characterp a) (characterp b)) (char-equal a b))
        ((and (vectorp a) (vectorp b)) (and (= (length a) (length b)) (dotimes (i (length a) t) (unless (equalp (aref a i) (aref b i)) (return nil)))))
        (t (eql a b))))

;;; Characters and strings

;;; Is it a capital letter ?
;;;
;;;     c  a character
(defun upper-case-p (c) (let ((n (char-code c))) (and (>= n 65) (<= n 90))))

;;; Is it a small letter ?
;;;
;;;     c  a character
(defun lower-case-p (c) (let ((n (char-code c))) (and (>= n 97) (<= n 122))))

;;; Is it a letter, from A to Z ?
;;;
;;;     c  a character
(defun alpha-char-p (c) (or (upper-case-p c) (lower-case-p c)))

;;; Is it a digit ?
;;;
;;;     c        a character
;;;     base     10 if not given. Letters are digits in the larger ones
;;;     Returns  what it is worth, or NIL
(defun digit-char-p (c &optional (base 10))
  (let* ((n (char-code (char-upcase c))) (d (cond ((and (>= n 48) (<= n 57)) (- n 48)) ((and (>= n 65) (<= n 90)) (- n 55)) (t 99))))
    (if (< d base) d nil)))

;;; Is it a letter or a decimal digit ?
;;;
;;;     c  a character
(defun alphanumericp (c) (or (alpha-char-p c) (if (digit-char-p c) t nil)))

;;; A letter as a capital. Anything else is as it was.
;;;
;;;     c  a character
(defun char-upcase (c) (if (lower-case-p c) (code-char (- (char-code c) 32)) c))

;;; A letter as a small one. Anything else is as it was.
;;;
;;;     c  a character
(defun char-downcase (c) (if (upper-case-p c) (code-char (+ (char-code c) 32)) c))

;;; Are characters all the same ?
;;;
;;;     a  a character
;;;     l  the others
(defun char= (a &rest l) (every (lambda (b) (eq a b)) l))

;;; Does one character come before another ? All the capitals come before the small letters.
;;;
;;;     a  a character
;;;     b  another
(defun char< (a b) (< (char-code a) (char-code b)))

;;; Are they the same but for capitals ?
;;;
;;;     a  a character
;;;     b  another
(defun char-equal (a b) (eq (char-upcase a) (char-upcase b)))

;;; Make something a string.
;;;
;;;     x  a string, a symbol, for its name, or a character
(defun string (x) (cond ((stringp x) x) ((symbolp x) (symbol-name x)) ((characterp x) (%string-of (list x))) (t (error "not a string" x))))

;;; A copy of a string in small letters.
;;;
;;;     s  a string, or a symbol, for its name
(defun string-downcase (s) (setq s (string s)) (let ((n (make-string (%size s)))) (dotimes (i (%size s) n) (%aset n i (char-downcase (aref s i))))))

;;; Are two strings the same but for capitals ?
;;;
;;;     a  a string
;;;     b  another
(defun string-equal (a b) (string= (string-upcase a) (string-upcase b)))

;;; Does one string come before another, in the order of the characters' codes ?
;;;
;;;     a        a string
;;;     b        another
;;;     Returns  the place where they differ, or NIL
(defun string< (a b)
  (let ((i 0) (n (min (%size a) (%size b))))
    (%while (and (< i n) (eq (%byte a i) (%byte b i))) (setq i (+ i 1)))
    (if (if (< i n) (< (%byte a i) (%byte b i)) (< (%size a) (%size b))) i nil)))

;;; Does one string come after another ?
;;;
;;;     a        a string
;;;     b        another
;;;     Returns  the place where they differ, or NIL
(defun string> (a b) (string< b a))

;;; Look for a string in another.
;;;
;;;     what     the string to look for
;;;     in       where to look
;;;     start    where to begin, 0 if not given
;;;     Returns  where it starts, or NIL
(defun search (what in &key (start 0))
  (let ((n (%size what)) (i start))
    (block nil
      (%while (<= (+ i n) (%size in))
        (let ((j 0)) (%while (and (< j n) (eq (%byte what j) (%byte in (+ i j)))) (setq j (+ j 1))) (when (eq j n) (return i)))
        (setq i (+ i 1)))
      nil)))

;;; Take characters off both ends of a string.
;;;
;;;     what  the characters that aren't wanted, a string or a list
;;;     s     the string, which isn't changed
(defun string-trim (what s)
  (let* ((l (%as-list what)) (from 0) (to (%size s)))
    (%while (and (< from to) (member (aref s from) l)) (incf from))
    (%while (and (< from to) (member (aref s (- to 1)) l)) (decf to))
    (%part s from to)))

;;; Read a whole number from a string. It is an error if there is anything else there but spaces round it.
;;;
;;;     s      the string
;;;     radix  the base, 10 if not given
(defun parse-integer (s &key (radix 10)) (or (%parse-integer (string-trim " " s) radix) (error "not a number :" s)))

;;; A string without some characters at its start.
;;;
;;;     what  those characters, as a string or a list
;;;     s     the string
(defun string-left-trim (what s)
  (let ((i 0)) (%while (and (< i (length s)) (find (char s i) what)) (setq i (+ i 1))) (subseq s i)))

;;; A string without some characters at its end.
;;;
;;;     what  those characters, as a string or a list
;;;     s     the string
(defun string-right-trim (what s)
  (let ((i (length s))) (%while (and (> i 0) (find (char s (- i 1)) what)) (setq i (- i 1))) (subseq s 0 i)))

;;; Read the first form in a string. It isn't run.
;;;
;;;     s          the string
;;;     eof-error  T for an error if there is nothing in it, which is usual
;;;     eof-value  what to return then if not
;;;     Returns    the form, and how far it got
(defun read-from-string (s &optional (eof-error t) eof-value)
  (let ((*text* s) (*at* 0)) (if (or eof-error (%skip)) (let ((x (%read))) (values x (min *at* (%size s)))) eof-value)))

;;; What prin1 would print, as a string.
;;;
;;;     x  anything
(defun prin1-to-string (x) (%shown x t))

;;; What princ would print, as a string.
;;;
;;;     x  anything
(defun princ-to-string (x) (%shown x nil))

;;; Print something as it would be typed, with quotes round strings.
;;;
;;;     x        anything
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  x
(defun prin1 (x &optional to) (%printing to (%write x t)) x)

;;; Collect what is printed, quickly. with-output-to-string is the one for everybody.
;;;
;;;     body     what prints
;;;     Returns  a string
(defmacro %collecting (&rest body)
  `(let ((*standard-output* nil)) ,@body (%string-of (mapcar #'code-char (nreverse *standard-output*)))))

;;; Places. These work out the parts of a place only once, unlike the ones the compiler began with.

;;; Change a place, working out the parts of it only once. incf and the rest come to this.
;;;
;;;     place     what setf can change
;;;     variable  a name for what is there now
;;;     value     a form for the new value, which can use the variable
(defmacro %change (place variable value)
  (if (atom place) `(let ((,variable ,place)) (setq ,place ,value))
      (if (and (macro-function (car place)) (not (get (car place) '%setf)))
          `(%change ,(macroexpand-1 place) ,variable ,value)
          (let ((names (mapcar (lambda (x) (gensym)) (cdr place))))
            `(let* (,@(mapcar #'list names (cdr place)) (,variable (,(car place) ,@names)))
               (setf (,(car place) ,@names) ,value))))))

;;; Add to a place.
;;;
;;;     place    what setf can change
;;;     by       how much, 1 if not given
;;;     Returns  the new value
(defmacro incf (place &optional (by 1)) (let ((v (gensym)) (n (gensym))) `(let ((,n ,by)) (%change ,place ,v (+ ,v ,n)))))

;;; Subtract from a place.
;;;
;;;     place    what setf can change
;;;     by       how much, 1 if not given
;;;     Returns  the new value
(defmacro decf (place &optional (by 1)) (let ((v (gensym)) (n (gensym))) `(let ((,n ,by)) (%change ,place ,v (- ,v ,n)))))

;;; Put something on the front of the list that is in a place.
;;;
;;;     x        the new first element
;;;     place    what setf can change
;;;     Returns  the new list
(defmacro push (x place) (let ((v (gensym)) (n (gensym))) `(let ((,n ,x)) (%change ,place ,v (cons ,n ,v)))))

;;; The same, if it isn't in the list already.
;;;
;;;     x        the thing
;;;     place    what setf can change
;;;     Returns  the list
(defmacro pushnew (x place) (let ((v (gensym)) (n (gensym))) `(let ((,n ,x)) (%change ,place ,v (adjoin ,n ,v)))))

;;; Take the first element off the list that is in a place.
;;;
;;;     place    what setf can change
;;;     Returns  the element
(defmacro pop (place)
  (let ((v (gensym)) (r (gensym))) `(let ((,r nil)) (%change ,place ,v (progn (setq ,r (car ,v)) (cdr ,v))) ,r)))

;;; Do several things, but return the value of the second.
;;;
;;;     a     what is done first
;;;     b     what is done next, and returned
;;;     body  what is done after it
(defmacro prog2 (a b &rest body) `(progn ,a (prog1 ,b ,@body)))

;;; Change several variables at once : every value is worked out before any is changed.
;;;
;;;     pairs    a variable, its value, another variable, and so on
;;;     Returns  NIL
(defmacro psetq (&rest pairs)
  (let ((names nil) (sets nil))
    (%while pairs
      (let ((g (gensym))) (setq names (cons (list g (cadr pairs)) names)) (setq sets (cons `(setq ,(car pairs) ,g) sets)))
      (setq pairs (cddr pairs)))
    `(let ,(nreverse names) ,@(nreverse sets) nil)))

;;; A loop with variables that change together each time.
;;;
;;;     variables  each is (name first-value next-value), or without the last if it doesn't change
;;;     test       when to stop
;;;     results    what is done at the end, the last of which is the value
;;;     body       what to repeat
(defmacro do (variables (test &rest results) &rest body)
  `(block nil
     (let ,(mapcar (lambda (v) (if (consp v) (list (car v) (cadr v)) v)) variables)
       (%while (not ,test)
         (tagbody ,@body)
         (psetq ,@(mapcan (lambda (v) (if (and (consp v) (cddr v)) (list (car v) (caddr v)) nil)) variables)))
       ,@results)))

;;; All the values of a form, in a list.
;;;
;;;     form  the form
(defmacro multiple-value-list (form) `(multiple-value-call #'list ,form))

;;; Put a form's values in variables.
;;;
;;;     names    the variables
;;;     form     the form
;;;     Returns  the first value
(defmacro multiple-value-setq (names form)
  (let ((g (mapcar (lambda (n) (gensym)) names)))
    `(multiple-value-bind ,g ,form ,@(mapcar (lambda (n v) `(setq ,n ,v)) names g) ,(car g))))

;;; Return the elements of a list as several values, up to four.
;;;
;;;     l  the list
(defun values-list (l) (apply #'values l))

;;; Choose by what type something is.
;;;
;;;     x        the thing
;;;     clauses  each is (type form ...), and T as the type is for anything else
;;;     Returns  the value of the clause's last form, or NIL if none matches
(defmacro typecase (x &rest clauses)
  (let ((v (gensym)))
    `(let ((,v ,x))
       (cond ,@(mapcar (lambda (c) `(,(if (member (car c) '(t otherwise)) t `(typep ,v ',(car c))) ,@(cdr c))) clauses)))))

;;; Give an error if something isn't true.
;;;
;;;     test     what should be
;;;     ignored  Common Lisp's places and message
(defmacro assert (test &rest ignored) `(unless ,test (error "it isn't so :" ',test)))

;;; The entries of a hash table, for the system's own macros.
;;;
;;;     h  the table
(defmacro maphash-entries (h) `(%entries ,h))

;;; Every entry of a hash table, in a new list, so the table can be changed while they are used.
;;;
;;;     h        the table
;;;     Returns  a list of (key . value), in no order
(defun %entries (h) (let ((v (%slot h 3)) (r nil)) (dotimes (i (%size v) r) (dolist (e (%slot v i)) (push e r)))))

;;; Call a function with everything in a hash table, in no order.
;;;
;;;     f        a function of a key and its value
;;;     h        the table
;;;     Returns  NIL
(defun maphash (f h) (dolist (e (%entries h) nil) (funcall f (car e) (cdr e))))

;;; Take something out of a hash table.
;;;
;;;     k        its key
;;;     h        the table
;;;     Returns  T if it was there
(defun remhash (k h)
  (let* ((held (%hold 1)) (e (%find-entry k h)))
    (prog1
      (if (null e) nil
        (let* ((v (%slot h 3)) (b (%bucket (%hash k h) v)))
          (%set-slot v b (remove-if (lambda (x) (eq x e)) (%slot v b))) (%set-slot h 2 (- (%slot h 2) 1)) t))
      (%hold held))))

;;; Empty a hash table.
;;;
;;;     h        the table
;;;     Returns  the table
(defun clrhash (h) (%set-slot h 3 (make-array 16)) (%set-slot h 2 0) h)

;;; loop, the parts that are used : for/as in, on, across, from, =, being the hash-keys of ; repeat, while, until,
;;; when, unless, if ; do, collect, append, sum, count, maximize, minimize, return, always, thereis ; with, finally

;;; Is it one of loop's words ? They are compared by name, so they can be from any package.
;;;
;;;     x      anything
;;;     names  strings, in capitals
(defun %is-word (x &rest names) (and (symbolp x) x (member (symbol-name x) names :test #'equal)))

;;; Repeat, in something like English : (loop for i from 1 to 10 when (oddp i) collect i). With only forms it
;;; repeats them until return.
;;;
;;;     l        the clauses. compatibility.md lists them
;;;     Returns  what collect, sum and the others gathered, or NIL
(defmacro loop (&rest l)
  (if (every #'consp l) `(block nil (%while t ,@l)) (%expand-loop l)))

;;; Make loop's words into a form. It fills five lists as it goes along : the variables, what is tested and set at
;;; the top, the body, what is stepped at the bottom, and what is done at the end. Inside it, value takes the next
;;; form, clause one thing to do, iterate what follows "for x", and %bind and %set-pattern do the variables of a
;;; pattern.
;;;
;;;     l        the clauses
;;;     Returns  the form
(defun %expand-loop (l)
  (let ((before nil) (tests nil) (body nil) (steps nil) (after nil) (result nil) (r (gensym)) (uses nil))
    (labels ((value () (pop l))
             (use (start) (unless uses (setq uses (list start))) nil)
             (clause ()                                 ; one thing to do, as a form
               (let ((w (pop l)))
                 (cond ((%is-word w "DO" "DOING") (let ((f nil)) (%while (consp (car l)) (push (pop l) f)) `(progn ,@(nreverse f))))
                       ((%is-word w "COLLECT" "COLLECTING") (use nil) (setq result `(nreverse ,r)) `(setq ,r (cons ,(value) ,r)))
                       ((%is-word w "APPEND" "NCONC" "APPENDING") (use nil) (setq result `(nreverse ,r)) `(setq ,r (append (reverse ,(value)) ,r)))
                       ((%is-word w "SUM" "SUMMING") (use 0) (setq result r) `(setq ,r (+ ,r ,(value))))
                       ((%is-word w "COUNT" "COUNTING") (use 0) (setq result r) `(if ,(value) (setq ,r (+ ,r 1))))
                       ((%is-word w "MAXIMIZE") (use nil) (setq result r) (let ((g (gensym))) `(let ((,g ,(value))) (if (or (null ,r) (> ,g ,r)) (setq ,r ,g)))))
                       ((%is-word w "MINIMIZE") (use nil) (setq result r) (let ((g (gensym))) `(let ((,g ,(value))) (if (or (null ,r) (< ,g ,r)) (setq ,r ,g)))))
                       ((%is-word w "RETURN") `(return ,(value)))
                       ((%is-word w "ALWAYS") (setq result t) `(unless ,(value) (return nil)))
                       ((%is-word w "THEREIS") (let ((g (gensym))) `(let ((,g ,(value))) (when ,g (return ,g)))))
                       ((%is-word w "WHILE") `(unless ,(value) (go end)))
                       ((%is-word w "UNTIL") `(when ,(value) (go end)))
                       ((%is-word w "WHEN" "IF" "UNLESS")
                        (let* ((test (value)) (yes (list (clause))) (no nil))
                          (%while (%is-word (car l) "AND") (pop l) (push (clause) yes))
                          (when (%is-word (car l) "ELSE") (pop l) (setq no (clause)))
                          (if (%is-word w "UNLESS") `(if ,test ,no (progn ,@(nreverse yes))) `(if ,test (progn ,@(nreverse yes)) ,no))))
                       (t (error "loop doesn't know" w)))))
             (iterate (v)
               (let ((w (pop l)))
                 (cond ((%is-word w "IN" "ON")
                        (let ((g (gensym)) (x (value)) (by '#'cdr))
                          (when (%is-word (car l) "BY") (pop l) (setq by (value)))
                          (push (list g x) before) (%bind v)
                          (push `(when (null ,g) (go end)) tests)
                          (push (%set-pattern v (if (%is-word w "IN") `(car ,g) g)) tests)
                          (push `(setq ,g (funcall ,by ,g)) steps)))
                       ((%is-word w "ACROSS")
                        (let ((g (gensym)) (i (gensym)))
                          (push (list g (value)) before) (push (list i 0) before) (push v before)
                          (push `(when (>= ,i (length ,g)) (go end)) tests) (push `(setq ,v (aref ,g ,i)) tests)
                          (push `(setq ,i (+ ,i 1)) steps)))
                       ((%is-word w "=")
                        (let ((first (value)) (g (gensym)))
                          (%bind v)
                          (if (%is-word (car l) "THEN")
                              (progn (pop l) (push (list g t) before)
                                     (push `(if ,g (progn ,(%set-pattern v first) (setq ,g nil)) ,(%set-pattern v (value))) tests))
                              (push (%set-pattern v first) tests))))
                       ((%is-word w "BEING")
                        (%while (not (%is-word (car l) "HASH-KEYS" "HASH-KEY" "HASH-VALUES" "HASH-VALUE")) (pop l))
                        (let ((get (if (%is-word (pop l) "HASH-KEYS" "HASH-KEY") 'car 'cdr)) (g (gensym)))
                          (pop l) (push (list g `(%entries ,(value))) before) (push v before)
                          (push `(when (null ,g) (go end)) tests) (push `(setq ,v (,get (car ,g))) tests) (push `(setq ,g (cdr ,g)) steps)))
                       (t (push w l)
                          (let ((from 0) (to nil) (by 1) (stop '>) (sign '+))
                            (%while (%is-word (car l) "FROM" "DOWNFROM" "TO" "UPTO" "BELOW" "DOWNTO" "ABOVE" "BY")
                              (let ((k (pop l)) (x (value)))
                                (cond ((%is-word k "FROM") (setq from x))
                                      ((%is-word k "DOWNFROM") (setq from x) (setq sign '-))
                                      ((%is-word k "BY") (setq by x))
                                      (t (setq to x)
                                         (cond ((%is-word k "BELOW") (setq stop '>=)) ((%is-word k "DOWNTO") (setq stop '<) (setq sign '-))
                                               ((%is-word k "ABOVE") (setq stop '<=) (setq sign '-)))))))
                            (when (and to (eq sign '-) (eq stop '>)) (setq stop '<))
                            (push (list v from) before)
                            (when to (let ((g (gensym))) (push (list g to) before) (push `(when (,stop ,v ,g) (go end)) tests)))
                            (push `(setq ,v (,sign ,v ,by)) steps))))))
             (%bind (v) (if (consp v) (progn (%bind (car v)) (%bind (cdr v))) (if v (push v before) nil)))
             (%set-pattern (v x)
               (if (atom v) (if v `(setq ,v ,x) nil)
                   (let ((g (gensym))) `(let ((,g ,x)) ,(%set-pattern (car v) `(car ,g)) ,(%set-pattern (cdr v) `(cdr ,g)))))))
      (%while l
        (cond ((%is-word (car l) "FOR" "AS") (pop l) (iterate (pop l)))
              ((%is-word (car l) "WITH") (pop l) (let ((v (pop l))) (push (if (%is-word (car l) "=") (progn (pop l) (list v (pop l))) v) before)))
              ((%is-word (car l) "REPEAT") (pop l) (let ((g (gensym))) (push (list g (value)) before) (push `(when (<= ,g 0) (go end)) tests) (push `(setq ,g (- ,g 1)) steps)))
              ((%is-word (car l) "FINALLY") (pop l) (when (%is-word (car l) "DO") (pop l)) (%while (consp (car l)) (push (pop l) after)))
              (t (push (clause) body))))
      `(block nil
         (let* (,@(nreverse before) (,r ,(car uses)))
           (tagbody again ,@(nreverse tests) ,@(nreverse body) ,@(nreverse steps) (go again) end)
           ,@(nreverse after)
           ,result)))))

;;; format : ~a ~s ~d ~x ~b ~o ~c ~% ~& ~~ ~f, with a width and a padding character, ~{ ~}, ~[ ~; ~], ~^ and ~p

;;; Is what is printed next going to be at the start of a line ?
(defun %at-start ()
  (let ((to *standard-output*)) (cond ((eq to t) nil) ((listp to) (or (null to) (eq (car to) 10))) (t (%slot to 8)))))

;;; Start a new line, unless this is the start of one.
;;;
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  T if it did
(defun fresh-line (&optional to) (%printing to (if (%at-start) nil (progn (%write-code 10) t))))

;;; Print text, with things filled in : ~a for people, ~s as typed, ~d a number, ~x ~b ~o in other bases, ~5,2f
;;; with a point, ~c a character, ~% a new line, ~{ ~} for each of a list, ~[ ~; ~] to choose, and ~p for a plural
;;; s.
;;;
;;;     to         T for *standard-output*, or a stream, or NIL to return a string
;;;     text       the text
;;;     arguments  what to fill in
;;;     Returns    NIL, or the string
(defun format (to text &rest arguments)
  (cond ((null to) (%collecting (%format text arguments)))
        ((eq to t) (%format text arguments) nil)
        (t (%printing to (%format text arguments)) nil)))

;;; A whole number as text.
;;;
;;;     n        the number
;;;     base     2 to 36
;;;     Returns  a string
(defun %in-base (n base)
  (if (< n 0) (%concatenate "-" (%in-base (- n) base))
      (let ((d nil)) (%while (or (> n 0) (null d)) (push (char "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" (rem n base)) d) (setq n (truncate n base))) (%string-of d))))

;;; Print a string, with something to make it a width.
;;;
;;;     s      the string
;;;     width  how wide, or NIL
;;;     pad    the character to use
;;;     left   T if the padding goes before the string
(defun %pad (s width pad left)
  (let ((n (- (or width 0) (%size s))))
    (when left (dotimes (i n) (%write-code (char-code pad))))
    (%write-string s)
    (unless left (dotimes (i n) (%write-code (char-code pad))))))

;;; Find the end of something that format repeats or chooses from.
;;;
;;;     text     format's text
;;;     i        where its inside starts
;;;     open     the character of the ~ that begins one, as they can be inside each other
;;;     close    the character of the ~ that ends one
;;;     Returns  where the ~ of the end is
(defun %matching (text i open close)
  (let ((depth 1))
    (%while (> depth 0)
      (unless (< (+ i 1) (%size text)) (error "format : there is no ~" close))
      (when (eq (aref text i) #\~)
        (setq i (+ i 1))
        (cond ((eq (aref text i) open) (incf depth)) ((eq (aref text i) close) (decf depth))))
      (setq i (+ i 1)))
    (- i 2)))

;;; Split text at each ~; that isn't inside something else.
;;;
;;;     text     what is between ~[ and ~]
;;;     Returns  a list of strings
(defun %split-clauses (text)
  (let ((parts nil) (from 0) (i 0) (depth 0))
    (%while (< (+ i 1) (%size text))
      (when (eq (aref text i) #\~)
        (let ((c (aref text (+ i 1))))
          (cond ((member c '(#\[ #\{)) (incf depth)) ((member c '(#\] #\})) (decf depth))
                ((and (eq c #\;) (= depth 0)) (push (%part text from i) parts) (setq from (+ i 2))))
          (setq i (+ i 1))))
      (setq i (+ i 1)))
    (nreverse (cons (%part text from (%size text)) parts))))

;;; What format does, once it is known where the text goes. Inside it, next takes an argument, and whole prints
;;; one as a whole number.
;;;
;;;     text       the text
;;;     arguments  what to fill in
;;;     Returns    the arguments that are left, or ENDED if ~^ stopped it
(defun %format (text arguments)
  (let ((i 0) (n (%size text)) (last nil))
    (block nil
      (%while (< i n)
        (let ((c (aref text i)))
          (setq i (+ i 1))
          (if (not (eq c #\~)) (%write-code (char-code c))
              (let ((numbers nil) (at nil) (colon nil) (more t))
                (%while more
                  (setq c (aref text i)) (setq i (+ i 1))
                  (cond ((or (digit-char-p c) (eq c #\-))
                         (let ((from (- i 1))) (%while (digit-char-p (aref text i)) (setq i (+ i 1))) (push (%parse-integer (%part text from i) 10) numbers))
                         (when (eq (aref text i) #\,) (setq i (+ i 1))))
                        ((eq c #\,) (push nil numbers))
                        ((eq c #\') (push (aref text i) numbers) (setq i (+ i 1)) (when (eq (aref text i) #\,) (setq i (+ i 1))))
                        ((eq c #\@) (setq at t)) ((eq c #\:) (setq colon t))
                        (t (setq more nil))))
                (setq numbers (nreverse numbers))
                (let ((width (car numbers)) (pad (or (cadr numbers) #\Space)))
                  (labels ((next () (unless arguments (error "format needs more arguments :" text)) (setq last (pop arguments)))
                           (whole (base) (let ((x (next))) (%pad (if (integerp x) (%in-base x base) (%shown x nil)) width pad t))))
                    (case (char-downcase c)
                      (#\a (%pad (%shown (next) nil) width #\Space at))
                      (#\s (%pad (%shown (next) t) width #\Space at))
                      (#\d (whole 10)) (#\x (whole 16)) (#\b (whole 2)) (#\o (whole 8))
                      (#\f (%pad (%fixed (next) (cadr numbers)) width #\Space t))
                      (#\c (%write (next) at))
                      (#\% (dotimes (k (or width 1)) (%write-code 10)))
                      (#\& (fresh-line) (dotimes (k (- (or width 1) 1)) (%write-code 10)))
                      (#\~ (%write-code 126))
                      (#\p (unless (eql (if colon last (next)) 1) (%write-code 115)))
                      (#\Newline (%while (and (< i n) (eq (aref text i) #\Space)) (setq i (+ i 1))))
                      (#\^ (unless arguments (return 'ended)))
                      (#\{ (let* ((end (%matching text i #\{ #\})) (inside (%part text i end)) (l (if at arguments (next))))
                             (setq i (+ end 2))
                             (%while (consp l) (setq l (if colon (progn (%format inside (car l)) (cdr l)) (%format inside l))))
                             (when at (setq arguments nil))))
                      (#\[ (let* ((end (%matching text i #\[ #\])) (parts (%split-clauses (%part text i end))) (x (next)))
                             (setq i (+ end 2))
                             (let ((part (cond (at (if x (progn (push x arguments) (car parts)) nil)) (colon (if x (cadr parts) (car parts))) (t (nth x parts)))))
                               (when part (setq arguments (%format part arguments))))))
                      (t (error "format doesn't know" c)))))))))
      arguments)))

;;; A number with a point, as text. It is rounded.
;;;
;;;     x        the number
;;;     places   how many digits after the point, 2 if NIL
;;;     Returns  a string
(defun %fixed (x places)
  (let* ((p (or places 2)) (scale (expt 10 p)) (minus (< x 0))
         (n (if (integerp x) (* (abs x) scale) (%float-integer (+ (* (abs x) scale) 0.5)))))
    (%concatenate (if minus "-" "") (truncate n scale) (if (> p 0) "." "")
                  (if (> p 0) (let ((s (%in-base (rem n scale) 10))) (%while (< (%size s) p) (setq s (%concatenate "0" s))) s) ""))))

;;; An error's message can have ~a and the rest in it. If it hasn't, what it is about comes after it.
(setq *report-with*
      (lambda (message things)
        (if (find (code-char 126) message)
            (apply #'format nil message things)
            (apply #'%concatenate message (mapcan (lambda (x) (list " " (%shown x t))) things)))))

;;; What most books use from their first chapters on

;;; Print a string as it is.
;;;
;;;     s        the string
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     start    the first character to print
;;;     end      the first not to, if that isn't its end
;;;     Returns  the string
(defun write-string (s &optional to &key (start 0) end)
  (%printing to (%write-string (if (or end (/= start 0)) (subseq s start end) s)))
  s)

;;; Print a string, and then start a new line.
;;;
;;;     s        the string
;;;     to       a stream, if it isn't to go to *standard-output*
;;;     Returns  the string
(defun write-line (s &optional to) (%printing to (%write-string s) (%write-code 10)) s)

;;; How long a list is.
;;;
;;;     l  the list
(defun list-length (l) (length l))

;;; What type something is.
;;;
;;;     x        anything
;;;     Returns  a symbol, which is its name for a structure
(defun type-of (x)
  (cond ((null x) 'null) ((consp x) 'cons) ((keywordp x) 'keyword) ((symbolp x) 'symbol) ((integerp x) 'integer)
        ((floatp x) 'float) ((stringp x) 'string) ((characterp x) 'character) ((functionp x) 'function)
        ((vectorp x) 'vector) ((%structurep x) (%slot x 0)) (t t)))

;;; Common Lisp's advice to its compiler. It is ignored.
;;;
;;;     what  the advice
(defmacro declaim (&rest what) nil)
