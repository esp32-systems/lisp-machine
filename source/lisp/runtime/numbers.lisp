;;; *******************************************************************************************
;;;
;;;     Name :      numbers.lisp
;;;     Purpose :   The functions that the compiler does itself, as functions, and all the arithmetic it doesn't.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; Each of these is compiled as what it says, not as a call of itself

;;; The first half of a cons, which is the first element of a list.
;;;
;;;     x  a cons, or NIL, whose car is NIL
(defun car (x) (car x))

;;; The second half of a cons, which is the rest of a list.
;;;
;;;     x  a cons, or NIL, whose cdr is NIL
(defun cdr (x) (cdr x))

;;; Make a cons. If b is a list, it is that list with a in front.
;;;
;;;     a  its car
;;;     b  its cdr
(defun cons (a b) (cons a b))

;;; Change the car of a cons.
;;;
;;;     c        the cons. It can't be NIL
;;;     v        the new car
;;;     Returns  the cons
(defun rplaca (c v) (rplaca c v))

;;; Change the cdr of a cons.
;;;
;;;     c        the cons. It can't be NIL
;;;     v        the new cdr
;;;     Returns  the cons
(defun rplacd (c v) (rplacd c v))

;;; Are they the very same object ? Use it for symbols, and eql for numbers.
;;;
;;;     a  anything
;;;     b  anything
(defun eq (a b) (eq a b))

;;; Is it a cons ? NIL isn't.
;;;
;;;     x  anything
(defun consp (x) (consp x))

;;; Is it a character ?
;;;
;;;     x  anything
(defun characterp (x) (characterp x))

;;; Call a function that is a value.
;;;
;;;     f          the function, or a symbol that has one
;;;     arguments  what to give it
;;;     Returns    whatever it returns
(defun funcall (f &rest arguments) (%apply f arguments))

;;; Call a function with its arguments in a list.
;;;
;;;     f          the function, or a symbol that has one
;;;     arguments  any arguments that come first, and last the list of the others
;;;     Returns    whatever it returns
(defun apply (f &rest arguments) (%apply f (%spread arguments)))

;;; Make apply's arguments into one list.
;;;
;;;     l  the arguments, the last of which is a list
(defun %spread (l) (if (cdr l) (cons (car l) (%spread (cdr l))) (car l)))

;;; Make a list.
;;;
;;;     l  its elements
(defun list (&rest l) l)

;;; Return several values, up to four, or none.
;;;
;;;     l  the values
(defun values (&rest l) (%apply (lambda (&optional (a nil given) b c d)
                                  (cond ((cdddr l) (values a b c d)) ((cddr l) (values a b c)) ((cdr l) (values a b))
                                        (given (values a)) (t (values)))) l))

;;; Leave everything up to the catch with the same tag.
;;;
;;;     tag    what catch was given. It is compared with eq
;;;     value  what the catch is to return
(defun throw (tag value) (%throw tag value))

;;; Types

;;; Is it an object with a header, of one type ?
;;;
;;;     x     anything
;;;     type  the type's number, as design.md has them
(defun %is-type (x type) (and (%objectp x) (eq (%type x) type)))

;;; Is it a symbol ? NIL is one.
;;;
;;;     x  anything
(defun symbolp (x) (or (null x) (%is-type x 0)))

;;; Is it a function ? A symbol that has one isn't.
;;;
;;;     x  anything
(defun functionp (x) (%is-type x 1))

;;; Is it a vector ? Here a string isn't, as it is in Common Lisp.
;;;
;;;     x  anything
(defun vectorp (x) (%is-type x 2))

;;; Is it a string ?
;;;
;;;     x  anything
(defun stringp (x) (%is-type x 3))

;;; Is it an array of bytes ?
;;;
;;;     x  anything
(defun %bytesp (x) (%is-type x 4))

;;; Is it a whole number, of any size ?
;;;
;;;     x  anything
(defun integerp (x) (or (%fixnump x) (%is-type x 6)))

;;; Is it a number with a point ?
;;;
;;;     x  anything
(defun floatp (x) (%is-type x 7))

;;; Is it a structure, of any type ? Hash tables are too.
;;;
;;;     x  anything
(defun %structurep (x) (%is-type x 8))

;;; Is it a hash table ?
;;;
;;;     x  anything
(defun hash-table-p (x) (and (%structurep x) (eq (%slot x 0) 'hash-table)))

;;; The kernel does what the compiler's own arithmetic can't. The numbers are in kernel.c

;;; Add, for when compiled code finds that it can't : they aren't both fixnums, or the answer isn't one.
;;;
;;;     a  a number
;;;     b  another
(defun %add (a b) (%service 4 0 a b))

;;; Subtract, for when compiled code can't.
;;;
;;;     a  a number
;;;     b  what to take from it
(defun %subtract (a b) (%service 4 1 a b))

;;; Multiply, for when compiled code can't.
;;;
;;;     a  a number
;;;     b  another
(defun %multiply (a b) (%service 4 2 a b))

;;; And, for when compiled code can't.
;;;
;;;     a  a whole number
;;;     b  another
(defun %logand (a b) (%service 4 5 a b))

;;; Or, for when compiled code can't.
;;;
;;;     a  a whole number
;;;     b  another
(defun %logior (a b) (%service 4 6 a b))

;;; Exclusive or, for when compiled code can't.
;;;
;;;     a  a whole number
;;;     b  another
(defun %logxor (a b) (%service 4 7 a b))

;;; What = does when they aren't both fixnums. The kernel's comparison is -1, 0 or 1.
;;;
;;;     a  a number
;;;     b  another
(defun %same-number (a b) (eq (%service 4 9 a b) 0))

;;; What /= does when they aren't both fixnums.
;;;
;;;     a  a number
;;;     b  another
(defun %different-number (a b) (not (eq (%service 4 9 a b) 0)))

;;; What < does when they aren't both fixnums.
;;;
;;;     a  a number
;;;     b  another
(defun %less (a b) (eq (%service 4 9 a b) -1))

;;; What > does when they aren't both fixnums.
;;;
;;;     a  a number
;;;     b  another
(defun %greater (a b) (eq (%service 4 9 a b) 1))

;;; What <= does when they aren't both fixnums.
;;;
;;;     a  a number
;;;     b  another
(defun %not-greater (a b) (not (eq (%service 4 9 a b) 1)))

;;; What >= does when they aren't both fixnums.
;;;
;;;     a  a number
;;;     b  another
(defun %not-less (a b) (not (eq (%service 4 9 a b) -1)))

;;; Shift a whole number. Nothing is lost to the left.
;;;
;;;     n   the number
;;;     by  how many bits to the left, or to the right if it is negative
(defun ash (n by) (%service 4 8 n by))

;;; How many bits a whole number needs, without its sign.
;;;
;;;     n  the number
(defun integer-length (n) (%service 4 10 n 0))

;;; Every bit the other way.
;;;
;;;     n  a whole number
(defun lognot (n) (- -1 n))

;;; Add. (+) is 0.
;;;
;;;     l  numbers. If any is a float, so is the answer
(defun + (&rest l) (let ((r 0)) (dolist (n l r) (setq r (+ r n)))))

;;; Multiply. (*) is 1.
;;;
;;;     l  numbers. If any is a float, so is the answer
(defun * (&rest l) (let ((r 1)) (dolist (n l r) (setq r (* r n)))))

;;; The bits that are 1 in all of them.
;;;
;;;     l  whole numbers. With none it is -1
(defun logand (&rest l) (let ((r -1)) (dolist (n l r) (setq r (logand r n)))))

;;; The bits that are 1 in any of them.
;;;
;;;     l  whole numbers. With none it is 0
(defun logior (&rest l) (let ((r 0)) (dolist (n l r) (setq r (logior r n)))))

;;; The bits that are 1 in an odd number of them.
;;;
;;;     l  whole numbers. With none it is 0
(defun logxor (&rest l) (let ((r 0)) (dolist (n l r) (setq r (logxor r n)))))

;;; Subtract, or with one number change its sign.
;;;
;;;     a  a number
;;;     l  what to take from it
(defun - (a &rest l) (if l (dolist (n l a) (setq a (- a n))) (- 0 a)))

;;; Make a comparison of any number of numbers from the compiler's own, which has two : each has to be so of the
;;; next.
;;;
;;;     name  the comparison
(defmacro %define-comparison (name)
  `(defun ,name (a &rest l) (dolist (b l t) (unless (,name a b) (return nil)) (setq a b))))

;;; Are they all equal ? 1 and 1.0 are.
(%define-comparison =)

;;; Is each less than the next ?
(%define-comparison <)

;;; Is each greater than the next ?
(%define-comparison >)

;;; Is each no greater than the next ?
(%define-comparison <=)

;;; Is each no less than the next ?
(%define-comparison >=)

;;; Divide. There are no fractions, so if two whole numbers don't go exactly the answer is a float.
;;;
;;;     a  the number to divide, or if it is the only one, 1 is divided by it
;;;     b  what to divide it by. 0 is an error
(defun / (a &optional (b nil given))
  (cond ((not given) (/ 1 a))
        ((and (integerp a) (integerp b) (not (= (rem a b) 0))) (%service 4 3 (%service 4 0 a 0.0) b))
        (t (%service 4 3 a b))))

;;; What is left over from truncate, which has the sign of a.
;;;
;;;     a  a number
;;;     b  what to divide it by
(defun rem (a b) (if (or (floatp a) (floatp b)) (- a (* b (truncate a b))) (%service 4 4 a b)))

;;; Divide, and drop the fraction, so that it rounds towards 0.
;;;
;;;     a        a number
;;;     b        what to divide it by, 1 if not given
;;;     Returns  how many times it goes, and what is left over
(defun truncate (a &optional (b 1))
  (if (or (floatp a) (floatp b))
      (let* ((f (%service 4 3 (%service 4 0 a 0.0) b)) (q (if (< f 0) (- 0 (%float-integer (- 0 f))) (%float-integer f))))
        (values q (- a (* q b))))
      (values (%service 4 3 a b) (%service 4 4 a b))))

;;; What is left over from floor, which has the sign of b.
;;;
;;;     a  a number
;;;     b  what to divide it by
(defun mod (a b) (let ((r (rem a b))) (if (or (= r 0) (eq (< r 0) (< b 0))) r (+ r b))))

;;; Divide, and round down.
;;;
;;;     a        a number
;;;     b        what to divide it by, 1 if not given
;;;     Returns  how many times it goes, and what is left over
(defun floor (a &optional (b 1))
  (if (or (floatp a) (floatp b))
      (multiple-value-bind (q r) (truncate a b)
        (if (or (= r 0) (eq (< r 0) (< b 0))) (values q r) (values (- q 1) (+ r b))))
      (let ((m (mod a b))) (values (%service 4 3 (- a m) b) m))))

;;; Sameness

;;; Are they the same object, or the same number of the same type ? 1 and 1.0 aren't. This is what most functions
;;; compare with.
;;;
;;;     a  anything
;;;     b  anything
(defun eql (a b)
  (or (eq a b)
      (and (%objectp a) (%objectp b) (eq (%type a) (%type b))
           (cond ((eq (%type a) 6) (= a b))
                 ((eq (%type a) 7) (= (%float-bits a) (%float-bits b)))
                 (t nil)))))

;;; A float as the 32 bits that it is held in.
;;;
;;;     f        the float
;;;     Returns  a whole number that isn't negative
(defun %float-bits (f)
  (+ (%byte f 0) (* 256 (%byte f 1)) (* 65536 (%byte f 2)) (* 16777216 (%byte f 3))))

;;; Do they look the same ? Lists are compared element by element, and strings by their characters.
;;;
;;;     a  anything
;;;     b  anything
(defun equal (a b)
  (block nil
    (%while (and (consp a) (consp b))
      (unless (equal (car a) (car b)) (return nil))
      (setq a (cdr a)) (setq b (cdr b)))
    (or (eql a b) (and (stringp a) (stringp b) (string= a b)))))
