;;; *******************************************************************************************
;;;
;;;     Name :      numbers.lisp
;;;     Purpose :   The functions that the compiler does itself, as functions, and all the arithmetic it doesn't.
;;;     Date :      27th December 2026
;;;     Author :    Paul Robson (paul@robsons.org.uk) and claude.ai
;;;
;;; *******************************************************************************************

;;; Each of these is compiled as what it says, not as a call of itself

(defun car (x) (car x))
(defun cdr (x) (cdr x))
(defun cons (a b) (cons a b))
(defun rplaca (c v) (rplaca c v))
(defun rplacd (c v) (rplacd c v))
(defun eq (a b) (eq a b))
(defun consp (x) (consp x))
(defun characterp (x) (characterp x))
(defun funcall (f &rest arguments) (%apply f arguments))
(defun apply (f &rest arguments) (%apply f (%spread arguments)))
(defun %spread (l) (if (cdr l) (cons (car l) (%spread (cdr l))) (car l)))
(defun list (&rest l) l)
(defun values (&rest l) (%apply (lambda (&optional (a nil given) b c d)
                                  (cond ((cdddr l) (values a b c d)) ((cddr l) (values a b c)) ((cdr l) (values a b))
                                        (given (values a)) (t (values)))) l))
(defun throw (tag value) (%throw tag value))

;;; Types

(defun %is-type (x type) (and (%objectp x) (eq (%type x) type)))
(defun symbolp (x) (or (null x) (%is-type x 0)))
(defun functionp (x) (%is-type x 1))
(defun vectorp (x) (%is-type x 2))
(defun stringp (x) (%is-type x 3))
(defun %bytesp (x) (%is-type x 4))
(defun integerp (x) (or (%fixnump x) (%is-type x 6)))
(defun floatp (x) (%is-type x 7))
(defun %structurep (x) (%is-type x 8))
(defun hash-table-p (x) (and (%structurep x) (eq (%slot x 0) 'hash-table)))

;;; The kernel does what the compiler's own arithmetic can't. The numbers are in kernel.c

(defun %add (a b) (%service 4 0 a b))
(defun %subtract (a b) (%service 4 1 a b))
(defun %multiply (a b) (%service 4 2 a b))
(defun %logand (a b) (%service 4 5 a b))
(defun %logior (a b) (%service 4 6 a b))
(defun %logxor (a b) (%service 4 7 a b))
(defun %same-number (a b) (eq (%service 4 9 a b) 0))
(defun %different-number (a b) (not (eq (%service 4 9 a b) 0)))
(defun %less (a b) (eq (%service 4 9 a b) -1))
(defun %greater (a b) (eq (%service 4 9 a b) 1))
(defun %not-greater (a b) (not (eq (%service 4 9 a b) 1)))
(defun %not-less (a b) (not (eq (%service 4 9 a b) -1)))
(defun ash (n by) (%service 4 8 n by))
(defun integer-length (n) (%service 4 10 n 0))
(defun lognot (n) (- -1 n))

(defun + (&rest l) (let ((r 0)) (dolist (n l r) (setq r (+ r n)))))
(defun * (&rest l) (let ((r 1)) (dolist (n l r) (setq r (* r n)))))
(defun logand (&rest l) (let ((r -1)) (dolist (n l r) (setq r (logand r n)))))
(defun logior (&rest l) (let ((r 0)) (dolist (n l r) (setq r (logior r n)))))
(defun logxor (&rest l) (let ((r 0)) (dolist (n l r) (setq r (logxor r n)))))
(defun - (a &rest l) (if l (dolist (n l a) (setq a (- a n))) (- 0 a)))

(defmacro %define-comparison (name)
  `(defun ,name (a &rest l) (dolist (b l t) (unless (,name a b) (return nil)) (setq a b))))
(%define-comparison =)
(%define-comparison <)
(%define-comparison >)
(%define-comparison <=)
(%define-comparison >=)

(defun / (a &optional (b nil given))                    ; there are no fractions, so what isn't whole is a float
  (cond ((not given) (/ 1 a))
        ((and (integerp a) (integerp b) (not (= (rem a b) 0))) (%service 4 3 (%service 4 0 a 0.0) b))
        (t (%service 4 3 a b))))

(defun rem (a b) (%service 4 4 a b))
(defun truncate (a &optional (b 1)) (values (%service 4 3 a b) (%service 4 4 a b)))
(defun mod (a b) (let ((r (rem a b))) (if (or (= r 0) (eq (< r 0) (< b 0))) r (+ r b))))
(defun floor (a &optional (b 1))
  (let ((m (mod a b))) (values (%service 4 3 (- a m) b) m)))

;;; Sameness

(defun eql (a b)
  (or (eq a b)
      (and (%objectp a) (%objectp b) (eq (%type a) (%type b))
           (cond ((eq (%type a) 6) (= a b))
                 ((eq (%type a) 7) (= (%float-bits a) (%float-bits b)))
                 (t nil)))))

(defun %float-bits (f)                                  ; the 32 bits, as a number
  (+ (%byte f 0) (* 256 (%byte f 1)) (* 65536 (%byte f 2)) (* 16777216 (%byte f 3))))

(defun equal (a b)
  (block nil
    (%while (and (consp a) (consp b))
      (unless (equal (car a) (car b)) (return nil))
      (setq a (cdr a)) (setq b (cdr b)))
    (or (eql a b) (and (stringp a) (stringp b) (string= a b)))))
